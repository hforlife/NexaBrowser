import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../core/theme.dart';
import '../../core/url_utils.dart';
import '../../state/browser_controller.dart';
import '../../state/browser_tab.dart';
import '../widgets/site_monogram.dart';

/// Vue de tous les onglets ouverts : une grille de cartes, les onglets privés
/// à part (et sombres). Glisser une carte sur le côté ferme l'onglet.
class TabsScreen extends StatelessWidget {
  const TabsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final BrowserController browser = AppScope.of(context).browser;

    return ListenableBuilder(
      listenable: browser,
      builder: (BuildContext context, _) {
        final List<BrowserTab> tabs = browser.tabs;
        final List<BrowserTab> normal = tabs.where((t) => !t.isPrivate).toList();
        final List<BrowserTab> private = tabs.where((t) => t.isPrivate).toList();
        final BrowserTab current = browser.current;

        void open(BrowserTab tab) {
          browser.switchTo(tabs.indexOf(tab));
          Navigator.pop(context);
        }

        return Scaffold(
          appBar: AppBar(
            title: Text('${tabs.length} onglet${tabs.length > 1 ? 's' : ''}'),
            actions: [
              IconButton(
                tooltip: 'Nouvel onglet privé',
                icon: const Icon(Icons.privacy_tip_outlined),
                onPressed: () => _open(context, browser, isPrivate: true),
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: CustomScrollView(
            slivers: [
              if (normal.isNotEmpty)
                _TabGrid(tabs: normal, current: current, onOpen: open, onClose: browser.closeTab),
              if (private.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 8, 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Navigation privée · ${private.length}',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        TextButton(
                          onPressed: browser.closePrivateTabs,
                          child: const Text('Tout fermer'),
                        ),
                      ],
                    ),
                  ),
                ),
                _TabGrid(tabs: private, current: current, onOpen: open, onClose: browser.closeTab),
              ],
              // Place pour le bouton flottant
              const SliverToBoxAdapter(child: SizedBox(height: 96)),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _open(context, browser),
            icon: const Icon(Icons.add),
            label: const Text('Nouvel onglet'),
          ),
        );
      },
    );
  }

  void _open(BuildContext context, BrowserController browser, {bool isPrivate = false}) {
    if (browser.newTab(isPrivate: isPrivate) == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Nombre maximum d'onglets atteint")),
      );
      return;
    }
    Navigator.pop(context);
  }
}

class _TabGrid extends StatelessWidget {
  const _TabGrid({
    required this.tabs,
    required this.current,
    required this.onOpen,
    required this.onClose,
  });

  final List<BrowserTab> tabs;
  final BrowserTab current;
  final ValueChanged<BrowserTab> onOpen;
  final ValueChanged<BrowserTab> onClose;

  @override
  Widget build(BuildContext context) {
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 240,
          // En-tête fixe + texte qui suit la taille choisie dans Android
          mainAxisExtent: 64 + 88 * MediaQuery.textScalerOf(context).scale(14) / 14,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
        ),
        delegate: SliverChildBuilderDelegate(
          childCount: tabs.length,
          (BuildContext context, int i) {
            final BrowserTab tab = tabs[i];
            final Widget card = Dismissible(
              key: ValueKey<int>(tab.id),
              onDismissed: (_) => onClose(tab),
              child: _TabCard(
                tab: tab,
                selected: identical(tab, current),
                onOpen: () => onOpen(tab),
                onClose: () => onClose(tab),
              ),
            );
            return tab.isPrivate ? Theme(data: AppTheme.dark(), child: card) : card;
          },
        ),
      ),
    );
  }
}

class _TabCard extends StatelessWidget {
  const _TabCard({
    required this.tab,
    required this.selected,
    required this.onOpen,
    required this.onClose,
  });

  final BrowserTab tab;
  final bool selected;
  final VoidCallback onOpen;
  final VoidCallback onClose;

  /// État de l'onglet, en mots (pas seulement en couleur).
  String get _status {
    if (selected) return 'Affiché';
    if (tab.isStartPage) return '';
    if (tab.isDiscarded) return 'En veille';
    if (tab.isLoading) return 'Chargement…';
    return 'Ouvert';
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme text = Theme.of(context).textTheme;
    final String host = tab.isStartPage ? 'Nouvel onglet' : UrlUtils.hostOf(tab.url);

    return Semantics(
      selected: selected,
      child: Material(
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? scheme.primary : scheme.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 0, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    tab.isStartPage
                        ? Icon(
                            tab.isPrivate ? Icons.privacy_tip_outlined : Icons.add_circle_outline,
                            size: 24,
                            color: scheme.onSurfaceVariant,
                          )
                        : SiteMonogram(title: tab.title, url: tab.url, size: 24),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        host,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
                    IconButton(
                      tooltip: "Fermer l'onglet",
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: onClose,
                    ),
                  ],
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Text(
                      tab.isStartPage
                          ? (tab.isPrivate ? 'Onglet privé' : 'Page d’accueil')
                          : tab.displayTitle,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleSmall?.copyWith(height: 1.3),
                    ),
                  ),
                ),
                if (_status.isNotEmpty)
                  Row(
                    children: [
                      if (selected) ...[
                        Icon(Icons.check_circle, size: 14, color: scheme.primary),
                        const SizedBox(width: 4),
                      ] else if (tab.isDiscarded) ...[
                        Icon(Icons.bedtime_outlined, size: 14, color: scheme.onSurfaceVariant),
                        const SizedBox(width: 4),
                      ],
                      Expanded(
                        child: Text(
                          _status,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.labelSmall?.copyWith(
                            color: selected ? scheme.primary : scheme.onSurfaceVariant,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
