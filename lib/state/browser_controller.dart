import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../core/constants.dart';
import '../core/url_utils.dart';
import '../services/database_service.dart';
import '../services/settings_service.dart';
import 'browser_tab.dart';
import 'tab_session_store.dart';

/// Gère la liste des onglets et la navigation de l'onglet actif.
///
/// Mémoire : au plus [AppConstants.maxLiveWebViews] pages restent chargées ;
/// les autres onglets sont déchargés et rechargés quand on les affiche.
/// Les onglets (hors navigation privée) sont enregistrés par [sessionStore]
/// et rouverts au démarrage suivant à partir de [session].
class BrowserController extends ChangeNotifier {
  BrowserController({
    required DatabaseService db,
    required SettingsService settings,
    TabSessionStore? sessionStore,
    TabSession session = TabSession.empty,
  })  : _db = db,
        _settings = settings,
        _sessionStore = sessionStore {
    _restore(session);
  }

  /// Délai de regroupement des enregistrements de la session.
  static const Duration sessionSaveDelay = Duration(seconds: 1);

  final DatabaseService _db;
  final SettingsService _settings;
  final TabSessionStore? _sessionStore;

  final List<BrowserTab> _tabs = [];
  int _currentIndex = 0;
  int _nextId = 1;
  int _activations = 0;
  Timer? _saveTimer;

  List<BrowserTab> get tabs => List.unmodifiable(_tabs);
  int get currentIndex => _currentIndex;
  BrowserTab get current => _tabs[_currentIndex];
  bool get canOpenTab => _tabs.length < AppConstants.maxTabs;

  // ------------------------------------------------------------------ onglets

  /// Onglets enregistrés : tous déchargés, sauf l'onglet affiché.
  void _restore(TabSession session) {
    for (final SavedTab saved in session.tabs) {
      _tabs.add(BrowserTab.restored(id: _nextId++, url: saved.url, title: saved.title));
    }
    if (_tabs.isEmpty) {
      newTab();
      return;
    }
    _currentIndex = session.currentIndex.clamp(0, _tabs.length - 1);
    current
      ..lastActiveOrder = ++_activations
      ..reactivate();
  }

  /// Ouvre un onglet (vide = page d'accueil). Retourne null si la limite est atteinte.
  BrowserTab? newTab({String? url, bool isPrivate = false}) {
    if (!canOpenTab) return null;
    final BrowserTab tab = BrowserTab(id: _nextId++, isPrivate: isPrivate);
    if (url != null && url.isNotEmpty) {
      tab.pendingUrl = url;
      tab.updateUrl(url);
    }
    _tabs.add(tab);
    _currentIndex = _tabs.length - 1;
    _activateCurrent();
    return tab;
  }

  void switchTo(int index) {
    if (index < 0 || index >= _tabs.length) return;
    _currentIndex = index;
    _activateCurrent();
  }

  void closeTab(BrowserTab tab) {
    final int index = _tabs.indexOf(tab);
    if (index == -1) return;
    _tabs.removeAt(index);
    // Pas de tab.dispose() ici : les widgets qui l'écoutent se détachent
    // eux-mêmes en se démontant ; l'objet est ensuite libéré par le ramasse-miettes.
    if (_tabs.isEmpty) {
      // Toujours au moins un onglet ouvert
      newTab();
      return;
    }
    if (_currentIndex >= _tabs.length) _currentIndex = _tabs.length - 1;
    if (index < _currentIndex) _currentIndex--;
    _activateCurrent();
  }

  /// Ferme tous les onglets privés (ex. bouton « Fermer la navigation privée »).
  void closePrivateTabs() {
    for (final BrowserTab tab in _tabs.where((t) => t.isPrivate).toList()) {
      closeTab(tab);
    }
  }

  /// L'onglet affiché recharge sa page s'il était déchargé ; les onglets en trop sont déchargés.
  void _activateCurrent() {
    current
      ..lastActiveOrder = ++_activations
      ..reactivate();
    _discardBeyond(AppConstants.maxLiveWebViews);
    notifyListeners();
    _scheduleSave();
  }

  /// Ne garde chargés que les [limit] onglets les plus récemment affichés.
  void _discardBeyond(int limit) {
    final BrowserTab shown = current;
    final List<BrowserTab> live = _tabs
        .where((BrowserTab t) => t != shown && !t.isStartPage && !t.isDiscarded)
        .toList()
      ..sort((BrowserTab a, BrowserTab b) => b.lastActiveOrder.compareTo(a.lastActiveOrder));
    // L'onglet affiché compte dans la limite
    for (final BrowserTab tab in live.skip(limit - 1)) {
      tab.discard();
    }
  }

  /// Le système manque de mémoire : seule la page affichée reste chargée.
  void discardBackgroundTabs() => _discardBeyond(1);

  /// Le moteur de rendu des pages s'est arrêté (toutes les WebView de l'app le
  /// partagent) : la page affichée est rechargée, les autres attendront d'être affichées.
  void onRendererGone(BrowserTab tab) {
    if (tab == current) {
      tab.recreateWebView();
    } else {
      tab.discard();
    }
  }

  // --------------------------------------------------------------- liens entrants

  /// Lien touché dans une autre app, ou texte partagé vers NexaBrowser.
  ///
  /// Ouvert dans l'onglet affiché s'il est sur la page d'accueil (et pas privé),
  /// sinon dans un nouvel onglet ; quand la limite est atteinte, dans l'onglet affiché.
  void openIncoming(String text) {
    final String url = UrlUtils.extractSharedUrl(text) ?? UrlUtils.resolveInput(text, _settings.searchEngine);
    if (url.isEmpty) return;
    if (current.isStartPage && !current.isPrivate) {
      loadUrl(url);
      return;
    }
    if (newTab(url: url) == null) loadUrl(url);
  }

  // --------------------------------------------------------------- navigation

  /// Ouvre ce que l'utilisateur a tapé (adresse ou recherche) dans l'onglet actif.
  void openInput(String input) {
    final String url = UrlUtils.resolveInput(input, _settings.searchEngine);
    if (url.isNotEmpty) loadUrl(url);
  }

  void loadUrl(String url, {BrowserTab? tab}) {
    final BrowserTab target = tab ?? current;
    final InAppWebViewController? controller = target.webController;
    if (target.isStartPage || target.isDiscarded || controller == null) {
      // La WebView n'existe pas encore : elle chargera l'URL à sa création
      target.pendingUrl = url;
      target.updateUrl(url);
      notifyListeners();
      _scheduleSave();
      return;
    }
    controller.loadUrl(urlRequest: URLRequest(url: WebUri(url)));
  }

  Future<void> goBack() async {
    final InAppWebViewController? c = current.webController;
    if (c != null && await c.canGoBack()) {
      await c.goBack();
    } else if (!current.isStartPage) {
      goHome();
    }
  }

  Future<void> goForward() async {
    final InAppWebViewController? c = current.webController;
    if (c != null && await c.canGoForward()) await c.goForward();
  }

  void reloadOrStop() {
    final InAppWebViewController? c = current.webController;
    if (c == null) return;
    current.isLoading ? c.stopLoading() : c.reload();
  }

  /// Affiche la page d'accueil dans l'onglet actif (la WebView est détruite).
  void goHome() {
    current.webController = null;
    current.resetToStartPage();
    notifyListeners();
    _scheduleSave();
  }

  /// Gestion du bouton retour Android. Retourne vrai si l'événement est consommé.
  Future<bool> handleSystemBack() async {
    final InAppWebViewController? c = current.webController;
    if (c != null && await c.canGoBack()) {
      await c.goBack();
      return true;
    }
    if (!current.isStartPage) {
      goHome();
      return true;
    }
    return false;
  }

  // ---------------------------------------------------------------- historique

  Future<void> recordVisit(BrowserTab tab) async {
    // Page terminée : adresse et titre de l'onglet à jour pour la session
    if (!tab.isPrivate) _scheduleSave();
    if (tab.isPrivate || tab.url.isEmpty) return;
    final Uri? uri = Uri.tryParse(tab.url);
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) return;
    await _db.addHistory(tab.url, tab.title);
  }

  // ------------------------------------------------------------------ session

  /// Onglets à rouvrir au prochain démarrage (les onglets privés sont exclus).
  TabSession get session {
    final List<BrowserTab> saved = _tabs.where((BrowserTab t) => !t.isPrivate).toList();
    final int shown = saved.indexOf(current);
    return TabSession(
      tabs: [for (final BrowserTab t in saved) SavedTab(url: t.url, title: t.title)],
      // Onglet privé affiché : on rouvrira le dernier onglet normal
      currentIndex: shown >= 0 ? shown : (saved.isEmpty ? 0 : saved.length - 1),
    );
  }

  void _scheduleSave() {
    if (_sessionStore == null) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(sessionSaveDelay, saveSessionNow);
  }

  /// Enregistre tout de suite (app mise en arrière-plan : elle peut être tuée).
  Future<void> saveSessionNow() async {
    _saveTimer?.cancel();
    _saveTimer = null;
    await _sessionStore?.save(session);
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    super.dispose();
  }
}
