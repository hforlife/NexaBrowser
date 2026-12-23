import 'package:flutter/widgets.dart';

import 'browser_controller.dart';

/// Réagit aux événements du système qui concernent les onglets :
///  - manque de mémoire : on décharge les onglets en arrière-plan, avant
///    qu'Android ne ferme l'app ou n'arrête le moteur de rendu des pages ;
///  - app mise en arrière-plan : la session est enregistrée tout de suite
///    (Android peut ensuite fermer l'app sans prévenir) ;
///  - lien reçu d'une autre app : ouvert seulement une fois l'app visible.
class AppLifecycleHandler with WidgetsBindingObserver {
  AppLifecycleHandler(this._browser);

  final BrowserController _browser;

  /// Liens reçus pendant que l'app n'était pas au premier plan.
  final List<String> _pendingLinks = <String>[];

  void attach() => WidgetsBinding.instance.addObserver(this);

  void detach() => WidgetsBinding.instance.removeObserver(this);

  /// Lien touché dans une autre app, ou texte partagé vers NexaBrowser.
  ///
  /// Android livre le lien juste avant de remettre l'app au premier plan :
  /// la page n'est créée qu'une fois l'app visible (pas de WebView créée en
  /// arrière-plan, sans surface où s'afficher).
  void openLink(String link) {
    _pendingLinks.add(link);
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) _openPendingLinks();
  }

  void _openPendingLinks() {
    final List<String> links = List<String>.of(_pendingLinks);
    _pendingLinks.clear();
    links.forEach(_browser.openIncoming);
  }

  @override
  void didHaveMemoryPressure() => _browser.discardBackgroundTabs();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _openPendingLinks();
      case AppLifecycleState.paused || AppLifecycleState.detached:
        _browser.saveSessionNow();
      case AppLifecycleState.inactive || AppLifecycleState.hidden:
        break;
    }
  }
}
