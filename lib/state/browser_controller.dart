import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../core/constants.dart';
import '../core/url_utils.dart';
import '../services/database_service.dart';
import '../services/settings_service.dart';
import 'browser_tab.dart';
import 'tab_group.dart';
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
    DateTime Function()? clock,
  })  : _db = db,
        _settings = settings,
        _sessionStore = sessionStore,
        _clock = clock ?? DateTime.now {
    _restore(session);
  }

  /// Délai de regroupement des enregistrements de la session.
  static const Duration sessionSaveDelay = Duration(seconds: 1);

  final DatabaseService _db;
  final SettingsService _settings;
  final TabSessionStore? _sessionStore;
  final DateTime Function() _clock;
  final List<TabGroup> _groups = [];
  int _nextGroupId = 1;

  final List<BrowserTab> _tabs = [];
  int _currentIndex = 0;
  int _nextId = 1;
  int _activations = 0;
  Timer? _saveTimer;

  List<BrowserTab> get tabs => List.unmodifiable(_tabs);
  int get currentIndex => _currentIndex;
  BrowserTab get current => _tabs[_currentIndex];
  bool get canOpenTab => _tabs.length < AppConstants.maxTabs;
  List<TabGroup> get groups => List.unmodifiable(_groups);

  // ------------------------------------------------------------------ onglets

  /// Onglets enregistrés : tous déchargés, sauf l'onglet affiché.
  void _restore(TabSession session) {
    for (final SavedGroup g in session.groups) {
      _groups.add(TabGroup(id: g.id, name: g.name, colorIndex: g.colorIndex));
      final int? n = int.tryParse(g.id.replaceFirst('g', ''));
      if (n != null && n >= _nextGroupId) _nextGroupId = n + 1;
    }
    for (final SavedTab saved in session.tabs) {
      _tabs.add(BrowserTab.restored(
        id: _nextId++,
        url: saved.url,
        title: saved.title,
        lastActiveAt: saved.lastActive ?? _clock(),
        groupId: saved.groupId,
      ));
    }
    if (_tabs.isEmpty) {
      newTab();
      return;
    }
    _currentIndex = session.currentIndex.clamp(0, _tabs.length - 1);
    current
      ..lastActiveOrder = ++_activations
      ..lastActiveAt = _clock()
      ..reactivate();
  }

  /// Ouvre un onglet (vide = page d'accueil). Retourne null si la limite est atteinte.
  BrowserTab? newTab({String? url, bool isPrivate = false, TabGroup? group}) {
    if (!canOpenTab) return null;
    final BrowserTab tab = BrowserTab(id: _nextId++, isPrivate: isPrivate, lastActiveAt: _clock());
    if (group != null && !isPrivate) tab.groupId = group.id;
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
    _dropEmptyGroups();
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
      ..lastActiveAt = _clock()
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

  // --------------------------------------------------------- onglets inactifs

  /// Onglet normal non affiché depuis plus longtemps que le délai des réglages.
  bool isInactive(BrowserTab tab) {
    final int days = _settings.inactiveTabDays;
    if (days <= 0 || tab.isPrivate || identical(tab, current)) return false;
    return _clock().difference(tab.lastActiveAt) > Duration(days: days);
  }

  List<BrowserTab> get inactiveTabs => _tabs.where(isInactive).toList();

  /// Remet tous les onglets inactifs parmi les onglets ordinaires.
  void restoreInactiveTabs() {
    final DateTime now = _clock();
    for (final BrowserTab tab in inactiveTabs) {
      tab.lastActiveAt = now;
    }
    notifyListeners();
    _scheduleSave();
  }

  void closeInactiveTabs() => closeTabs(inactiveTabs);

  /// Ferme plusieurs onglets d'un coup (il reste toujours au moins un onglet).
  void closeTabs(Iterable<BrowserTab> tabs) {
    for (final BrowserTab tab in tabs.toList()) {
      closeTab(tab);
    }
  }

  // ------------------------------------------------------------------- groupes

  TabGroup? groupOf(BrowserTab tab) {
    if (tab.groupId == null) return null;
    for (final TabGroup g in _groups) {
      if (g.id == tab.groupId) return g;
    }
    return null;
  }

  List<BrowserTab> tabsIn(TabGroup group) => _tabs.where((BrowserTab t) => t.groupId == group.id).toList();

  /// Crée un groupe ; avec [tab], l'onglet y est rangé, sinon un nouvel onglet
  /// est ouvert dedans (un groupe n'existe jamais sans onglet).
  /// Retourne null si un nouvel onglet était nécessaire et que la limite est atteinte.
  TabGroup? createGroup(String name, {BrowserTab? tab}) {
    if (tab == null && !canOpenTab) return null;
    final TabGroup group = TabGroup(
      id: 'g${_nextGroupId++}',
      name: name.trim().isEmpty ? 'Groupe' : name.trim(),
      colorIndex: _groups.length % TabGroup.colorCount,
    );
    _groups.add(group);
    if (tab != null) {
      addToGroup(tab, group);
    } else {
      newTab(group: group);
    }
    return group;
  }

  void addToGroup(BrowserTab tab, TabGroup group) {
    if (tab.isPrivate) return;
    tab.groupId = group.id;
    _dropEmptyGroups();
    notifyListeners();
    _scheduleSave();
  }

  void removeFromGroup(BrowserTab tab) {
    tab.groupId = null;
    _dropEmptyGroups();
    notifyListeners();
    _scheduleSave();
  }

  void renameGroup(TabGroup group, String name) {
    if (name.trim().isEmpty) return;
    group.name = name.trim();
    notifyListeners();
    _scheduleSave();
  }

  void setGroupColor(TabGroup group, int colorIndex) {
    group.colorIndex = colorIndex.clamp(0, TabGroup.colorCount - 1);
    notifyListeners();
    _scheduleSave();
  }

  /// Supprime le groupe ; ses onglets restent ouverts, sans groupe.
  void ungroup(TabGroup group) {
    for (final BrowserTab tab in tabsIn(group)) {
      tab.groupId = null;
    }
    _groups.remove(group);
    notifyListeners();
    _scheduleSave();
  }

  /// Ferme tous les onglets du groupe (le groupe disparaît avec eux).
  void closeGroup(TabGroup group) => closeTabs(tabsIn(group));

  void _dropEmptyGroups() {
    _groups.removeWhere((TabGroup g) => !_tabs.any((BrowserTab t) => t.groupId == g.id));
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
      tabs: [
        for (final BrowserTab t in saved)
          SavedTab(url: t.url, title: t.title, lastActive: t.lastActiveAt, groupId: t.groupId),
      ],
      // Onglet privé affiché : on rouvrira le dernier onglet normal
      currentIndex: shown >= 0 ? shown : (saved.isEmpty ? 0 : saved.length - 1),
      groups: [
        for (final TabGroup g in _groups)
          if (saved.any((BrowserTab t) => t.groupId == g.id))
            SavedGroup(id: g.id, name: g.name, colorIndex: g.colorIndex),
      ],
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
