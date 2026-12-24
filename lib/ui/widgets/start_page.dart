import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../core/app_icons.dart';
import '../../core/constants.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../core/url_utils.dart';
import '../../models/site_entry.dart';
import '../../services/database_service.dart';
import '../../services/settings_service.dart';
import 'fit_label.dart';
import 'site_monogram.dart';

/// Page d'accueil d'un onglet : les sites favoris, puis (si l'utilisateur ne
/// l'a pas masquée) la liste des derniers sites visités.
///
/// Le fond est transparent : l'écran dessine le dégradé derrière.
class StartPage extends StatefulWidget {
  const StartPage({super.key, required this.isPrivate, required this.onSubmit});

  final bool isPrivate;
  final ValueChanged<String> onSubmit;

  @override
  State<StartPage> createState() => _StartPageState();
}

class _StartPageState extends State<StartPage> {
  static const int _maxTiles = 8;
  static const int _maxRecent = 3;

  Future<List<SiteEntry>>? _bookmarks;
  Future<List<SiteEntry>>? _recent;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final AppScope scope = AppScope.of(context);
    _bookmarks ??= scope.db.bookmarks();
    if (!widget.isPrivate) _recent ??= _loadRecent(scope.db);
  }

  Future<List<SiteEntry>> _loadRecent(DatabaseService db) => db.history(limit: 30).then(_distinctSites);

  /// Un seul lien par site : les dernières pages de sites différents.
  static List<SiteEntry> _distinctSites(List<SiteEntry> entries) {
    final Set<String> seen = {};
    final List<SiteEntry> result = [];
    for (final SiteEntry e in entries) {
      final String host = UrlUtils.hostOf(e.url);
      if (host.isEmpty || !seen.add(host)) continue;
      result.add(e);
      if (result.length == _maxRecent) break;
    }
    return result;
  }

  /// Une page a été retirée de l'historique : la liste est relue.
  void _reloadRecent() {
    setState(() => _recent = _loadRecent(AppScope.of(context).db));
  }

  @override
  Widget build(BuildContext context) {
    final Widget page = ListView(
      padding: const EdgeInsets.fromLTRB(16, 28, 16, 32),
      children: [
        if (widget.isPrivate) const _PrivateNotice(),
        FutureBuilder<List<SiteEntry>>(
          future: _bookmarks,
          builder: (BuildContext context, AsyncSnapshot<List<SiteEntry>> snapshot) {
            // Pendant le (très court) chargement, rien plutôt que les raccourcis par défaut
            if (snapshot.connectionState != ConnectionState.done) {
              return const SizedBox(height: 208);
            }
            final List<SiteEntry> saved = snapshot.data ?? const [];
            final List<QuickLink> links = saved.isNotEmpty
                ? saved.take(_maxTiles).map((e) => QuickLink(e.displayTitle, e.url)).toList()
                : defaultQuickLinks;
            return _QuickLinksGrid(links: links, onTap: widget.onSubmit);
          },
        ),
        if (!widget.isPrivate)
          _RecentSites(future: _recent, onTap: widget.onSubmit, onRemoved: _reloadRecent),
      ],
    );
    // Onglet privé : toujours sombre, pour qu'on le reconnaisse d'un coup d'œil
    return widget.isPrivate ? Theme(data: AppTheme.dark(), child: page) : page;
  }
}

/// En tête de la page d'un onglet privé : ce qui est gardé et ce qui ne l'est pas.
class _PrivateNotice extends StatelessWidget {
  const _PrivateNotice();

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(AppIcons.privateTab, color: scheme.primary, size: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Navigation privée',
                  style: text.titleLarge?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const _NoticeLine(
            icon: AppIcons.hide,
            text: "Les pages visitées ne sont pas ajoutées à l'historique ni gardées en cache.",
          ),
          const SizedBox(height: 10),
          const _NoticeLine(
            icon: AppIcons.cookie,
            text: 'Les cookies et les connexions aux sites restent partagés avec vos autres onglets.',
          ),
        ],
      ),
    );
  }
}

class _NoticeLine extends StatelessWidget {
  const _NoticeLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: scheme.onSurfaceVariant),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

class _QuickLinksGrid extends StatelessWidget {
  const _QuickLinksGrid({required this.links, required this.onTap});

  final List<QuickLink> links;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        // 4 par ligne sur téléphone, plus sur un écran large
        final int columns = (constraints.maxWidth / 90).floor().clamp(4, 8);
        final double width = constraints.maxWidth / columns;
        return Wrap(
          runSpacing: 8,
          children: [
            for (final QuickLink link in links)
              SizedBox(
                width: width,
                child: Tooltip(
                  message: UrlUtils.displayUrl(link.url),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => onTap(link.url),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                      child: Column(
                        children: [
                          SiteMonogram(title: link.title, url: link.url),
                          const SizedBox(height: 8),
                          FitLabel(
                            link.title,
                            maxLines: 1,
                            style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSurface),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Les derniers sites visités. « Masquer » cache la section (réglable dans
/// Paramètres › Affichage) ; glisser une ligne la retire de l'historique.
class _RecentSites extends StatelessWidget {
  const _RecentSites({required this.future, required this.onTap, required this.onRemoved});

  final Future<List<SiteEntry>>? future;
  final ValueChanged<String> onTap;
  final VoidCallback onRemoved;

  Future<void> _remove(BuildContext context, SiteEntry entry) async {
    final int? id = entry.id;
    if (id == null) return;
    await AppScope.of(context).db.deleteHistory(id);
    onRemoved();
  }

  void _hide(BuildContext context, SettingsService settings) {
    settings.showRecentSites = false;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: const Text('Sites récents masqués'),
      persist: false,
      action: SnackBarAction(label: 'Annuler', onPressed: () => settings.showRecentSites = true),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final SettingsService settings = AppScope.of(context).settings;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme text = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: settings,
      builder: (BuildContext context, _) {
        if (!settings.showRecentSites) return const SizedBox.shrink();
        return FutureBuilder<List<SiteEntry>>(
          future: future,
          builder: (BuildContext context, AsyncSnapshot<List<SiteEntry>> snapshot) {
            final List<SiteEntry> entries = snapshot.data ?? const [];
            if (entries.isEmpty) return const SizedBox.shrink();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 24, 0, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Récemment visités',
                          style: text.titleSmall?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => _hide(context, settings),
                        icon: const Icon(AppIcons.hide, size: 18),
                        label: const Text('Masquer'),
                      ),
                    ],
                  ),
                ),
                for (final SiteEntry e in entries)
                  Dismissible(
                    key: ValueKey<String>('recent-${e.id}-${e.url}'),
                    onDismissed: (_) => _remove(context, e),
                    background: const _RemoveBackground(alignment: Alignment.centerLeft),
                    secondaryBackground: const _RemoveBackground(alignment: Alignment.centerRight),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      leading: SiteMonogram(title: e.displayTitle, url: e.url, size: 40),
                      title: Text(e.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        '${UrlUtils.hostOf(e.url)} · ${Formatters.relativeDate(e.date)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => onTap(e.url),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

/// Fond révélé en glissant une ligne : « Retirer de l'historique ».
class _RemoveBackground extends StatelessWidget {
  const _RemoveBackground({required this.alignment});

  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(AppIcons.delete, size: 18, color: scheme.onErrorContainer),
          const SizedBox(width: 8),
          Text("Retirer de l'historique", style: TextStyle(color: scheme.onErrorContainer)),
        ],
      ),
    );
  }
}
