import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../core/app_icons.dart';
import '../../core/theme.dart';
import '../../core/url_utils.dart';
import '../../services/settings_service.dart';
import '../../state/browser_controller.dart';
import '../../state/browser_tab.dart';
import '../../state/tab_group.dart';
import '../widgets/app_background.dart';
import '../widgets/fit_label.dart';
import '../widgets/site_monogram.dart';
import 'settings_screen.dart' show inactiveTabsLabel, showInactiveTabsDialog;

/// Les onglets, rangés sur trois feuilles : onglets ordinaires (avec les
/// onglets inactifs regroupés en haut), onglets privés, groupes d'onglets.
class TabsScreen extends StatefulWidget {
  const TabsScreen({super.key});

  @override
  State<TabsScreen> createState() => _TabsScreenState();
}

enum _Action { newPrivate, newGroup, restoreInactive, closeInactive, closeAll, settings }

class _TabsScreenState extends State<TabsScreen> with SingleTickerProviderStateMixin {
  late final TabController _pages;
  bool _initialPageSet = false;

  @override
  void initState() {
    super.initState();
    _pages = TabController(length: 3, vsync: this);
    _pages.addListener(() => setState(() {})); // le bouton flottant suit la feuille
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // S'ouvre sur la feuille de l'onglet affiché
    if (_initialPageSet) return;
    _initialPageSet = true;
    final BrowserTab current = AppScope.of(context).browser.current;
    _pages.index = current.isPrivate ? 1 : (current.groupId != null ? 2 : 0);
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppScope scope = AppScope.of(context);
    final BrowserController browser = scope.browser;
    final SettingsService settings = scope.settings;

    return ListenableBuilder(
      listenable: Listenable.merge([browser, settings]),
      builder: (BuildContext context, _) {
        final List<BrowserTab> tabs = browser.tabs;
        final List<BrowserTab> inactive = browser.inactiveTabs;
        final List<BrowserTab> normal =
            tabs.where((t) => !t.isPrivate && t.groupId == null && !inactive.contains(t)).toList();
        final List<BrowserTab> private = tabs.where((t) => t.isPrivate).toList();
        final List<TabGroup> groups = browser.groups;
        final int normalCount = tabs.where((t) => !t.isPrivate && t.groupId == null).length;

        return AppBackground(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              title: Text('${tabs.length} onglet${tabs.length > 1 ? 's' : ''}'),
              actions: [
                PopupMenuButton<_Action>(
                  tooltip: 'Plus d’actions',
                  icon: const Icon(AppIcons.more),
                  onSelected: (_Action a) => _onAction(a, browser, settings),
                  itemBuilder: (BuildContext context) => [
                    const PopupMenuItem(
                      value: _Action.newPrivate,
                      child: _MenuRow(AppIcons.privateTab, 'Nouvel onglet privé'),
                    ),
                    const PopupMenuItem(
                      value: _Action.newGroup,
                      child: _MenuRow(AppIcons.tabGroupAdd, 'Nouveau groupe'),
                    ),
                    const PopupMenuDivider(),
                    PopupMenuItem(
                      value: _Action.restoreInactive,
                      enabled: inactive.isNotEmpty,
                      child: const _MenuRow(AppIcons.restore, 'Tout restaurer'),
                    ),
                    PopupMenuItem(
                      value: _Action.closeInactive,
                      enabled: inactive.isNotEmpty,
                      child: const _MenuRow(AppIcons.close, 'Fermer les onglets inactifs'),
                    ),
                    const PopupMenuItem(
                      value: _Action.closeAll,
                      child: _MenuRow(AppIcons.delete, 'Fermer tous les onglets'),
                    ),
                    const PopupMenuDivider(),
                    const PopupMenuItem(
                      value: _Action.settings,
                      child: _MenuRow(AppIcons.tabSettings, 'Paramètres des onglets'),
                    ),
                  ],
                ),
              ],
              bottom: TabBar(
                controller: _pages,
                tabs: [
                  Tab(child: FitLabel('Onglets · $normalCount', maxLines: 1)),
                  Tab(child: FitLabel('Privés · ${private.length}', maxLines: 1)),
                  Tab(child: FitLabel('Groupes · ${groups.length}', maxLines: 1)),
                ],
              ),
            ),
            body: TabBarView(
              controller: _pages,
              children: [
                _NormalPage(tabs: normal, inactive: inactive, browser: browser, settings: settings),
                _PrivatePage(tabs: private, browser: browser),
                _GroupsPage(groups: groups, browser: browser),
              ],
            ),
            floatingActionButton: _fab(browser),
          ),
        );
      },
    );
  }

  /// Un seul bouton flottant, adapté à la feuille affichée.
  Widget _fab(BrowserController browser) => switch (_pages.index) {
        1 => FloatingActionButton.extended(
            onPressed: () => _openNew(context, browser, isPrivate: true),
            icon: const Icon(AppIcons.privateTab),
            label: const Text('Onglet privé'),
          ),
        2 => FloatingActionButton.extended(
            onPressed: () => _newGroup(context, browser),
            icon: const Icon(AppIcons.tabGroupAdd),
            label: const Text('Nouveau groupe'),
          ),
        _ => FloatingActionButton.extended(
            onPressed: () => _openNew(context, browser),
            icon: const Icon(AppIcons.add),
            label: const Text('Nouvel onglet'),
          ),
      };

  Future<void> _onAction(_Action action, BrowserController browser, SettingsService settings) async {
    switch (action) {
      case _Action.newPrivate:
        _openNew(context, browser, isPrivate: true);
      case _Action.newGroup:
        _pages.animateTo(2);
        await _newGroup(context, browser);
      case _Action.restoreInactive:
        browser.restoreInactiveTabs();
      case _Action.closeInactive:
        browser.closeInactiveTabs();
      case _Action.closeAll:
        final bool ok = await _confirm(
          context,
          title: 'Fermer tous les onglets ?',
          message: 'Les ${browser.tabs.length} onglets seront fermés et les groupes supprimés.',
          action: 'Tout fermer',
        );
        if (ok) browser.closeTabs(browser.tabs);
      case _Action.settings:
        await showInactiveTabsDialog(context, settings);
    }
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 12),
          Flexible(child: Text(label)),
        ],
      );
}

// ------------------------------------------------------------------- actions

/// Ouvre un nouvel onglet et revient au navigateur.
void _openNew(BuildContext context, BrowserController browser, {bool isPrivate = false, TabGroup? group}) {
  if (browser.newTab(isPrivate: isPrivate, group: group) == null) {
    _tooMany(context);
    return;
  }
  Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst);
}

/// Affiche l'onglet et revient au navigateur.
void _show(BuildContext context, BrowserController browser, BrowserTab tab) {
  browser.switchTo(browser.tabs.indexOf(tab));
  Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst);
}

void _tooMany(BuildContext context) {
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(content: Text("Nombre maximum d'onglets atteint")),
  );
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async {
  final bool? ok = await showDialog<bool>(
    context: context,
    builder: (BuildContext context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(action)),
      ],
    ),
  );
  return ok ?? false;
}

/// Demande un nom de groupe (null si annulé).
Future<String?> _askGroupName(BuildContext context, {String initial = '', String action = 'Créer'}) {
  final TextEditingController name = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (BuildContext context) => AlertDialog(
      title: Text(initial.isEmpty ? 'Nouveau groupe' : 'Renommer le groupe'),
      content: TextField(
        controller: name,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        maxLength: 30,
        decoration: const InputDecoration(hintText: 'Travail, Recettes, Foot…'),
        onSubmitted: (String v) => Navigator.pop(context, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        FilledButton(onPressed: () => Navigator.pop(context, name.text), child: Text(action)),
      ],
    ),
  ).whenComplete(name.dispose);
}

/// Nouveau groupe : un nouvel onglet est ouvert dedans (ou [tab] y est rangé).
Future<void> _newGroup(BuildContext context, BrowserController browser, {BrowserTab? tab}) async {
  final String? name = await _askGroupName(context);
  if (name == null || !context.mounted) return;
  final TabGroup? group = browser.createGroup(name, tab: tab);
  if (group == null) {
    _tooMany(context);
  } else if (tab != null) {
    _grouped(context, group);
  }
}

/// « Rangé dans « Foot » » : l'onglet a quitté la feuille affichée.
void _grouped(BuildContext context, TabGroup group) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text('Rangé dans « ${group.name} », sur la feuille Groupes'),
    persist: false,
  ));
}

/// Appui long sur une carte : groupes et fermeture.
Future<void> _tabActions(BuildContext context, BrowserController browser, BrowserTab tab) {
  return showModalBottomSheet<void>(
    context: context,
    builder: (BuildContext sheet) {
      final TabGroup? group = browser.groupOf(tab);
      final Brightness brightness = Theme.of(sheet).brightness;
      void done() => Navigator.pop(sheet);
      return SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text(
                  tab.displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(sheet).textTheme.titleMedium,
                ),
              ),
              if (!tab.isPrivate) ...[
                for (final TabGroup g in browser.groups)
                  if (g != group)
                    ListTile(
                      leading: Icon(AppIcons.tabGroup, color: AppTheme.groupColor(g.colorIndex, brightness)),
                      title: Text('Ranger dans « ${g.name} »'),
                      onTap: () {
                        done();
                        browser.addToGroup(tab, g);
                        _grouped(context, g);
                      },
                    ),
                ListTile(
                  leading: const Icon(AppIcons.tabGroupAdd),
                  title: const Text('Nouveau groupe avec cet onglet'),
                  onTap: () {
                    done();
                    _newGroup(context, browser, tab: tab);
                  },
                ),
                if (group != null)
                  ListTile(
                    leading: const Icon(AppIcons.tabGroupLeave),
                    title: Text('Retirer de « ${group.name} »'),
                    onTap: () {
                      done();
                      browser.removeFromGroup(tab);
                    },
                  ),
              ],
              ListTile(
                leading: const Icon(AppIcons.close),
                title: const Text("Fermer l'onglet"),
                onTap: () {
                  done();
                  browser.closeTab(tab);
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );
    },
  );
}

// --------------------------------------------------------------------- pages

class _NormalPage extends StatefulWidget {
  const _NormalPage({required this.tabs, required this.inactive, required this.browser, required this.settings});

  final List<BrowserTab> tabs;
  final List<BrowserTab> inactive;
  final BrowserController browser;
  final SettingsService settings;

  @override
  State<_NormalPage> createState() => _NormalPageState();
}

class _NormalPageState extends State<_NormalPage> {
  bool _inactiveOpen = false;

  @override
  Widget build(BuildContext context) {
    if (widget.tabs.isEmpty && widget.inactive.isEmpty) {
      return const _EmptyState(
        icon: AppIcons.tabs,
        title: 'Aucun onglet ici',
        text: 'Les onglets rangés dans un groupe sont sur la feuille « Groupes ».',
      );
    }
    return CustomScrollView(
      slivers: [
        if (widget.inactive.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: _InactiveSection(
                tabs: widget.inactive,
                days: widget.settings.inactiveTabDays,
                open: _inactiveOpen,
                onToggle: () => setState(() => _inactiveOpen = !_inactiveOpen),
                browser: widget.browser,
              ),
            ),
          ),
        _TabGrid(tabs: widget.tabs, browser: widget.browser),
        const SliverToBoxAdapter(child: SizedBox(height: 96)),
      ],
    );
  }
}

class _PrivatePage extends StatelessWidget {
  const _PrivatePage({required this.tabs, required this.browser});

  final List<BrowserTab> tabs;
  final BrowserController browser;

  @override
  Widget build(BuildContext context) {
    if (tabs.isEmpty) {
      return const _EmptyState(
        icon: AppIcons.privateTab,
        title: 'Aucun onglet privé',
        text: "Les pages d'un onglet privé ne sont pas gardées dans l'historique.",
      );
    }
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    "Fermés, ils ne laissent aucune trace dans l'historique.",
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
                TextButton(onPressed: browser.closePrivateTabs, child: const Text('Tout fermer')),
              ],
            ),
          ),
        ),
        _TabGrid(tabs: tabs, browser: browser),
        const SliverToBoxAdapter(child: SizedBox(height: 96)),
      ],
    );
  }
}

class _GroupsPage extends StatelessWidget {
  const _GroupsPage({required this.groups, required this.browser});

  final List<TabGroup> groups;
  final BrowserController browser;

  @override
  Widget build(BuildContext context) {
    if (groups.isEmpty) {
      return const _EmptyState(
        icon: AppIcons.tabGroup,
        title: 'Aucun groupe',
        text: 'Rangez vos onglets par sujet : créez un groupe, ou faites un appui long '
            'sur un onglet puis « Nouveau groupe avec cet onglet ».',
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
      children: [
        for (final TabGroup g in groups) ...[
          _GroupCard(group: g, tabs: browser.tabsIn(g)),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.title, required this.text});

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(32, 32, 32, 96),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: scheme.onSurfaceVariant),
            const SizedBox(height: 12),
            Text(title, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text(
              text,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

// --------------------------------------------------------- onglets inactifs

/// Bloc repliable « Onglets inactifs », comme sur Chrome.
class _InactiveSection extends StatelessWidget {
  const _InactiveSection({
    required this.tabs,
    required this.days,
    required this.open,
    required this.onToggle,
    required this.browser,
  });

  final List<BrowserTab> tabs;
  final int days;
  final bool open;
  final VoidCallback onToggle;
  final BrowserController browser;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme text = Theme.of(context).textTheme;
    return Material(
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
              child: Row(
                children: [
                  Icon(AppIcons.inactive, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Onglets inactifs · ${tabs.length}', style: text.titleSmall),
                        Text(
                          inactiveTabsLabel(days),
                          style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  Icon(open ? AppIcons.collapse : AppIcons.expand, size: 20),
                ],
              ),
            ),
          ),
          if (open) ...[
            const Divider(),
            for (final BrowserTab tab in tabs)
              ListTile(
                leading: SiteMonogram(title: tab.title, url: tab.url, size: 32),
                title: Text(tab.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(UrlUtils.hostOf(tab.url), maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: IconButton(
                  tooltip: "Fermer l'onglet",
                  icon: const Icon(AppIcons.close, size: 18),
                  onPressed: () => browser.closeTab(tab),
                ),
                onTap: () => _show(context, browser, tab),
              ),
            OverflowBar(
              alignment: MainAxisAlignment.end,
              children: [
                TextButton(onPressed: browser.closeInactiveTabs, child: const Text('Tout fermer')),
                TextButton(onPressed: browser.restoreInactiveTabs, child: const Text('Tout restaurer')),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------- groupes

class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.group, required this.tabs});

  final TabGroup group;
  final List<BrowserTab> tabs;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme text = Theme.of(context).textTheme;
    final Color color = AppTheme.groupColor(group.colorIndex, Theme.of(context).brightness);
    return Material(
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => TabGroupScreen(group: group)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(AppIcons.tabGroup, color: color, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(group.name, style: text.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  Text(
                    '${tabs.length} onglet${tabs.length > 1 ? 's' : ''}',
                    style: text.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(width: 4),
                  Icon(AppIcons.chevronRight, size: 18, color: scheme.onSurfaceVariant),
                ],
              ),
              const SizedBox(height: 8),
              for (final BrowserTab t in tabs.take(3))
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    children: [
                      t.isStartPage
                          ? Icon(AppIcons.newTab, size: 20, color: scheme.onSurfaceVariant)
                          : SiteMonogram(title: t.title, url: t.url, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          t.isStartPage ? 'Page d’accueil' : t.displayTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                ),
              if (tabs.length > 3)
                Padding(
                  padding: const EdgeInsets.only(top: 6, left: 30),
                  child: Text(
                    'et ${tabs.length - 3} autre${tabs.length - 3 > 1 ? 's' : ''}',
                    style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _GroupAction { ungroup, close }

/// Les onglets d'un groupe : renommer, changer la couleur, dissocier, fermer.
class TabGroupScreen extends StatelessWidget {
  const TabGroupScreen({super.key, required this.group});

  final TabGroup group;

  Future<void> _pickColor(BuildContext context, BrowserController browser) => showModalBottomSheet<void>(
        context: context,
        builder: (BuildContext sheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (int i = 0; i < TabGroup.colorCount; i++)
                  Semantics(
                    button: true,
                    selected: i == group.colorIndex,
                    label: 'Couleur ${i + 1}',
                    child: InkResponse(
                      onTap: () {
                        browser.setGroupColor(group, i);
                        Navigator.pop(sheet);
                      },
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: AppTheme.groupColor(i, Theme.of(sheet).brightness),
                          shape: BoxShape.circle,
                          border: i == group.colorIndex
                              ? Border.all(color: Theme.of(sheet).colorScheme.onSurface, width: 3)
                              : null,
                        ),
                        child: i == group.colorIndex
                            ? Icon(AppIcons.selected, color: Theme.of(sheet).colorScheme.surface)
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final BrowserController browser = AppScope.of(context).browser;
    return ListenableBuilder(
      listenable: browser,
      builder: (BuildContext context, _) {
        // Groupe supprimé (dernier onglet fermé, dissocié) : retour à la liste
        if (!browser.groups.contains(group)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
          });
          return const SizedBox.shrink();
        }
        final List<BrowserTab> tabs = browser.tabsIn(group);
        final Color color = AppTheme.groupColor(group.colorIndex, Theme.of(context).brightness);
        return AppBackground(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              title: Row(
                children: [
                  Icon(AppIcons.tabGroup, color: color),
                  const SizedBox(width: 10),
                  Flexible(child: Text(group.name, overflow: TextOverflow.ellipsis)),
                ],
              ),
              actions: [
                IconButton(
                  tooltip: 'Renommer',
                  icon: const Icon(AppIcons.rename),
                  onPressed: () async {
                    final String? name = await _askGroupName(context, initial: group.name, action: 'Renommer');
                    if (name != null) browser.renameGroup(group, name);
                  },
                ),
                IconButton(
                  tooltip: 'Couleur',
                  icon: const Icon(AppIcons.color),
                  onPressed: () => _pickColor(context, browser),
                ),
                PopupMenuButton<_GroupAction>(
                  tooltip: 'Plus d’actions',
                  icon: const Icon(AppIcons.more),
                  onSelected: (_GroupAction a) async {
                    switch (a) {
                      case _GroupAction.ungroup:
                        browser.ungroup(group);
                      case _GroupAction.close:
                        final bool ok = await _confirm(
                          context,
                          title: 'Fermer le groupe ?',
                          message: 'Ses ${tabs.length} onglets seront fermés.',
                          action: 'Fermer',
                        );
                        if (ok) browser.closeGroup(group);
                    }
                  },
                  itemBuilder: (BuildContext context) => const [
                    PopupMenuItem(
                      value: _GroupAction.ungroup,
                      child: _MenuRow(AppIcons.tabGroupLeave, 'Dissocier (garder les onglets)'),
                    ),
                    PopupMenuItem(
                      value: _GroupAction.close,
                      child: _MenuRow(AppIcons.close, 'Fermer le groupe'),
                    ),
                  ],
                ),
              ],
            ),
            body: CustomScrollView(
              slivers: [
                _TabGrid(tabs: tabs, browser: browser),
                const SliverToBoxAdapter(child: SizedBox(height: 96)),
              ],
            ),
            floatingActionButton: FloatingActionButton.extended(
              onPressed: () => _openNew(context, browser, group: group),
              icon: const Icon(AppIcons.add),
              label: const Text('Nouvel onglet'),
            ),
          ),
        );
      },
    );
  }
}

// --------------------------------------------------------------------- cartes

class _TabGrid extends StatelessWidget {
  const _TabGrid({required this.tabs, required this.browser});

  final List<BrowserTab> tabs;
  final BrowserController browser;

  @override
  Widget build(BuildContext context) {
    final BrowserTab current = browser.current;
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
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
              onDismissed: (_) => browser.closeTab(tab),
              child: _TabCard(
                tab: tab,
                selected: identical(tab, current),
                onOpen: () => _show(context, browser, tab),
                onClose: () => browser.closeTab(tab),
                onMore: () => _tabActions(context, browser, tab),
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
    required this.onMore,
  });

  final BrowserTab tab;
  final bool selected;
  final VoidCallback onOpen;
  final VoidCallback onClose;
  final VoidCallback onMore;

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
      hint: 'Appui long pour ranger dans un groupe',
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
          onLongPress: onMore,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 0, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    tab.isStartPage
                        ? Icon(
                            tab.isPrivate ? AppIcons.privateTab : AppIcons.newTab,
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
                      icon: const Icon(AppIcons.close, size: 18),
                      onPressed: onClose,
                    ),
                  ],
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Text(
                      tab.isStartPage ? (tab.isPrivate ? 'Onglet privé' : 'Page d’accueil') : tab.displayTitle,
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
                        Icon(AppIcons.selected, size: 14, color: scheme.primary),
                        const SizedBox(width: 4),
                      ] else if (tab.isDiscarded) ...[
                        Icon(AppIcons.sleeping, size: 14, color: scheme.onSurfaceVariant),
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
