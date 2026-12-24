import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

/// Liaisons vers la bibliothèque native `libnexa_adblock` (native/adblock,
/// adblock-rust de Brave). Appels synchrones : quelques microsecondes.
///
/// Un moteur est désigné par son adresse ([int]) : elle peut passer d'un
/// isolate à l'autre (même mémoire), ce qui permet de compiler les listes
/// hors du fil de l'interface. Un moteur ne doit jamais être utilisé par
/// deux isolates en même temps.
class AdblockNative {
  AdblockNative._(DynamicLibrary lib)
      : _builderNew = lib.lookupFunction<Pointer<Void> Function(), Pointer<Void> Function()>('nexa_builder_new'),
        _builderAddList = lib.lookupFunction<Void Function(Pointer<Void>, Pointer<Utf8>, Bool),
            void Function(Pointer<Void>, Pointer<Utf8>, bool)>('nexa_builder_add_list'),
        _builderBuild = lib.lookupFunction<Pointer<Void> Function(Pointer<Void>), Pointer<Void> Function(Pointer<Void>)>(
            'nexa_builder_build'),
        _serialize = lib.lookupFunction<Pointer<Uint8> Function(Pointer<Void>, Pointer<Size>),
            Pointer<Uint8> Function(Pointer<Void>, Pointer<Size>)>('nexa_engine_serialize'),
        _deserialize = lib.lookupFunction<Pointer<Void> Function(Pointer<Uint8>, Size),
            Pointer<Void> Function(Pointer<Uint8>, int)>('nexa_engine_deserialize'),
        _ruleCount =
            lib.lookupFunction<Uint64 Function(Pointer<Void>), int Function(Pointer<Void>)>('nexa_engine_rule_count'),
        _free = lib.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>('nexa_engine_free'),
        _check = lib.lookupFunction<Int32 Function(Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>),
            int Function(Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>)>('nexa_engine_check'),
        _cosmetic = lib.lookupFunction<Pointer<Utf8> Function(Pointer<Void>, Pointer<Utf8>),
            Pointer<Utf8> Function(Pointer<Void>, Pointer<Utf8>)>('nexa_engine_cosmetic'),
        _hiddenSelectors = lib.lookupFunction<
            Pointer<Utf8> Function(Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>),
            Pointer<Utf8> Function(Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>)>(
          'nexa_engine_hidden_selectors',
        ),
        _stringFree =
            lib.lookupFunction<Void Function(Pointer<Utf8>), void Function(Pointer<Utf8>)>('nexa_string_free'),
        _bytesFree =
            lib.lookupFunction<Void Function(Pointer<Uint8>, Size), void Function(Pointer<Uint8>, int)>('nexa_bytes_free');

  static AdblockNative? _instance;
  static bool _loadFailed = false;

  /// Chemin de la bibliothèque pour les tests sur ordinateur
  /// (`cargo build --release` dans native/adblock).
  static String? overridePath;

  /// Bibliothèque chargée, ou null si elle est absente (architecture non
  /// prise en charge, tests sans compilation Rust) : l'app retombe alors sur
  /// le bloqueur par domaines.
  static AdblockNative? get instance {
    if (_instance != null || _loadFailed) return _instance;
    try {
      _instance = AdblockNative._(_open());
    } on Object {
      _loadFailed = true;
    }
    return _instance;
  }

  static DynamicLibrary _open() {
    final String? path = overridePath ?? Platform.environment['NEXA_ADBLOCK_LIB'];
    if (path != null) return DynamicLibrary.open(path);
    if (Platform.isAndroid || Platform.isLinux) return DynamicLibrary.open('libnexa_adblock.so');
    if (Platform.isMacOS) return DynamicLibrary.open('libnexa_adblock.dylib');
    throw UnsupportedError('Bloqueur natif indisponible sur ${Platform.operatingSystem}');
  }

  /// Oublie la bibliothèque chargée (tests : changer de chemin).
  static void resetForTests() {
    _instance = null;
    _loadFailed = false;
  }

  final Pointer<Void> Function() _builderNew;
  final void Function(Pointer<Void>, Pointer<Utf8>, bool) _builderAddList;
  final Pointer<Void> Function(Pointer<Void>) _builderBuild;
  final Pointer<Uint8> Function(Pointer<Void>, Pointer<Size>) _serialize;
  final Pointer<Void> Function(Pointer<Uint8>, int) _deserialize;
  final int Function(Pointer<Void>) _ruleCount;
  final void Function(Pointer<Void>) _free;
  final int Function(Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>) _check;
  final Pointer<Utf8> Function(Pointer<Void>, Pointer<Utf8>) _cosmetic;
  final Pointer<Utf8> Function(Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>) _hiddenSelectors;
  final void Function(Pointer<Utf8>) _stringFree;
  final void Function(Pointer<Uint8>, int) _bytesFree;

  /// Compile un moteur à partir des listes (lent : à faire dans un isolate).
  int build(List<FilterListText> lists) {
    final Pointer<Void> builder = _builderNew();
    for (final FilterListText list in lists) {
      final Pointer<Utf8> text = list.text.toNativeUtf8();
      try {
        _builderAddList(builder, text, list.isHosts);
      } finally {
        malloc.free(text);
      }
    }
    return _builderBuild(builder).address;
  }

  /// Moteur compilé sous forme d'octets (à enregistrer pour le prochain démarrage).
  Uint8List serialize(int engine) {
    final Pointer<Size> length = malloc<Size>();
    try {
      final Pointer<Uint8> data = _serialize(Pointer<Void>.fromAddress(engine), length);
      if (data == nullptr) return Uint8List(0);
      final Uint8List copy = Uint8List.fromList(data.asTypedList(length.value));
      _bytesFree(data, length.value);
      return copy;
    } finally {
      malloc.free(length);
    }
  }

  /// Moteur relu depuis [serialize], ou null si les octets sont illisibles.
  int? deserialize(Uint8List bytes) {
    if (bytes.isEmpty) return null;
    final Pointer<Uint8> data = malloc<Uint8>(bytes.length);
    try {
      data.asTypedList(bytes.length).setAll(0, bytes);
      final Pointer<Void> engine = _deserialize(data, bytes.length);
      return engine == nullptr ? null : engine.address;
    } finally {
      malloc.free(data);
    }
  }

  int ruleCount(int engine) => _ruleCount(Pointer<Void>.fromAddress(engine));

  void free(int engine) => _free(Pointer<Void>.fromAddress(engine));

  /// Vrai si la ressource [url], demandée par la page [sourceUrl], est bloquée.
  bool check(int engine, String url, String sourceUrl, String requestType) {
    final Pointer<Utf8> u = url.toNativeUtf8();
    final Pointer<Utf8> s = sourceUrl.toNativeUtf8();
    final Pointer<Utf8> t = requestType.toNativeUtf8();
    try {
      return _check(Pointer<Void>.fromAddress(engine), u, s, t) == 1;
    } finally {
      malloc
        ..free(u)
        ..free(s)
        ..free(t);
    }
  }

  /// Règles cosmétiques de la page (JSON décodé), ou null en cas d'erreur.
  Map<String, Object?>? cosmetic(int engine, String pageUrl) {
    final Pointer<Utf8> u = pageUrl.toNativeUtf8();
    try {
      final Object? json = _takeJson(_cosmetic(Pointer<Void>.fromAddress(engine), u));
      return json is Map<String, Object?> ? json : null;
    } finally {
      malloc.free(u);
    }
  }

  /// Sélecteurs génériques à cacher pour les classes et identifiants de la page.
  List<String> hiddenSelectors(int engine, List<String> classes, List<String> ids, List<String> exceptions) {
    final Pointer<Utf8> c = jsonEncode(classes).toNativeUtf8();
    final Pointer<Utf8> i = jsonEncode(ids).toNativeUtf8();
    final Pointer<Utf8> e = jsonEncode(exceptions).toNativeUtf8();
    try {
      final Object? json = _takeJson(_hiddenSelectors(Pointer<Void>.fromAddress(engine), c, i, e));
      return json is List ? json.whereType<String>().toList() : const <String>[];
    } finally {
      malloc
        ..free(c)
        ..free(i)
        ..free(e);
    }
  }

  /// Lit puis libère une chaîne JSON rendue par la bibliothèque.
  Object? _takeJson(Pointer<Utf8> raw) {
    if (raw == nullptr) return null;
    try {
      return jsonDecode(raw.toDartString());
    } on FormatException {
      return null;
    } finally {
      _stringFree(raw);
    }
  }
}

/// Texte d'une liste de filtres à compiler.
class FilterListText {
  const FilterListText(this.text, {this.isHosts = false});

  final String text;

  /// Format « 0.0.0.0 domaine » (liste hosts) au lieu de la syntaxe EasyList.
  final bool isHosts;
}
