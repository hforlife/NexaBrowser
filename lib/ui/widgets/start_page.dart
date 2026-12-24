import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../core/constants.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../core/url_utils.dart';
import '../../models/site_entry.dart';
import '../../services/adblock/adblock_service.dart';
import '../../services/settings_service.dart';
import 'site_monogram.dart';

/// Page d'accueil d'un onglet : les sites favoris d'abord, puis ce que le
/// bloqueur a fait économiser, puis les derniers sites visités.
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
    if (!widget.isPrivate) _recent ??= scope.db.history(limit: 30).then(_distinctSites);
  }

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

  @override
  Widget build(BuildContext context) {
    final Widget page = Builder(
      // Builder : la couleur de fond doit venir du thème de l'onglet (sombre s'il est privé)
      builder: (BuildContext context) => ColoredBox(
        color: Theme.of(context).colorScheme.surface,
        child: ListView(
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
            if (!widget.isPrivate) ...[
              const SizedBox(height: 20),
              const _SavingsBanner(),
              _RecentSites(future: _recent, onTap: widget.onSubmit),
            ],
          ],
        ),
      ),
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
              Icon(Icons.privacy_tip_outlined, color: scheme.primary),
              const SizedBox(width: 10),
              Text('Navigation privée', style: text.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 16),
          const _NoticeLine(
            icon: Icons.history_toggle_off,
            text: "Les pages visitées ne sont pas ajoutées à l'historique ni gardées en cache.",
          ),
          const SizedBox(height: 10),
          const _NoticeLine(
            icon: Icons.cookie_outlined,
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
                          Text(
                            link.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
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

/// Ce que le bloqueur a fait économiser, en Mo : l'unité des forfaits.
class _SavingsBanner extends StatelessWidget {
  const _SavingsBanner();

  @override
  Widget build(BuildContext context) {
    final AppScope scope = AppScope.of(context);
    final SettingsService settings = scope.settings;
    final AdblockService adblock = scope.adblock;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme text = Theme.of(context).textTheme;

    return ListenableBuilder(
      listenable: Listenable.merge([settings, adblock.stats]),
      builder: (BuildContext context, _) {
        if (!settings.adblockEnabled) return const SizedBox.shrink();
        final int blocked = adblock.stats.blockedTotal;
        final String title;
        final String detail;
        if (blocked == 0) {
          title = 'Bloqueur de publicités actif';
          detail = 'Les publicités bloquées et les données économisées s’afficheront ici.';
        } else {
          title = '≈ ${Formatters.bytes(adblock.stats.estimatedBytesSaved)} de forfait économisés';
          detail = '${Formatters.count(blocked)} publicité${blocked > 1 ? 's' : ''} '
              'et traqueur${blocked > 1 ? 's' : ''} bloqué${blocked > 1 ? 's' : ''} '
              'depuis le ${Formatters.date(adblock.stats.since)}';
        }
        return Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            border: Border.all(color: scheme.outlineVariant),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Icon(Icons.shield_outlined, color: scheme.primary),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: text.titleSmall?.copyWith(fontFeatures: AppTheme.tabularFigures),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      detail,
                      style: text.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Les derniers sites visités, pour reprendre là où on s'était arrêté.
class _RecentSites extends StatelessWidget {
  const _RecentSites({required this.future, required this.onTap});

  final Future<List<SiteEntry>>? future;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme text = Theme.of(context).textTheme;
    return FutureBuilder<List<SiteEntry>>(
      future: future,
      builder: (BuildContext context, AsyncSnapshot<List<SiteEntry>> snapshot) {
        final List<SiteEntry> entries = snapshot.data ?? const [];
        if (entries.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 28, 4, 4),
              child:
                  Text('Récemment visités', style: text.titleSmall?.copyWith(color: scheme.onSurfaceVariant)),
            ),
            for (final SiteEntry e in entries)
              ListTile(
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
          ],
        );
      },
    );
  }
}
