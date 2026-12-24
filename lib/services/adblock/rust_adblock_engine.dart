import 'adblock_engine.dart';
import 'native/adblock_ffi.dart';

/// Moteur adblock-rust (bibliothèque native) : syntaxe complète des listes
/// EasyList et uBlock Origin, règles cosmétiques par site et génériques.
class RustAdblockEngine implements AdblockEngine {
  /// [engine] : adresse d'un moteur compilé ou relu par [AdblockNative].
  RustAdblockEngine(this._native, this._engine) : ruleCount = _native.ruleCount(_engine);

  final AdblockNative _native;
  int _engine;

  @override
  final int ruleCount;

  bool get _alive => _engine != 0;

  @override
  bool shouldBlock(AdblockRequest request) =>
      _alive && _native.check(_engine, request.url.toString(), request.pageUrl, request.type.filterName);

  @override
  CosmeticRules cosmeticFor(String pageUrl) {
    if (!_alive) return CosmeticRules.none;
    final Map<String, Object?>? json = _native.cosmetic(_engine, pageUrl);
    if (json == null) return CosmeticRules.none;
    List<String> strings(Object? v) => v is List ? v.whereType<String>().toList() : const <String>[];
    return CosmeticRules(
      hide: strings(json['hide']),
      exceptions: strings(json['exceptions']),
      genericHide: json['generichide'] == true,
    );
  }

  @override
  List<String> genericSelectors(List<String> classes, List<String> ids, CosmeticRules page) {
    if (!_alive || page.genericHide || (classes.isEmpty && ids.isEmpty)) return const <String>[];
    return _native.hiddenSelectors(_engine, classes, ids, page.exceptions);
  }

  /// adblock-rust ne sait pas énumérer ses domaines : pas de règles iOS.
  @override
  Iterable<String> domainsForNativeRules(int limit) => const <String>[];

  @override
  void dispose() {
    if (!_alive) return;
    _native.free(_engine);
    _engine = 0;
  }
}
