/// Lecture des liens « intent:// » d'Android, utilisés par les sites pour
/// ouvrir une app (« intent://chat#Intent;scheme=whatsapp;package=com.whatsapp;
/// S.browser_fallback_url=https%3A%2F%2F…;end »).
library;

class IntentUri {
  IntentUri._();

  static const String scheme = 'intent';

  static final RegExp _fallback = RegExp(r'[#;]S\.browser_fallback_url=([^;]+)');
  static final RegExp _package = RegExp(r'[#;]package=([^;]+)');
  static final RegExp _packageName = RegExp(r'^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z0-9_]+)+$');

  /// Page web de secours, à ouvrir si l'app n'est pas installée.
  ///
  /// Uniquement http(s) : une page ne doit pas pouvoir se servir de ce champ
  /// pour faire ouvrir « javascript: » ou « data: » (comme Chrome).
  static String? fallbackUrl(String intentUri) {
    final RegExpMatch? match = _fallback.firstMatch(intentUri);
    if (match == null) return null;
    final String url;
    try {
      url = Uri.decodeComponent(match.group(1)!);
    } on ArgumentError {
      return null; // encodage invalide
    }
    final Uri? uri = Uri.tryParse(url);
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https')) || uri.host.isEmpty) return null;
    return url;
  }

  /// App visée (« com.whatsapp »), pour proposer sa fiche Play Store.
  static String? packageName(String intentUri) {
    final String? name = _package.firstMatch(intentUri)?.group(1);
    return name != null && _packageName.hasMatch(name) ? name : null;
  }

  /// Fiche web du Play Store, quand l'app Play Store est absente.
  static String storeWebUrl(String packageName) =>
      'https://play.google.com/store/apps/details?id=${Uri.encodeQueryComponent(packageName)}';
}
