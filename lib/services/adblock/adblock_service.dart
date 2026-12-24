import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/constants.dart';
import '../settings_service.dart';
import 'adblock_engine.dart';
import 'adblock_stats.dart';
import 'domain_set_engine.dart';
import 'filter_lists.dart';
import 'native/adblock_ffi.dart';
import 'rust_adblock_engine.dart';
import 'site_exceptions.dart';

/// Bloqueur de publicités : point d'entrée unique pour le reste de l'app.
///
/// Rôle : gérer les listes de filtres (copies embarquées, téléchargements,
/// mises à jour), construire le moteur ([AdblockEngine]), appliquer les
/// exceptions par site et compter les blocages.
///
/// Démarrage sans attente :
///  1. une petite liste de domaines embarquée, quasi instantanée ;
///  2. le moteur adblock-rust : relu tel qu'il a été enregistré (quelques
///     millisecondes), ou compilé à partir des listes dans un isolate séparé
///     (quelques secondes, seulement quand les listes ont changé).
class AdblockService extends ChangeNotifier {
  AdblockService({
    required this.exceptions,
    required this.stats,
    required this.settings,
    AssetBundle? assets,
    Future<Directory> Function()? storageDirectory,
    http.Client? httpClient,
    this.nativeLibraryPath,
  })  : _assets = assets ?? rootBundle,
        _storageDirectory = storageDirectory ?? getApplicationSupportDirectory,
        _http = httpClient;

  /// Sites où le bloqueur est désactivé par l'utilisateur.
  final SiteExceptions exceptions;

  /// Compteurs cumulés.
  final AdblockStats stats;

  final SettingsService settings;

  /// Bibliothèque native à charger (tests sur ordinateur) ; null = celle de l'app.
  final String? nativeLibraryPath;

  final AssetBundle _assets;
  final Future<Directory> Function() _storageDirectory;
  final http.Client? _http;

  /// Format du moteur enregistré : à changer avec la version d'adblock-rust.
  static const String _engineFormat = 'adblock-rust-0.14';

  /// Nombre max de règles WebKit (iOS) : au-delà, la compilation est lente.
  static const int _maxIosRules = 3000;

  static const Duration _downloadTimeout = Duration(seconds: 90);

  /// Moteur actif. Remplacé d'un bloc (jamais modifié en place) pour que
  /// les requêtes en cours voient toujours des règles cohérentes.
  AdblockEngine _engine = DomainSetEngine.empty();
  bool _native = false;
  bool _compiling = false;
  String? _downloading;
  Map<String, DateTime> _downloaded = const {};
  int _buildGeneration = 0;

  int get ruleCount => _engine.ruleCount;

  /// Vrai quand le moteur adblock-rust est actif (sinon : liste de domaines).
  bool get usesNativeEngine => _native;

  DateTime? get lastUpdate => settings.filterListsUpdatedAt;

  /// Vrai pendant la compilation des listes.
  bool get isCompiling => _compiling;

  /// Liste en cours de téléchargement, ou null.
  String? get downloadingList => _downloading;

  bool get isUpdating => _downloading != null;

  bool get isBusy => _compiling || isUpdating;

  /// Date du dernier téléchargement de chaque liste (absente : jamais téléchargée).
  Map<String, DateTime> get downloadedLists => _downloaded;

  // ------------------------------------------------------------- blocage

  /// Vrai si le bloqueur s'applique à ce site (pas d'exception utilisateur).
  bool isActiveOn(String pageSite) => !exceptions.contains(pageSite);

  /// Décision pour une ressource de la page [pageUrl]. Compte les blocages.
  /// Appelé pour CHAQUE requête : uniquement des recherches en mémoire.
  bool shouldBlock(
    Uri url, {
    required String pageUrl,
    required String pageSite,
    AdblockRequestType type = AdblockRequestType.other,
  }) {
    if (exceptions.contains(pageSite)) return false;
    final bool blocked =
        _engine.shouldBlock(AdblockRequest(url: url, pageUrl: pageUrl, pageSite: pageSite, type: type));
    if (blocked) stats.recordBlocked();
    return blocked;
  }

  /// Règles cosmétiques de la page, ou null si rien n'est à cacher (site
  /// autorisé, masquage désactivé).
  CosmeticRules? cosmeticFor(String pageUrl, {required String pageSite}) {
    if (!settings.cosmeticFiltering || !isActiveOn(pageSite)) return null;
    return _engine.cosmeticFor(pageUrl);
  }

  /// Sélecteurs génériques pour les classes et identifiants trouvés dans la page.
  List<String> genericSelectors(List<String> classes, List<String> ids, CosmeticRules page) =>
      _engine.genericSelectors(classes, ids, page);

  /// Règles de blocage natives pour iOS (WebKit ne permet pas d'intercepter
  /// les requêtes). Limitées aux [_maxIosRules] domaines les plus importants.
  List<ContentBlocker> iosContentBlockers() {
    return _engine.domainsForNativeRules(_maxIosRules).map((String domain) {
      final String escaped = RegExp.escape(domain);
      return ContentBlocker(
        trigger: ContentBlockerTrigger(urlFilter: '^https?://([^/]+\\.)?$escaped[:/]'),
        action: ContentBlockerAction(type: ContentBlockerActionType.BLOCK),
      );
    }).toList();
  }

  // ------------------------------------------------------------- listes

  /// Petite liste de domaines tout de suite, puis le moteur complet.
  ///
  /// Peut être lancé sans `await` : le blocage fonctionne dès la fin de
  /// l'étape 1, le moteur complet prend le relais quand il est prêt.
  Future<void> load() async {
    _setEngine(DomainSetEngine(await _bundledDomains()), native: false);
    await rebuild();
  }

  /// Active ou désactive une liste. Une liste jamais téléchargée l'est tout
  /// de suite (lève une exception si c'est impossible ; la liste reste alors
  /// désactivée).
  Future<void> setListEnabled(FilterList list, bool enabled) async {
    final Set<String> ids = settings.enabledFilterLists;
    if (enabled == ids.contains(list.id)) return;
    if (enabled && !list.isBundled && !_downloaded.containsKey(list.id)) {
      await _download(list);
    }
    settings.enabledFilterLists = enabled ? ({...ids, list.id}) : (ids..remove(list.id));
    await rebuild();
  }

  /// Télécharge toutes les listes actives puis recompile le moteur.
  /// Retourne le nombre de règles. Lève une exception si aucune liste n'a pu
  /// être téléchargée.
  Future<int> updateFromRemote() async {
    if (isUpdating) throw StateError('Mise à jour déjà en cours');
    final List<FilterList> lists = _enabledLists();
    Object? lastError;
    int ok = 0;
    for (final FilterList list in lists) {
      try {
        await _download(list);
        ok++;
      } catch (e) {
        lastError = e;
        debugPrint('Adblock : « ${list.name} » non téléchargée ($e)');
      }
    }
    if (ok == 0 && lists.isNotEmpty) throw lastError ?? const HttpException('Aucune liste téléchargée');
    settings.filterListsUpdatedAt = DateTime.now();
    await rebuild();
    return ruleCount;
  }

  List<FilterList> _enabledLists() {
    final Set<String> ids = settings.enabledFilterLists;
    return [for (final FilterList l in filterListCatalog) if (ids.contains(l.id)) l];
  }

  /// Recompile le moteur à partir des listes actives (ou relit celui qui a
  /// été enregistré, s'il correspond toujours aux mêmes listes).
  Future<void> rebuild() async {
    final int generation = ++_buildGeneration;
    final Stopwatch watch = Stopwatch()..start();
    final Directory dir = await _listsDirectory();
    _downloaded = await _scanDownloaded(dir);

    final List<FilterList> lists = _enabledLists();
    final AdblockNative? native = _loadNative();
    _compiling = true;
    notifyListeners();
    try {
      if (native == null) {
        final AdblockEngine engine = await _buildDomainFallback(lists, dir);
        if (generation == _buildGeneration) _setEngine(engine, native: false);
        return;
      }
      final String key = _cacheKey(lists);
      final Directory root = await _storageDirectory();
      final _CompileJob job = _CompileJob(
        libraryPath: nativeLibraryPath,
        cachePath: p.join(root.path, 'adblock_engine.bin'),
        keyPath: p.join(root.path, 'adblock_engine.key'),
        key: key,
        files: [
          for (final FilterList l in lists)
            if (_downloaded.containsKey(l.id)) _SourceFile(p.join(dir.path, '${l.id}.txt'), l.format),
        ],
        texts: const [],
      );
      int address = await Isolate.run(() => _compileOrLoad(job, cacheOnly: true));
      if (address == 0) {
        // Pas de moteur enregistré valable : on compile (copies embarquées incluses)
        final List<FilterListText> bundled = [
          for (final FilterList l in lists)
            if (!_downloaded.containsKey(l.id) && l.asset != null)
              FilterListText(await _assets.loadString(l.asset!), isHosts: l.format == FilterListFormat.hosts),
        ];
        final _CompileJob full = job.withTexts(bundled);
        address = await Isolate.run(() => _compileOrLoad(full, cacheOnly: false));
      }
      final RustAdblockEngine engine = RustAdblockEngine(native, address);
      debugPrint('Adblock : moteur prêt en ${watch.elapsedMilliseconds} ms '
          '(${engine.ruleCount} règles, ${lists.length} listes actives)');
      if (generation == _buildGeneration) {
        _setEngine(engine, native: true);
      } else {
        engine.dispose(); // une compilation plus récente a été lancée entre-temps
      }
    } catch (e) {
      // Le moteur précédent reste actif
      debugPrint('Adblock : compilation impossible ($e)');
    } finally {
      if (generation == _buildGeneration) {
        _compiling = false;
        notifyListeners();
      }
    }
  }

  AdblockNative? _loadNative() {
    if (nativeLibraryPath != null) AdblockNative.overridePath = nativeLibraryPath;
    return AdblockNative.instance;
  }

  void _setEngine(AdblockEngine engine, {required bool native}) {
    final AdblockEngine old = _engine;
    _engine = engine;
    _native = native;
    if (!identical(old, engine)) old.dispose();
    notifyListeners();
  }

  /// Identifie les listes utilisées : si rien n'a changé, le moteur enregistré
  /// est relu au lieu d'être recompilé.
  String _cacheKey(List<FilterList> lists) {
    final StringBuffer key = StringBuffer('$_engineFormat;');
    for (final FilterList l in lists) {
      final DateTime? date = _downloaded[l.id];
      key.write(date != null ? '${l.id}@${date.millisecondsSinceEpoch};' : '${l.id}@$bundledListsVersion;');
    }
    return key.toString();
  }

  Future<void> _download(FilterList list) async {
    _downloading = list.id;
    notifyListeners();
    try {
      final http.Client client = _http ?? http.Client();
      try {
        final http.Response response = await client.get(Uri.parse(list.url)).timeout(_downloadTimeout);
        if (response.statusCode != 200) throw HttpException('Erreur ${response.statusCode}');
        final String text = utf8.decode(response.bodyBytes, allowMalformed: true);
        if (!looksLikeFilterList(text, list.format)) {
          throw const FormatException('Liste reçue invalide');
        }
        final Directory dir = await _listsDirectory();
        final File tmp = File(p.join(dir.path, '${list.id}.txt.tmp'));
        await tmp.writeAsString(text, flush: true);
        await tmp.rename(p.join(dir.path, '${list.id}.txt'));
        _downloaded = {..._downloaded, list.id: DateTime.now()};
      } finally {
        if (_http == null) client.close();
      }
    } finally {
      _downloading = null;
      notifyListeners();
    }
  }

  Future<Directory> _listsDirectory() async {
    final Directory dir = Directory(p.join((await _storageDirectory()).path, 'filter_lists'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static Future<Map<String, DateTime>> _scanDownloaded(Directory dir) async {
    final Map<String, DateTime> result = {};
    for (final FilterList l in filterListCatalog) {
      final File f = File(p.join(dir.path, '${l.id}.txt'));
      if (await f.exists()) result[l.id] = await f.lastModified();
    }
    return result;
  }

  /// Sans bibliothèque native : liste de domaines (listes « hosts » actives +
  /// petite liste embarquée).
  Future<AdblockEngine> _buildDomainFallback(List<FilterList> lists, Directory dir) async {
    final Set<String> bundled = await _bundledDomains();
    final List<String> paths = [
      for (final FilterList l in lists)
        if (l.format == FilterListFormat.hosts && _downloaded.containsKey(l.id)) p.join(dir.path, '${l.id}.txt'),
    ];
    if (paths.isEmpty) return DomainSetEngine(bundled);
    return DomainSetEngine(await Isolate.run(() {
      final Set<String> all = {...bundled};
      for (final String path in paths) {
        all.addAll(DomainSetEngine.parseHosts(File(path).readAsStringSync()));
      }
      return all;
    }));
  }

  Future<Set<String>> _bundledDomains() async =>
      DomainSetEngine.parseHosts(await _assets.loadString(AppConstants.bundledBlocklistAsset));

  @override
  void dispose() {
    _engine.dispose();
    super.dispose();
  }
}

/// Fichier de liste à lire dans l'isolate de compilation.
class _SourceFile {
  const _SourceFile(this.path, this.format);

  final String path;
  final FilterListFormat format;
}

/// Travail confié à l'isolate de compilation (données copiables uniquement).
class _CompileJob {
  const _CompileJob({
    required this.libraryPath,
    required this.cachePath,
    required this.keyPath,
    required this.key,
    required this.files,
    required this.texts,
  });

  final String? libraryPath;
  final String cachePath;
  final String keyPath;
  final String key;
  final List<_SourceFile> files;
  final List<FilterListText> texts;

  _CompileJob withTexts(List<FilterListText> value) => _CompileJob(
        libraryPath: libraryPath,
        cachePath: cachePath,
        keyPath: keyPath,
        key: key,
        files: files,
        texts: value,
      );
}

/// Exécuté dans un isolate. Relit le moteur enregistré s'il correspond à
/// [_CompileJob.key] ; sinon (et si [cacheOnly] est faux) compile les listes
/// et enregistre le résultat. Retourne l'adresse du moteur, 0 si aucun.
int _compileOrLoad(_CompileJob job, {required bool cacheOnly}) {
  AdblockNative.overridePath = job.libraryPath;
  final AdblockNative native = AdblockNative.instance!;
  final File cache = File(job.cachePath);
  final File keyFile = File(job.keyPath);
  try {
    if (cache.existsSync() && keyFile.existsSync() && keyFile.readAsStringSync() == job.key) {
      final int? engine = native.deserialize(cache.readAsBytesSync());
      if (engine != null) return engine;
    }
  } on FileSystemException {
    // Fichier illisible : on recompile
  }
  if (cacheOnly) return 0;

  final List<FilterListText> lists = [
    ...job.texts,
    for (final _SourceFile f in job.files)
      FilterListText(File(f.path).readAsStringSync(), isHosts: f.format == FilterListFormat.hosts),
  ];
  final int engine = native.build(lists);
  try {
    final Uint8List bytes = native.serialize(engine);
    final File tmp = File('${job.cachePath}.tmp');
    tmp.writeAsBytesSync(bytes, flush: true);
    tmp.renameSync(job.cachePath);
    keyFile.writeAsStringSync(job.key, flush: true);
  } on FileSystemException {
    // Pas d'enregistrement : la prochaine ouverture recompilera
  }
  return engine;
}
