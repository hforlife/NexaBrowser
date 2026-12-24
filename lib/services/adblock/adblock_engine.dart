/// Contrat commun des moteurs de blocage.
///
/// - [RustAdblockEngine] (Android) : adblock-rust de Brave, qui lit la syntaxe
///   des listes EasyList et uBlock Origin (chemins, exceptions, règles
///   cosmétiques par site).
/// - [DomainSetEngine] : liste de domaines en Dart, solution de repli quand la
///   bibliothèque native est absente (iOS, architecture non prise en charge).
///
/// Le reste de l'app ne dépend que de cette interface.
library;

/// Nature d'une ressource, au sens des listes de filtres (« $script », « $image »…).
enum AdblockRequestType {
  document('document'),
  subdocument('subdocument'),
  script('script'),
  stylesheet('stylesheet'),
  image('image'),
  font('font'),
  media('media'),
  xhr('xmlhttprequest'),
  other('other');

  const AdblockRequestType(this.filterName);

  /// Nom attendu par le moteur.
  final String filterName;

  static const Map<String, AdblockRequestType> _byExtension = {
    'js': script,
    'mjs': script,
    'css': stylesheet,
    'png': image,
    'jpg': image,
    'jpeg': image,
    'gif': image,
    'webp': image,
    'svg': image,
    'ico': image,
    'avif': image,
    'woff': font,
    'woff2': font,
    'ttf': font,
    'otf': font,
    'mp4': media,
    'webm': media,
    'm3u8': media,
    'mp3': media,
    'json': xhr,
  };

  /// Android ne dit pas la nature d'une requête : on la devine d'après
  /// l'en-tête « Accept » puis l'extension de l'adresse.
  static AdblockRequestType guess(Uri url, {String? accept, bool isMainFrame = false}) {
    if (isMainFrame) return document;
    final String a = (accept ?? '').toLowerCase();
    if (a.startsWith('text/html')) return subdocument;
    if (a.startsWith('text/css')) return stylesheet;
    if (a.startsWith('image/')) return image;
    final String path = url.path;
    final int dot = path.lastIndexOf('.');
    if (dot != -1 && dot > path.lastIndexOf('/')) {
      final AdblockRequestType? byExt = _byExtension[path.substring(dot + 1).toLowerCase()];
      if (byExt != null) return byExt;
    }
    if (a.contains('application/json')) return xhr;
    return other;
  }
}

/// Requête soumise au moteur.
class AdblockRequest {
  const AdblockRequest({
    required this.url,
    required this.pageUrl,
    required this.pageSite,
    this.type = AdblockRequestType.other,
  });

  /// Ressource demandée (script, image, iframe…).
  final Uri url;

  /// Adresse de la page qui la demande : les règles distinguent les
  /// ressources du site lui-même et celles de tiers, et certaines règles ne
  /// valent que sur certains sites.
  final String pageUrl;

  /// Site de la page (« site.ml »).
  final String pageSite;

  final AdblockRequestType type;
}

/// Règles cosmétiques d'une page : éléments à cacher.
class CosmeticRules {
  const CosmeticRules({
    this.hide = const <String>[],
    this.exceptions = const <String>[],
    this.genericHide = false,
  });

  static const CosmeticRules none = CosmeticRules(genericHide: true);

  /// Sélecteurs CSS à cacher sur cette page.
  final List<String> hide;

  /// Sélecteurs génériques à ne PAS appliquer sur cette page.
  final List<String> exceptions;

  /// Vrai si les règles génériques (par classe ou identifiant) sont
  /// désactivées pour cette page : inutile alors de les demander.
  final bool genericHide;

  /// Feuille de style qui cache [selectors], découpée en blocs pour qu'un
  /// sélecteur invalide n'annule pas tous les autres.
  static String css(Iterable<String> selectors) {
    final List<String> list = selectors.toList();
    final StringBuffer out = StringBuffer();
    const int chunk = 200;
    for (int i = 0; i < list.length; i += chunk) {
      final int end = i + chunk < list.length ? i + chunk : list.length;
      out
        ..write(list.sublist(i, end).join(','))
        ..write('{display:none!important}\n');
    }
    return out.toString();
  }
}

abstract interface class AdblockEngine {
  /// Nombre de règles chargées (affiché dans les réglages).
  int get ruleCount;

  /// Vrai si la requête doit être bloquée.
  ///
  /// Appelé pour CHAQUE ressource de chaque page, de façon synchrone :
  /// doit répondre en quelques microsecondes.
  bool shouldBlock(AdblockRequest request);

  /// Règles cosmétiques propres à la page [pageUrl].
  CosmeticRules cosmeticFor(String pageUrl);

  /// Sélecteurs génériques à cacher, parmi les classes et identifiants trouvés
  /// dans la page (règles « ##.pub » valables sur tous les sites).
  List<String> genericSelectors(List<String> classes, List<String> ids, CosmeticRules page);

  /// Domaines à bloquer nativement là où l'interception est impossible (iOS),
  /// les plus importants en premier, au plus [limit].
  Iterable<String> domainsForNativeRules(int limit);

  /// Libère la mémoire du moteur (il ne doit plus être utilisé ensuite).
  void dispose();
}
