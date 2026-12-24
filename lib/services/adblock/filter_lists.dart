/// Listes de filtres proposées dans Extensions › Bloqueur de publicités.
///
/// Mêmes listes que celles de uBlock Origin. EasyList et EasyPrivacy sont
/// embarquées dans l'app (licence CC BY-SA 3.0, voir
/// assets/adblock/LISTES-LICENCES.txt) : le blocage marche dès la première
/// ouverture, sans connexion. Les autres sont téléchargées depuis leur source
/// officielle quand on les active, puis mises à jour avec les autres.
library;

enum FilterListFormat {
  /// Syntaxe EasyList / uBlock Origin.
  standard,

  /// « 0.0.0.0 domaine », une ligne par domaine.
  hosts,
}

class FilterList {
  const FilterList({
    required this.id,
    required this.name,
    required this.description,
    required this.url,
    this.asset,
    this.format = FilterListFormat.standard,
    this.enabledByDefault = false,
  });

  /// Identifiant stable (réglages, nom du fichier téléchargé).
  final String id;
  final String name;
  final String description;

  /// Adresse officielle de la liste (téléchargement et mises à jour).
  final String url;

  /// Copie embarquée dans l'app, utilisée tant qu'aucune version plus récente
  /// n'a été téléchargée.
  final String? asset;

  final FilterListFormat format;
  final bool enabledByDefault;

  bool get isBundled => asset != null;
}

/// Version des copies embarquées : à changer quand on remplace les fichiers
/// de assets/adblock, pour que le moteur enregistré soit recompilé.
const String bundledListsVersion = '2026-12-24';

const List<FilterList> filterListCatalog = [
  FilterList(
    id: 'easylist',
    name: 'EasyList',
    description: 'Publicités : la liste principale, utilisée par la plupart des bloqueurs',
    url: 'https://easylist.to/easylist/easylist.txt',
    asset: 'assets/adblock/easylist.txt',
    enabledByDefault: true,
  ),
  FilterList(
    id: 'easyprivacy',
    name: 'EasyPrivacy',
    description: 'Traqueurs et mesures d’audience',
    url: 'https://easylist.to/easylist/easyprivacy.txt',
    asset: 'assets/adblock/easyprivacy.txt',
    enabledByDefault: true,
  ),
  FilterList(
    id: 'liste_fr',
    name: 'Liste FR',
    description: 'Publicités des sites francophones',
    url: 'https://easylist-downloads.adblockplus.org/liste_fr.txt',
    enabledByDefault: true,
  ),
  FilterList(
    id: 'ubo_unbreak',
    name: 'uBlock filters – Unbreak',
    description: 'Répare les sites que les autres listes empêchent de fonctionner',
    url: 'https://ublockorigin.github.io/uAssets/filters/unbreak.txt',
    enabledByDefault: true,
  ),
  FilterList(
    id: 'peter_lowe',
    name: 'Peter Lowe’s list',
    description: 'Serveurs de publicités et de traqueurs',
    url: 'https://pgl.yoyo.org/adservers/serverlist.php?hostformat=hosts&showintro=0&mimetype=plaintext',
    format: FilterListFormat.hosts,
    enabledByDefault: true,
  ),
  FilterList(
    id: 'ubo_filters',
    name: 'uBlock filters',
    description: 'Règles propres à uBlock Origin (une partie seulement s’applique ici)',
    url: 'https://ublockorigin.github.io/uAssets/filters/filters.txt',
  ),
  FilterList(
    id: 'ubo_privacy',
    name: 'uBlock filters – Privacy',
    description: 'Traqueurs supplémentaires',
    url: 'https://ublockorigin.github.io/uAssets/filters/privacy.txt',
  ),
  FilterList(
    id: 'cookies',
    name: 'EasyList Cookie List',
    description: 'Cache les bandeaux « Accepter les cookies »',
    url: 'https://secure.fanboy.co.nz/fanboy-cookiemonster.txt',
  ),
  FilterList(
    id: 'annoyances',
    name: 'Fanboy’s Annoyance List',
    description: 'Fenêtres d’inscription, boutons de réseaux sociaux, éléments gênants',
    url: 'https://secure.fanboy.co.nz/fanboy-annoyance.txt',
  ),
];

FilterList? filterListById(String id) {
  for (final FilterList list in filterListCatalog) {
    if (list.id == id) return list;
  }
  return null;
}

/// Identifiants des listes actives par défaut.
Set<String> get defaultFilterListIds =>
    {for (final FilterList list in filterListCatalog) if (list.enabledByDefault) list.id};

/// Contrôle grossier d'une liste téléchargée : une page d'erreur ou un
/// fichier tronqué ne doit pas remplacer une liste valide.
bool looksLikeFilterList(String text, FilterListFormat format) {
  if (text.length < 1000) return false;
  final String head = text.substring(0, text.length < 4000 ? text.length : 4000).toLowerCase();
  if (head.contains('<html') || head.contains('<!doctype')) return false;
  if (format == FilterListFormat.hosts) {
    return RegExp(r'^(0\.0\.0\.0|127\.0\.0\.1)\s+\S+', multiLine: true).allMatches(text).length >= 100;
  }
  return '\n'.allMatches(text).length >= 100;
}
