import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../services/adblock/adblock_service.dart';
import '../../services/adblock/adblock_stats.dart';
import '../../state/browser_tab.dart';
import '../screens/adblock_exceptions_screen.dart';
import '../../core/app_icons.dart';

/// Feuille ouverte depuis le bouclier : blocage sur ce site, statistiques.
class AdblockSheet extends StatelessWidget {
  const AdblockSheet({super.key, required this.tab});

  final BrowserTab tab;

  static Future<void> show(BuildContext context, BrowserTab tab) => showModalBottomSheet<void>(
        context: context,
        builder: (_) => AdblockSheet(tab: tab),
      );

  /// Change l'exception du site puis recharge la page pour l'appliquer.
  Future<void> _toggleSite(BuildContext context, AdblockService adblock) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool nowAllowed = await adblock.exceptions.toggle(tab.site);
    await tab.webController?.reload();
    messenger.showSnackBar(SnackBar(
      content: Text(nowAllowed
          ? 'Publicités autorisées sur ${tab.site}'
          : 'Publicités de nouveau bloquées sur ${tab.site}'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final AdblockService adblock = AppScope.of(context).adblock;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme text = Theme.of(context).textTheme;

    return ListenableBuilder(
      listenable: Listenable.merge([tab, adblock.exceptions, adblock.stats]),
      builder: (BuildContext context, _) {
        final bool active = adblock.isActiveOn(tab.site);
        final AdblockStats stats = adblock.stats;
        final int count = tab.blockedCount;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: active ? scheme.primaryContainer : scheme.surfaceContainerHighest,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        active ? AppIcons.shieldActive : AppIcons.shieldOff,
                        color: active ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(tab.site, style: text.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 2),
                          Text(
                            active
                                ? '$count publicité${count > 1 ? 's' : ''} et traqueur${count > 1 ? 's' : ''} '
                                    'bloqué${count > 1 ? 's' : ''} sur cette page'
                                : 'Bloqueur désactivé sur ce site',
                            style: text.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontFeatures: AppTheme.tabularFigures,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Bloquer les publicités sur ce site'),
                  subtitle: const Text("À désactiver si la page s'affiche mal ou refuse les bloqueurs"),
                  value: active,
                  onChanged: tab.site.isEmpty ? null : (_) => _toggleSite(context, adblock),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    border: Border.all(color: scheme.outlineVariant),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Depuis le ${Formatters.date(stats.since)}',
                        style: text.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _Figure(
                              value: '≈ ${Formatters.bytes(stats.estimatedBytesSaved)}',
                              label: 'de forfait économisés (estimation)',
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: _Figure(
                              value: Formatters.count(stats.blockedTotal),
                              label: 'publicités et traqueurs bloqués',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(AppIcons.allowedSites),
                  title: const Text('Sites autorisés'),
                  trailing: const Icon(AppIcons.chevronRight),
                  onTap: () {
                    final NavigatorState navigator = Navigator.of(context);
                    navigator.pop();
                    navigator.push(MaterialPageRoute<void>(builder: (_) => const AdblockExceptionsScreen()));
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Un chiffre et ce qu'il compte.
class _Figure extends StatelessWidget {
  const _Figure({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: text.titleLarge?.copyWith(
            fontWeight: FontWeight.w600,
            fontFeatures: AppTheme.tabularFigures,
          ),
        ),
        Text(label, style: text.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ],
    );
  }
}
