import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_scope.dart';
import '../core/formatters.dart';
import '../core/theme.dart';
import '../core/url_utils.dart';
import '../services/download_service.dart';
import '../services/settings_service.dart';
import '../state/browser_controller.dart';
import '../state/browser_tab.dart';
import 'screens/bookmarks_screen.dart';
import 'screens/downloads_screen.dart';
import 'screens/extensions_screen.dart';
import 'screens/history_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/tabs_screen.dart';
import 'widgets/address_bar.dart';
import 'widgets/app_background.dart';
import 'widgets/fit_label.dart';
import 'widgets/media_sheet.dart';
import 'widgets/site_monogram.dart';
import 'widgets/tab_web_view.dart';
import '../core/app_icons.dart';

/// Écran principal du navigateur.
class BrowserScreen extends StatelessWidget {
  const BrowserScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final BrowserController browser = AppScope.of(context).browser;

    return ListenableBuilder(
      listenable: browser,
      builder: (BuildContext context, _) {
        final BrowserTab tab = browser.current;
        // Onglet privé : barres toujours sombres, pour qu'on le reconnaisse d'un coup d'œil
        final ThemeData chrome = tab.isPrivate ? AppTheme.dark() : Theme.of(context);
        final bool darkChrome = chrome.brightness == Brightness.dark;
        return PopScope(
          canPop: false,
          // Bouton retour Android : page précédente, puis accueil, puis sortie
          onPopInvokedWithResult: (bool didPop, Object? result) async {
            if (didPop) return;
            final bool handled = await browser.handleSystemBack();
            if (!handled) await SystemNavigator.pop();
          },
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: (darkChrome ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: chrome.colorScheme.surfaceContainer,
            ),
            child: Scaffold(
              backgroundColor: chrome.colorScheme.surface,
              // Accueil : dégradé violet derrière la barre d'adresse et la page
              body: Theme(
                data: chrome,
                child: AppBackground(
                  enabled: tab.isStartPage,
                  child: SafeArea(
                    bottom: false,
                    child: Column(
                      children: [
                        Theme(
                          data: chrome,
                          child: Material(
                            color: tab.isStartPage ? Colors.transparent : chrome.colorScheme.surface,
                            child: Column(
                              children: [
                                AddressBar(
                                  tab: tab,
                                  onSubmit: browser.openInput,
                                  onReloadOrStop: browser.reloadOrStop,
                                ),
                                _ProgressLine(tab: tab),
                              ],
                            ),
                          ),
                        ),
                        Expanded(
                          child: IndexedStack(
                            index: browser.currentIndex,
                            children: [
                              for (final BrowserTab t in browser.tabs)
                                TabWebView(
                                  key: ValueKey<int>(t.id),
                                  tab: t,
                                  onDownloadRequested: ({
                                    required String url,
                                    required String referer,
                                    String? suggestedName,
                                    String? mimeType,
                                    int? contentLength,
                                  }) =>
                                      _confirmDownload(
                                    context,
                                    url: url,
                                    referer: referer,
                                    suggestedName: suggestedName,
                                    mimeType: mimeType,
                                    contentLength: contentLength,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              floatingActionButton: _MediaButton(tab: tab),
              bottomNavigationBar: Theme(
                data: chrome,
                child: _BottomBar(browser: browser, tab: tab),
              ),
            ),
          ),
        );
      },
    );
  }

  /// Un lien de fichier a été touché : on demande confirmation.
  Future<void> _confirmDownload(
    BuildContext context, {
    required String url,
    required String referer,
    String? suggestedName,
    String? mimeType,
    int? contentLength,
  }) async {
    final DownloadService downloads = AppScope.of(context).downloads;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final NavigatorState navigator = Navigator.of(context);
    final String name = UrlUtils.sanitizeFileName(
      (suggestedName != null && suggestedName.isNotEmpty) ? suggestedName : UrlUtils.fileNameFromUrl(url),
    );
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        icon: const Icon(AppIcons.download),
        title: const Text('Télécharger ce fichier ?'),
        content: Text(
          contentLength != null && contentLength > 0 ? '$name\n${Formatters.bytes(contentLength)}' : name,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Télécharger')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      // Lien touché dans la page : la WebView aurait envoyé les cookies du site
      await downloads.enqueue(url: url, fileName: name, referer: referer, mimeType: mimeType);
    } on DownloadException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    messenger.showSnackBar(SnackBar(
      content: Text('Téléchargement de « $name »'),
      // Avec un bouton, Flutter garderait le message affiché jusqu'à ce qu'on le ferme
      persist: false,
      action: SnackBarAction(
        label: 'Voir',
        onPressed: () => navigator.push(
          MaterialPageRoute<void>(builder: (_) => const DownloadsScreen()),
        ),
      ),
    ));
  }
}

/// Fine barre de progression sous la barre d'adresse.
class _ProgressLine extends StatelessWidget {
  const _ProgressLine({required this.tab});

  final BrowserTab tab;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: tab,
      builder: (BuildContext context, _) => SizedBox(
        height: 2,
        child: tab.isLoading && tab.progress < 1
            ? LinearProgressIndicator(value: tab.progress > 0 ? tab.progress : null)
            : const SizedBox.shrink(),
      ),
    );
  }
}

/// Bouton flottant affiché quand des vidéos sont détectées.
class _MediaButton extends StatelessWidget {
  const _MediaButton({required this.tab});

  final BrowserTab tab;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: tab,
      builder: (BuildContext context, _) {
        final int count = tab.media.length;
        if (count == 0 || tab.isStartPage) return const SizedBox.shrink();
        return FloatingActionButton.extended(
          tooltip: 'Télécharger les vidéos de la page',
          onPressed: () => MediaSheet.show(context, tab),
          icon: const Icon(AppIcons.download),
          label: Text(
            count == 1 ? '1 vidéo' : '$count vidéos',
            style: const TextStyle(fontFeatures: AppTheme.tabularFigures),
          ),
        );
      },
    );
  }
}

/// Barre du bas : précédent, suivant, accueil, onglets, menu.
class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.browser, required this.tab});

  final BrowserController browser;
  final BrowserTab tab;

  @override
  Widget build(BuildContext context) {
    final DownloadService downloads = AppScope.of(context).downloads;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: Listenable.merge([tab, downloads]),
      builder: (BuildContext context, _) => DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: scheme.outlineVariant, width: 0.5)),
        ),
        child: BottomAppBar(
          height: 56,
          padding: EdgeInsets.zero,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              IconButton(
                tooltip: 'Précédent',
                icon: const Icon(AppIcons.back),
                onPressed: tab.isStartPage ? null : browser.goBack,
              ),
              IconButton(
                tooltip: 'Suivant',
                icon: const Icon(AppIcons.forward),
                onPressed: tab.canGoForward ? browser.goForward : null,
              ),
              IconButton(
                tooltip: 'Accueil',
                icon: Icon(tab.isStartPage ? AppIcons.homeActive : AppIcons.home),
                onPressed: browser.goHome,
              ),
              _TabsButton(browser: browser),
              IconButton(
                tooltip: downloads.activeCount > 0
                    ? 'Menu · ${downloads.activeCount} téléchargement(s) en cours'
                    : 'Menu',
                icon: Badge(
                  isLabelVisible: downloads.activeCount > 0,
                  smallSize: 8,
                  backgroundColor: scheme.primary,
                  child: const Icon(AppIcons.more),
                ),
                onPressed: () => _showMenu(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showMenu(BuildContext context) async {
    final AppScope scope = AppScope.of(context);
    final bool bookmarked = !tab.isStartPage && await scope.db.isBookmarked(tab.url);
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) => _MainMenu(
        browser: browser,
        tab: tab,
        bookmarked: bookmarked,
        rootContext: context,
      ),
    );
  }
}

class _TabsButton extends StatelessWidget {
  const _TabsButton({required this.browser});

  final BrowserController browser;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final int count = browser.tabs.length;
    return IconButton(
      tooltip: '$count onglet${count > 1 ? 's' : ''} ouvert${count > 1 ? 's' : ''}',
      onPressed: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const TabsScreen()),
      ),
      icon: Container(
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border.all(color: scheme.onSurface, width: 1.8),
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          '$count',
          textScaler: TextScaler.noScaling, // doit tenir dans le carré
          style: TextStyle(
            fontSize: count > 9 ? 10 : 12,
            fontWeight: FontWeight.w700,
            color: scheme.onSurface,
            fontFeatures: AppTheme.tabularFigures,
          ),
        ),
      ),
    );
  }
}

/// Menu principal : la page en cours, puis des tuiles comme les réglages
/// rapides d'Android (tout est visible sans faire défiler).
class _MainMenu extends StatelessWidget {
  const _MainMenu({
    required this.browser,
    required this.tab,
    required this.bookmarked,
    required this.rootContext,
  });

  final BrowserController browser;
  final BrowserTab tab;
  final bool bookmarked;
  final BuildContext rootContext; // contexte de l'écran (survit à la fermeture du menu)

  @override
  Widget build(BuildContext context) {
    final AppScope scope = AppScope.of(context);
    final SettingsService settings = scope.settings;
    final DownloadService downloads = scope.downloads;
    final ColorScheme scheme = Theme.of(context).colorScheme;

    void close() => Navigator.of(context).pop();
    void push(Widget screen) {
      close();
      Navigator.of(rootContext).push(MaterialPageRoute<void>(builder: (_) => screen));
    }

    void newTab({bool private = false}) {
      close();
      if (browser.newTab(isPrivate: private) == null) {
        ScaffoldMessenger.of(rootContext).showSnackBar(
          const SnackBar(content: Text("Nombre maximum d'onglets atteint")),
        );
      }
    }

    Future<void> toggleBookmark() async {
      close();
      if (bookmarked) {
        await scope.db.removeBookmark(tab.url);
      } else {
        await scope.db.addBookmark(tab.url, tab.title);
      }
      if (!rootContext.mounted) return;
      ScaffoldMessenger.of(rootContext).showSnackBar(SnackBar(
        content: Text(bookmarked ? 'Retiré des favoris' : 'Ajouté aux favoris'),
      ));
    }

    return SafeArea(
      child: ListenableBuilder(
        listenable: Listenable.merge([settings, downloads]),
        builder: (BuildContext context, _) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (tab.isStartPage)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Text('Menu', style: Theme.of(context).textTheme.titleMedium),
                      ),
                    )
                  else ...[
                    SiteMonogram(title: tab.title, url: tab.url, size: 40),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tab.displayTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          Text(
                            UrlUtils.displayUrl(tab.url),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                  IconButton.filledTonal(
                    tooltip: 'Paramètres',
                    icon: const Icon(AppIcons.settings),
                    onPressed: () => push(const SettingsScreen()),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _TileGrid(
                children: [
                  _MenuTile(icon: AppIcons.add, label: 'Nouvel onglet', onTap: newTab),
                  _MenuTile(
                    icon: AppIcons.privateTab,
                    label: 'Onglet privé',
                    onTap: () => newTab(private: true),
                  ),
                  _MenuTile(
                    icon: bookmarked ? AppIcons.bookmarkActive : AppIcons.bookmark,
                    label: bookmarked ? 'Retirer le favori' : 'Ajouter aux favoris',
                    selected: bookmarked,
                    onTap: tab.isStartPage ? null : toggleBookmark,
                  ),
                  _MenuTile(
                    icon: AppIcons.bookmarks,
                    label: 'Favoris',
                    onTap: () => push(const BookmarksScreen()),
                  ),
                  _MenuTile(
                    icon: AppIcons.history,
                    label: 'Historique',
                    onTap: () => push(const HistoryScreen()),
                  ),
                  _MenuTile(
                    icon: AppIcons.download,
                    label: 'Téléchargements',
                    badge: downloads.activeCount,
                    onTap: () => push(const DownloadsScreen()),
                  ),
                  _MenuTile(
                    icon: AppIcons.desktop,
                    label: 'Version ordinateur',
                    selected: settings.desktopMode,
                    toggle: true,
                    onTap: () => settings.desktopMode = !settings.desktopMode,
                  ),
                  _MenuTile(
                    icon: settings.dataSaver ? AppIcons.dataSaverActive : AppIcons.dataSaver,
                    label: 'Économie de données',
                    selected: settings.dataSaver,
                    toggle: true,
                    onTap: () => settings.dataSaver = !settings.dataSaver,
                  ),
                  _MenuTile(
                    icon: AppIcons.extensions,
                    label: 'Extensions',
                    onTap: () => push(const ExtensionsScreen()),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tuiles en lignes de même hauteur (3 par ligne sur téléphone, 2 si le texte est agrandi).
class _TileGrid extends StatelessWidget {
  const _TileGrid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    const double gap = 8;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        // Une tuile fait au moins ~105 dp de large, davantage si le texte est agrandi
        // (facteur mesuré à 14 sp : Android 14+ agrandit moins les grandes tailles)
        final double factor = MediaQuery.textScalerOf(context).scale(14) / 14;
        final double minTile = 105 * factor;
        final int columns = (constraints.maxWidth / minTile).floor().clamp(2, 5);
        final List<Widget> rows = [];
        for (int start = 0; start < children.length; start += columns) {
          final List<Widget> cells = [];
          for (int i = start; i < start + columns; i++) {
            if (i > start) cells.add(const SizedBox(width: gap));
            cells.add(Expanded(child: i < children.length ? children[i] : const SizedBox.shrink()));
          }
          if (rows.isNotEmpty) rows.add(const SizedBox(height: gap));
          rows.add(IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: cells),
          ));
        }
        return Column(children: rows);
      },
    );
  }
}

/// Tuile du menu. Les tuiles « interrupteur » se remplissent quand elles sont activées.
class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.toggle = false,
    this.badge = 0,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool selected;
  final bool toggle;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool enabled = onTap != null;
    final Color background = selected ? scheme.primaryContainer : scheme.surfaceContainerHigh;
    final Color foreground = !enabled
        ? scheme.onSurface.withValues(alpha: 0.38)
        : selected
            ? scheme.onPrimaryContainer
            : scheme.onSurface;

    return Semantics(
      button: !toggle,
      toggled: toggle ? selected : null,
      enabled: enabled,
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 84),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(6, 14, 6, 10),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Badge(
                    isLabelVisible: badge > 0,
                    label: Text('$badge'),
                    child: Icon(icon, color: foreground),
                  ),
                  const SizedBox(height: 8),
                  FitLabel(
                    label,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: foreground,
                          height: 1.2,
                          letterSpacing: 0,
                        ),
                  ),
                  if (toggle) ...[
                    const SizedBox(height: 2),
                    Text(
                      selected ? 'Activée' : 'Désactivée',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: selected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
                            letterSpacing: 0,
                          ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
