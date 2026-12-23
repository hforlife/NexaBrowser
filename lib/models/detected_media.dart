/// Média (vidéo / audio) repéré sur une page.
library;

import '../core/url_utils.dart';

enum MediaKind {
  video('Vidéo'),
  audio('Audio'),
  stream('Flux HLS');

  const MediaKind(this.label);

  final String label;
}

/// Origine de la détection (utile pour le débogage et la fiabilité).
enum MediaSource { network, page, download }

class DetectedMedia {
  const DetectedMedia({
    required this.url,
    required this.kind,
    required this.source,
    required this.pageUrl,
    this.pageTitle,
    this.mimeType,
    this.contentLength,
  });

  /// Extensions reprises telles quelles depuis l'URL ; les autres (« .php »,
  /// « .aspx »…) sont remplacées par l'extension par défaut du type de média.
  static const Set<String> _knownExtensions = {
    '.mp4', '.webm', '.mov', '.mkv', '.m4v', '.3gp',
    '.mp3', '.m4a', '.aac', '.ogg', '.wav', '.opus',
  };

  /// Noms de fichiers qui ne disent rien du contenu (« index.mp4 »,
  /// « master.m3u8 »…) : on leur préfère le titre de la page.
  static const Set<String> _genericNames = {
    'index', 'master', 'playlist', 'manifest', 'chunklist', 'stream', 'video', 'media',
    'audio', 'file', 'download', 'source', 'play', 'default', 'main', 'output',
  };

  /// Un nom de fichier lisible a au moins une lettre et pas l'allure d'un
  /// identifiant (« 8f3a9c0e1b2d… », « 1734907.mp4 »).
  static final RegExp _hasLetter = RegExp(r'[a-zA-Z\u00C0-\u024F]');
  static final RegExp _looksLikeId = RegExp(r'^[0-9a-fA-F_-]{16,}$|^[0-9_-]+$');

  final String url;
  final MediaKind kind;
  final MediaSource source;
  final String pageUrl;     // page d'origine (sert de « Referer »)
  final String? pageTitle;  // sert à nommer le fichier
  final String? mimeType;
  final int? contentLength;

  bool get isHls => kind == MediaKind.stream;

  /// Extension du fichier final. Les flux HLS sont convertis en MP4 par le moteur.
  String get extension {
    if (isHls) return '.mp4';
    final String path = (Uri.tryParse(url)?.path ?? '').toLowerCase();
    final int dot = path.lastIndexOf('.');
    if (dot != -1) {
      final String fromUrl = path.substring(dot);
      if (_knownExtensions.contains(fromUrl)) return fromUrl;
    }
    return kind == MediaKind.audio ? '.mp3' : '.mp4';
  }

  /// Nom proposé pour le fichier téléchargé.
  ///
  /// Le vrai nom du fichier (« mov_bbb.mp4 ») quand l'adresse en donne un
  /// parlant : plusieurs vidéos d'une même page gardent ainsi des noms distincts.
  /// Sinon (flux HLS, « index.mp4 », identifiant illisible) : le titre de la page.
  String get suggestedFileName {
    final String? fromUrl = isHls ? null : _meaningfulUrlName();
    final String title = (pageTitle ?? '').trim();
    final String base = fromUrl ?? (title.isNotEmpty ? title : UrlUtils.fileNameFromUrl(url));
    final String withExtension = base.toLowerCase().endsWith(extension) ? base : '$base$extension';
    return UrlUtils.sanitizeFileName(withExtension);
  }

  /// Nom du fichier dans l'adresse, sans extension, s'il est parlant.
  String? _meaningfulUrlName() {
    final List<String> segments = Uri.tryParse(url)?.pathSegments ?? const <String>[];
    if (segments.isEmpty) return null;
    final String last = segments.last;
    final int dot = last.lastIndexOf('.');
    if (dot <= 0 || !_knownExtensions.contains(last.substring(dot).toLowerCase())) return null;
    final String stem = last.substring(0, dot).trim();
    if (_genericNames.contains(stem.toLowerCase())) return null;
    if (!_hasLetter.hasMatch(stem) || _looksLikeId.hasMatch(stem)) return null;
    return stem;
  }
}
