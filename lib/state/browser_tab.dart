import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../core/constants.dart';
import '../core/url_utils.dart';
import '../models/detected_media.dart';

/// État d'un onglet. La WebView elle-même vit dans le widget [TabWebView].
class BrowserTab extends ChangeNotifier {
  BrowserTab({required this.id, this.isPrivate = false, String? initialUrl, String? title, DateTime? lastActiveAt})
      : lastActiveAt = lastActiveAt ?? DateTime.now() {
    _setUrl(initialUrl ?? '');
    _title = title ?? '';
  }

  /// Onglet rouvert au démarrage : déchargé, sa page ne sera chargée
  /// qu'au moment où l'utilisateur l'affiche.
  BrowserTab.restored({
    required this.id,
    required String url,
    String? title,
    DateTime? lastActiveAt,
    this.groupId,
  })  : isPrivate = false,
        lastActiveAt = lastActiveAt ?? DateTime.now() {
    _setUrl(url);
    _title = title ?? '';
    if (!isStartPage) {
      _discarded = true;
      pendingUrl = url;
    }
  }

  /// Délai de regroupement des mises à jour du compteur de pubs bloquées
  /// (des dizaines de blocages par seconde au chargement d'une page).
  static const Duration blockedNotifyDelay = Duration(milliseconds: 500);

  final int id;

  /// Navigation privée : pas d'historique ni de cache.
  /// Les cookies restent partagés avec les autres onglets (limite d'Android WebView).
  final bool isPrivate;

  InAppWebViewController? webController;

  String _url = '';
  String _site = '';
  String _title = '';
  double _progress = 0;
  bool _isLoading = false;
  bool _canGoBack = false;
  bool _canGoForward = false;
  int _blockedCount = 0;
  Timer? _blockedNotifyTimer;
  bool _discarded = false;
  int _webViewGeneration = 0;

  /// Rang du dernier affichage (attribué par le contrôleur, croissant) :
  /// les onglets affichés le moins récemment sont déchargés en premier.
  int lastActiveOrder = 0;

  /// Dernière fois que l'onglet a été affiché : au-delà du délai choisi dans
  /// les réglages, il est rangé dans « Onglets inactifs ».
  DateTime lastActiveAt;

  /// Groupe de l'onglet (géré par le contrôleur), ou null.
  String? groupId;

  /// Médias trouvés sur la page courante (clé = URL, sans doublon).
  final LinkedHashMap<String, DetectedMedia> _media = LinkedHashMap();

  /// URL à charger dès que la WebView sera créée.
  String? pendingUrl;

  String get url => _url;

  /// Site de la page (« site.ml »), calculé une fois par changement d'URL :
  /// il est lu pour chaque requête interceptée.
  String get site => _site;

  String get title => _title;
  double get progress => _progress;
  bool get isLoading => _isLoading;
  bool get canGoBack => _canGoBack;
  bool get canGoForward => _canGoForward;
  int get blockedCount => _blockedCount;
  List<DetectedMedia> get media => _media.values.toList(growable: false);

  /// Onglet déchargé : sa WebView est détruite pour libérer la mémoire,
  /// la page sera rechargée ([pendingUrl]) quand il sera de nouveau affiché.
  bool get isDiscarded => _discarded;

  /// Change à chaque fois que la WebView doit être recréée (moteur de rendu arrêté) :
  /// sert de clé au widget, qui reconstruit alors une WebView neuve.
  int get webViewGeneration => _webViewGeneration;

  /// Vrai tant qu'aucune page n'est ouverte : on affiche la page d'accueil.
  bool get isStartPage => _url.isEmpty;

  String get displayTitle {
    if (isStartPage) return isPrivate ? 'Onglet privé' : 'Nouvel onglet';
    return _title.isNotEmpty ? _title : _url;
  }

  // ---------------------------------------------------------------- mutations

  void onPageStarted(String url) {
    final bool newPage = url != _url;
    _setUrl(url);
    _isLoading = true;
    if (newPage) {
      // Nouvelle page : on repart de zéro pour les compteurs
      _blockedCount = 0;
      _media.clear();
    }
    notifyListeners();
  }

  void onPageFinished(String url) {
    _setUrl(url);
    _isLoading = false;
    _progress = 1;
    notifyListeners();
  }

  void updateProgress(double value) {
    _progress = value;
    notifyListeners();
  }

  void updateTitle(String? title) {
    _title = title ?? '';
    notifyListeners();
  }

  void updateUrl(String url) {
    _setUrl(url);
    notifyListeners();
  }

  void updateNavigation({required bool canGoBack, required bool canGoForward}) {
    _canGoBack = canGoBack;
    _canGoForward = canGoForward;
    notifyListeners();
  }

  /// Une ressource a été bloquée. L'interface est prévenue au plus toutes
  /// les [blockedNotifyDelay] (y compris pour les pubs chargées après la page).
  void incrementBlocked() {
    _blockedCount++;
    _blockedNotifyTimer ??= Timer(blockedNotifyDelay, () {
      _blockedNotifyTimer = null;
      notifyListeners();
    });
  }

  /// Ajoute un média ; retourne vrai s'il est nouveau.
  /// Au-delà de [AppConstants.maxMediaPerPage], les médias sont ignorés.
  bool addMedia(DetectedMedia media) {
    if (_media.containsKey(media.url) || _media.length >= AppConstants.maxMediaPerPage) {
      return false;
    }
    _media[media.url] = media;
    notifyListeners();
    return true;
  }

  /// Détruit la WebView (mémoire libérée). L'adresse et le titre sont gardés,
  /// la page est rechargée par [reactivate]. Sans effet sur la page d'accueil.
  void discard() {
    if (_discarded || isStartPage) return;
    _discarded = true;
    _resetPageState();
    notifyListeners();
  }

  /// L'onglet est de nouveau affiché : une WebView neuve recharge la page.
  void reactivate() {
    if (!_discarded) return;
    _discarded = false;
    _webViewGeneration++;
    notifyListeners();
  }

  /// Le moteur de rendu de la page s'est arrêté (manque de mémoire, plantage) :
  /// la WebView est inutilisable, on en recrée une qui recharge la page.
  void recreateWebView() {
    if (isStartPage) return;
    _discarded = false;
    _resetPageState();
    _webViewGeneration++;
    notifyListeners();
  }

  /// WebView abandonnée : la page en cours sera rechargée par la suivante.
  void _resetPageState() {
    webController = null;
    pendingUrl = _url;
    _isLoading = false;
    _progress = 0;
    _canGoBack = false;
    _canGoForward = false;
    _blockedCount = 0;
    _media.clear();
  }

  /// Retour à la page d'accueil de l'onglet.
  void resetToStartPage() {
    _discarded = false;
    pendingUrl = null;
    _setUrl('');
    _title = '';
    _progress = 0;
    _isLoading = false;
    _blockedCount = 0;
    _media.clear();
    notifyListeners();
  }

  void _setUrl(String url) {
    if (url == _url && (_site.isNotEmpty || url.isEmpty)) return;
    _url = url;
    _site = UrlUtils.siteOf(url);
  }

  @override
  void dispose() {
    _blockedNotifyTimer?.cancel();
    super.dispose();
  }
}
