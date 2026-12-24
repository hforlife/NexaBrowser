// Tests du vrai moteur adblock-rust, chargé depuis la bibliothèque compilée
// pour l'ordinateur. Préalable (une fois, puis après chaque changement Rust) :
//   cargo build --release --lib --manifest-path native/adblock/Cargo.toml
// Sans cette bibliothèque, ces tests sont sautés.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nexa_browser/core/constants.dart';
import 'package:nexa_browser/services/adblock/adblock_engine.dart';
import 'package:nexa_browser/services/adblock/adblock_service.dart';
import 'package:nexa_browser/services/adblock/adblock_stats.dart';
import 'package:nexa_browser/services/adblock/filter_lists.dart';
import 'package:nexa_browser/services/adblock/native/adblock_ffi.dart';
import 'package:nexa_browser/services/adblock/site_exceptions.dart';
import 'package:nexa_browser/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

final String _libPath = '${Directory.current.path}/native/adblock/target/release/'
    '${Platform.isMacOS ? 'libnexa_adblock.dylib' : 'libnexa_adblock.so'}';

final String? _skip =
    File(_libPath).existsSync() ? null : 'Bibliothèque Rust absente : cargo build --release dans native/adblock';

class _TextAssets extends CachingAssetBundle {
  _TextAssets(this.files);

  final Map<String, String> files;

  @override
  Future<ByteData> load(String key) async {
    final String? text = files[key];
    if (text == null) throw FlutterError('Fichier absent : $key');
    return ByteData.sublistView(utf8.encode(text));
  }
}

/// Liste de test assez longue pour passer le contrôle des téléchargements.
String _bigList(String rules) => '! Title: Test\n$rules\n${List.filled(150, '! commentaire').join('\n')}\n';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory storage;
  late _TextAssets assets;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    storage = await Directory.systemTemp.createTemp('nexa_adblock_native');
    AdblockNative.resetForTests();
    assets = _TextAssets({
      AppConstants.bundledBlocklistAsset: '0.0.0.0 adnxs.com\n',
      'assets/adblock/easylist.txt': '||doubleclick.net^\n||cdn.site.ml/ads/*\n'
          '@@||doubleclick.net/autorise.js\nsite.ml##.pub-haut\n##.ad-banner\n',
      'assets/adblock/easyprivacy.txt': '||tracker.ml^\$third-party\n',
    });
  });

  tearDown(() async {
    AdblockNative.resetForTests();
    await storage.delete(recursive: true);
  });

  Future<AdblockService> service({http.Client? client}) async {
    final SettingsService settings = SettingsService();
    final SiteExceptions exceptions = SiteExceptions();
    final AdblockStats stats = AdblockStats();
    await Future.wait([settings.load(), exceptions.load(), stats.load()]);
    final AdblockService s = AdblockService(
      exceptions: exceptions,
      stats: stats,
      settings: settings,
      assets: assets,
      storageDirectory: () async => storage,
      httpClient: client,
      nativeLibraryPath: _libPath,
    );
    await s.load();
    return s;
  }

  bool blocks(AdblockService s, String url, {String page = 'https://www.site.ml/', String site = 'site.ml',
      AdblockRequestType type = AdblockRequestType.script}) =>
      s.shouldBlock(Uri.parse(url), pageUrl: page, pageSite: site, type: type);

  test('règles EasyList : blocage, chemins, exceptions, tiers', () async {
    final AdblockService s = await service();
    expect(s.usesNativeEngine, isTrue);
    expect(s.ruleCount, 6);
    expect(blocks(s, 'https://securepubads.g.doubleclick.net/tag.js'), isTrue);
    expect(blocks(s, 'https://doubleclick.net/autorise.js'), isFalse);
    expect(blocks(s, 'https://cdn.site.ml/ads/banniere.png', type: AdblockRequestType.image), isTrue);
    expect(blocks(s, 'https://cdn.site.ml/img/photo.png', type: AdblockRequestType.image), isFalse);
    // $third-party : bloqué depuis un autre site, pas sur le site lui-même
    expect(blocks(s, 'https://px.tracker.ml/p.gif'), isTrue);
    expect(blocks(s, 'https://px.tracker.ml/p.gif', page: 'https://tracker.ml/', site: 'tracker.ml'), isFalse);
    expect(s.stats.blockedTotal, 3);
  }, skip: _skip);

  test('règles cosmétiques par site et génériques', () async {
    final AdblockService s = await service();
    final CosmeticRules? rules = s.cosmeticFor('https://www.site.ml/article', pageSite: 'site.ml');
    expect(rules?.hide, contains('.pub-haut'));
    expect(s.genericSelectors(['ad-banner', 'texte'], ['entete'], rules!), ['.ad-banner']);
    expect(CosmeticRules.css(rules.hide), contains('{display:none!important}'));

    // Site autorisé ou masquage désactivé : rien à cacher
    await s.exceptions.add('site.ml');
    expect(s.cosmeticFor('https://www.site.ml/', pageSite: 'site.ml'), isNull);
    await s.exceptions.remove('site.ml');
    s.settings.cosmeticFiltering = false;
    expect(s.cosmeticFor('https://www.site.ml/', pageSite: 'site.ml'), isNull);
  }, skip: _skip);

  test('moteur enregistré : relu au démarrage suivant sans relire les listes', () async {
    await service();
    expect(File('${storage.path}/adblock_engine.bin').existsSync(), isTrue);

    // Second démarrage sans les listes embarquées : s'il fallait les relire,
    // le moteur ne pourrait pas être construit
    AdblockNative.resetForTests();
    assets = _TextAssets({AppConstants.bundledBlocklistAsset: '0.0.0.0 adnxs.com\n'});
    final AdblockService second = await service();
    expect(second.usesNativeEngine, isTrue);
    expect(blocks(second, 'https://doubleclick.net/x.js'), isTrue);
  }, skip: _skip);

  test('activer une liste la télécharge et l\'applique ; une page d\'erreur est refusée', () async {
    int calls = 0;
    final MockClient client = MockClient((http.Request request) async {
      calls++;
      if (request.url.toString() == filterListById('cookies')!.url) {
        return http.Response(_bigList('||cookies-banniere.ml^'), 200);
      }
      return http.Response('<html>Erreur</html>', 200);
    });
    final AdblockService s = await service(client: client);
    final FilterList cookies = filterListById('cookies')!;
    await s.setListEnabled(cookies, true);
    expect(s.settings.enabledFilterLists, contains('cookies'));
    expect(s.downloadedLists.keys, contains('cookies'));
    expect(blocks(s, 'https://cookies-banniere.ml/b.js'), isTrue);

    // Liste invalide : erreur, la liste reste désactivée
    await expectLater(s.setListEnabled(filterListById('annoyances')!, true), throwsFormatException);
    expect(s.settings.enabledFilterLists, isNot(contains('annoyances')));

    // Désactivée : ses règles ne s'appliquent plus
    await s.setListEnabled(cookies, false);
    expect(blocks(s, 'https://cookies-banniere.ml/b.js'), isFalse);
    expect(calls, 2);
  }, skip: _skip);

  test('nature des requêtes devinée d\'après l\'en-tête Accept et l\'extension', () {
    AdblockRequestType guess(String url, [String? accept]) => AdblockRequestType.guess(Uri.parse(url), accept: accept);
    expect(guess('https://a.ml/app.js'), AdblockRequestType.script);
    expect(guess('https://a.ml/style.css?v=2'), AdblockRequestType.stylesheet);
    expect(guess('https://a.ml/p', 'image/webp,*/*'), AdblockRequestType.image);
    expect(guess('https://a.ml/frame', 'text/html,application/xhtml+xml'), AdblockRequestType.subdocument);
    expect(guess('https://a.ml/api/data'), AdblockRequestType.other);
    expect(AdblockRequestType.guess(Uri.parse('https://a.ml/'), isMainFrame: true), AdblockRequestType.document);
  });

  test('contrôle des listes téléchargées', () {
    expect(looksLikeFilterList(_bigList('||a.ml^'), FilterListFormat.standard), isTrue);
    expect(looksLikeFilterList('<!DOCTYPE html>${'x' * 2000}', FilterListFormat.standard), isFalse);
    expect(looksLikeFilterList('court', FilterListFormat.standard), isFalse);
    final String hosts = List.generate(120, (int i) => '0.0.0.0 pub$i.ml').join('\n');
    expect(looksLikeFilterList(hosts, FilterListFormat.hosts), isTrue);
  });
}
