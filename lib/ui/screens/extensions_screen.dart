import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../core/app_icons.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../services/adblock/adblock_service.dart';
import '../../services/adblock/adblock_stats.dart';
import '../../services/adblock/filter_lists.dart';
import '../../services/settings_service.dart';
import 'adblock_exceptions_screen.dart';

/// Extensions intégrées au navigateur, chacune désactivable. Pour l'instant :
/// le bloqueur de publicités (adblock-rust, listes de uBlock Origin).
class ExtensionsScreen extends StatelessWidget {
  const ExtensionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppScope scope = AppScope.of(context);
    final SettingsService settings = scope.settings;
    final AdblockService adblock = scope.adblock;

    return Scaffold(
      appBar: AppBar(title: const Text('Extensions')),
      body: ListenableBuilder(
        listenable: Listenable.merge([settings, adblock, adblock.stats, adblock.exceptions]),
        builder: (BuildContext context, _) {
          final bool on = settings.adblockEnabled;
          final Set<String> enabled = settings.enabledFilterLists;
          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: _AdblockCard(settings: settings, adblock: adblock),
              ),
              const _Section('Options du bloqueur'),
              SwitchListTile(
                secondary: const Icon(AppIcons.hide),
                title: const Text('Cacher les emplacements de publicités'),
                subtitle: const Text('Masque les cadres vides et les éléments visés par les listes'),
                value: settings.cosmeticFiltering,
                onChanged: on ? (bool v) => settings.cosmeticFiltering = v : null,
              ),
              ListTile(
                leading: const Icon(AppIcons.allowedSites),
                title: const Text('Sites autorisés'),
                subtitle: Text(adblock.exceptions.sites.isEmpty
                    ? 'Aucun : publicités bloquées partout'
                    : '${adblock.exceptions.sites.length} site(s) où les publicités sont autorisées'),
                trailing: const Icon(AppIcons.chevronRight),
                enabled: on,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const AdblockExceptionsScreen()),
                ),
              ),
              const _Section('Listes de filtres'),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  'Les mêmes listes que uBlock Origin. Activer une liste la télécharge une fois, '
                  'puis elle est mise à jour avec les autres.',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ),
              for (final FilterList list in filterListCatalog)
                _FilterListTile(list: list, enabled: enabled.contains(list.id), adblock: adblock, active: on),
              const _Section('Mises à jour'),
              ListTile(
                leading: const Icon(AppIcons.update),
                title: const Text('Mettre à jour les listes'),
                subtitle: Text(_updateSubtitle(adblock)),
                trailing: adblock.isBusy
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : null,
                enabled: on && !adblock.isBusy,
                onTap: () => _update(context, adblock),
              ),
              SwitchListTile(
                secondary: const Icon(AppIcons.autoUpdate),
                title: const Text('Mise à jour automatique'),
                subtitle: const Text('Une fois par semaine, en Wi-Fi uniquement'),
                value: settings.blocklistAutoUpdate,
                onChanged: on ? (bool v) => settings.blocklistAutoUpdate = v : null,
              ),
              const _Credits(),
            ],
          );
        },
      ),
    );
  }

  static String _updateSubtitle(AdblockService adblock) {
    final String? downloading = adblock.downloadingList;
    if (downloading != null) {
      return 'Téléchargement de ${filterListById(downloading)?.name ?? 'la liste'}…';
    }
    if (adblock.isCompiling) return 'Préparation des listes…';
    final DateTime? last = adblock.lastUpdate;
    return last == null ? 'Jamais : listes intégrées à l’app' : 'Dernière mise à jour : ${Formatters.relativeDate(last)}';
  }

  static Future<void> _update(BuildContext context, AdblockService adblock) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      final int count = await adblock.updateFromRemote();
      messenger.showSnackBar(SnackBar(content: Text('Listes à jour : ${Formatters.count(count)} règles')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Mise à jour impossible : vérifiez la connexion ($e)')));
    }
  }
}

/// En-tête : l'interrupteur général du bloqueur, son état et son bilan.
class _AdblockCard extends StatelessWidget {
  const _AdblockCard({required this.settings, required this.adblock});

  final SettingsService settings;
  final AdblockService adblock;

  Future<void> _resetStats(BuildContext context, AdblockStats stats) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Remettre le bilan à zéro ?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remettre à zéro')),
        ],
      ),
    );
    if (ok == true) await stats.reset();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme text = Theme.of(context).textTheme;
    final bool on = settings.adblockEnabled;
    final AdblockStats stats = adblock.stats;
    final String engine = !on
        ? 'Désactivé : les pages s’affichent avec leurs publicités'
        : adblock.isCompiling
            ? 'Préparation des listes…'
            : adblock.usesNativeEngine
                ? '${Formatters.count(adblock.ruleCount)} règles actives'
                : 'Mode simplifié : ${Formatters.count(adblock.ruleCount)} domaines bloqués';

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 8, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: on ? scheme.primaryContainer : scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    on ? AppIcons.shieldActive : AppIcons.shieldOff,
                    color: on ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Bloqueur de publicités', style: text.titleMedium),
                      Text(
                        'Compatible avec les listes de uBlock Origin',
                        style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                Switch(value: on, onChanged: (bool v) => settings.adblockEnabled = v),
              ],
            ),
            const SizedBox(height: 12),
            Text(engine, style: text.bodyMedium?.copyWith(fontFeatures: AppTheme.tabularFigures)),
            if (on) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${Formatters.count(stats.blockedTotal)} publicités et traqueurs bloqués depuis le '
                      '${Formatters.date(stats.since)} · ≈ ${Formatters.bytes(stats.estimatedBytesSaved)} '
                      'économisés (estimation)',
                      style: text.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remettre le bilan à zéro',
                    icon: const Icon(AppIcons.reset, size: 20),
                    onPressed: () => _resetStats(context, stats),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FilterListTile extends StatelessWidget {
  const _FilterListTile({required this.list, required this.enabled, required this.adblock, required this.active});

  final FilterList list;
  final bool enabled;
  final AdblockService adblock;

  /// Bloqueur allumé (sinon les listes ne sont pas modifiables).
  final bool active;

  String get _status {
    if (adblock.downloadingList == list.id) return 'Téléchargement…';
    final DateTime? date = adblock.downloadedLists[list.id];
    if (date != null) return 'Mise à jour : ${Formatters.relativeDate(date)}';
    if (list.isBundled) return 'Intégrée à l’app';
    return 'Téléchargée à l’activation';
  }

  Future<void> _toggle(BuildContext context, bool value) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      await adblock.setListEnabled(list, value);
    } catch (e) {
      messenger.showSnackBar(SnackBar(
        content: Text('« ${list.name} » n’a pas pu être téléchargée : vérifiez la connexion'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      secondary: const Icon(AppIcons.filterList),
      title: Text(list.name),
      subtitle: Text('${list.description}\n$_status'),
      isThreeLine: true,
      value: enabled,
      onChanged: active && !adblock.isBusy ? (bool v) => _toggle(context, v) : null,
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(
          title,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(color: Theme.of(context).colorScheme.primary),
        ),
      );
}

/// Crédits et licences des composants du bloqueur.
class _Credits extends StatelessWidget {
  const _Credits();

  @override
  Widget build(BuildContext context) {
    final TextStyle? style =
        Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
      child: Text(
        'Moteur : adblock-rust de Brave (licence MPL 2.0). Listes intégrées : EasyList et EasyPrivacy, '
        '© The EasyList authors (licence CC BY-SA 3.0). Les autres listes sont téléchargées depuis le site '
        'de leurs auteurs. NexaBrowser n’est pas affilié à uBlock Origin.',
        style: style,
      ),
    );
  }
}
