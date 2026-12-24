import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../app_scope.dart';
import '../../core/constants.dart';
import '../../core/formatters.dart';
import '../../services/adblock/adblock_service.dart';
import '../../services/settings_service.dart';
import 'extensions_screen.dart';
import '../../core/app_icons.dart';

/// Paramètres du navigateur.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Future<void> _clearBrowsingData() async {
    final AppScope scope = AppScope.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Effacer les données de navigation ?'),
        content: const Text('Cookies, cache, données des sites et historique seront supprimés. '
            'Vous serez déconnecté des sites.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Effacer')),
        ],
      ),
    );
    if (ok != true) return;
    await CookieManager.instance().deleteAllCookies();
    await InAppWebViewController.clearAllCache();
    // localStorage, IndexedDB, bases Web SQL des sites
    await WebStorageManager.instance().deleteAllData();
    await scope.db.clearHistory();
    messenger.showSnackBar(const SnackBar(content: Text('Données de navigation effacées')));
  }

  @override
  Widget build(BuildContext context) {
    final AppScope scope = AppScope.of(context);
    final SettingsService settings = scope.settings;
    final AdblockService adblock = scope.adblock;

    return Scaffold(
      appBar: AppBar(title: const Text('Paramètres')),
      body: ListenableBuilder(
        listenable: Listenable.merge([settings, adblock]),
        builder: (BuildContext context, _) => ListView(
          children: [
            const _Section('Recherche'),
            RadioGroup<SearchEngine>(
              groupValue: settings.searchEngine,
              onChanged: (SearchEngine? v) {
                if (v != null) settings.searchEngine = v;
              },
              child: Column(
                children: [
                  for (final SearchEngine engine in SearchEngine.values)
                    RadioListTile<SearchEngine>(title: Text(engine.label), value: engine),
                ],
              ),
            ),
            const _Section('Confidentialité et publicités'),
            ListTile(
              leading: const Icon(AppIcons.extensions),
              title: const Text('Extensions'),
              subtitle: Text(settings.adblockEnabled
                  ? 'Bloqueur de publicités activé · ${Formatters.count(adblock.ruleCount)} règles'
                  : 'Bloqueur de publicités désactivé'),
              trailing: const Icon(AppIcons.chevronRight),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const ExtensionsScreen()),
              ),
            ),
            ListTile(
              leading: const Icon(AppIcons.clearData),
              title: const Text('Effacer les données de navigation'),
              onTap: _clearBrowsingData,
            ),
            const _Section('Données mobiles'),
            SwitchListTile(
              secondary: const Icon(AppIcons.dataSaver),
              title: const Text('Économie de données'),
              subtitle: const Text('Les images ne sont pas chargées, les vidéos ne démarrent pas seules'),
              value: settings.dataSaver,
              onChanged: (bool v) => settings.dataSaver = v,
            ),
            const _Section('Vidéos'),
            SwitchListTile(
              secondary: const Icon(AppIcons.videoDetection),
              title: const Text('Détecter les vidéos'),
              subtitle: const Text('Affiche un bouton pour télécharger les vidéos des pages'),
              value: settings.mediaDetection,
              onChanged: (bool v) => settings.mediaDetection = v,
            ),
            SwitchListTile(
              secondary: const Icon(AppIcons.play),
              title: const Text('Lecture automatique des vidéos'),
              subtitle: Text(settings.dataSaver
                  ? "Désactivée par l'économie de données"
                  : 'Consomme des données sans que vous touchiez la vidéo'),
              value: settings.autoplayVideos,
              onChanged: settings.dataSaver ? null : (bool v) => settings.autoplayVideos = v,
            ),
            const _Section('Affichage'),
            SwitchListTile(
              secondary: const Icon(AppIcons.desktop),
              title: const Text('Version ordinateur par défaut'),
              value: settings.desktopMode,
              onChanged: (bool v) => settings.desktopMode = v,
            ),
            SwitchListTile(
              secondary: const Icon(AppIcons.history),
              title: const Text("Sites récents sur l'accueil"),
              subtitle: const Text('Les 3 derniers sites visités, sous les raccourcis'),
              value: settings.showRecentSites,
              onChanged: (bool v) => settings.showRecentSites = v,
            ),
            const _Section('Onglets'),
            ListTile(
              leading: const Icon(AppIcons.inactive),
              title: const Text('Onglets inactifs'),
              subtitle: Text(inactiveTabsLabel(settings.inactiveTabDays)),
              trailing: const Icon(AppIcons.chevronRight),
              onTap: () => showInactiveTabsDialog(context, settings),
            ),
            const _Section('À propos'),
            const ListTile(
              leading: Icon(AppIcons.info),
              title: Text(AppConstants.appName),
              subtitle: Text('Version 0.1.0'),
            ),
          ],
        ),
      ),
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
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: Theme.of(context).colorScheme.primary,
              ),
        ),
      );
}

/// « Après 21 jours sans consultation » / « Jamais ».
String inactiveTabsLabel(int days) =>
    days <= 0 ? 'Jamais : tous les onglets restent dans la grille' : 'Rangés à part après $days jours sans consultation';

/// Choix du délai avant qu'un onglet passe dans « Onglets inactifs ».
Future<void> showInactiveTabsDialog(BuildContext context, SettingsService settings) async {
  final int? days = await showDialog<int>(
    context: context,
    builder: (BuildContext context) => SimpleDialog(
      title: const Text('Ranger les onglets inactifs'),
      children: [
        RadioGroup<int>(
          groupValue: settings.inactiveTabDays,
          onChanged: (int? v) => Navigator.pop(context, v),
          child: Column(
            children: [
              for (final int d in SettingsService.inactiveTabDayChoices)
                RadioListTile<int>(
                  value: d,
                  title: Text(d <= 0 ? 'Jamais' : 'Après $d jours'),
                ),
            ],
          ),
        ),
      ],
    ),
  );
  if (days != null) settings.inactiveTabDays = days;
}
