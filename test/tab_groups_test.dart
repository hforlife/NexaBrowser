// Tests des groupes d'onglets et des onglets inactifs : « flutter test ».
import 'package:flutter_test/flutter_test.dart';
import 'package:nexa_browser/services/database_service.dart';
import 'package:nexa_browser/services/settings_service.dart';
import 'package:nexa_browser/state/browser_controller.dart';
import 'package:nexa_browser/state/browser_tab.dart';
import 'package:nexa_browser/state/tab_group.dart';
import 'package:nexa_browser/state/tab_session_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Horloge réglable : les tests avancent le temps à la main.
class _Clock {
  DateTime now = DateTime(2026, 12, 1, 12);
  DateTime call() => now;
}

Future<(BrowserController, SettingsService)> _controller({
  _Clock? clock,
  TabSession session = TabSession.empty,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final SettingsService settings = SettingsService();
  await settings.load();
  final BrowserController browser = BrowserController(
    db: DatabaseService(),
    settings: settings,
    session: session,
    clock: clock?.call,
  );
  return (browser, settings);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Groupes d\'onglets', () {
    test('nouveau groupe sans onglet : un onglet est ouvert dedans', () async {
      final (BrowserController browser, _) = await _controller();
      final TabGroup? g = browser.createGroup('Travail');
      expect(g, isNotNull);
      expect(browser.tabsIn(g!), hasLength(1));
      expect(browser.current.groupId, g.id);
    });

    test('ranger, retirer : un groupe vide disparaît', () async {
      final (BrowserController browser, _) = await _controller();
      browser.loadUrl('https://a.ml/');
      final BrowserTab a = browser.current;
      final TabGroup g = browser.createGroup('Foot', tab: a)!;
      expect(browser.groupOf(a), g);
      browser.removeFromGroup(a);
      expect(browser.groups, isEmpty);
      expect(a.groupId, isNull);
    });

    test('fermer le dernier onglet du groupe supprime le groupe', () async {
      final (BrowserController browser, _) = await _controller();
      browser.loadUrl('https://a.ml/');
      browser.newTab(url: 'https://b.ml/');
      final TabGroup g = browser.createGroup('Recettes', tab: browser.current)!;
      browser.closeGroup(g);
      expect(browser.groups, isEmpty);
      expect(browser.tabs.map((t) => t.url), ['https://a.ml/']);
    });

    test('dissocier garde les onglets', () async {
      final (BrowserController browser, _) = await _controller();
      final TabGroup g = browser.createGroup('Lecture')!;
      browser.newTab(group: g);
      browser.ungroup(g);
      expect(browser.groups, isEmpty);
      expect(browser.tabs, hasLength(3));
      expect(browser.tabs.every((t) => t.groupId == null), isTrue);
    });

    test('un onglet privé ne va dans aucun groupe', () async {
      final (BrowserController browser, _) = await _controller();
      final TabGroup g = browser.createGroup('Travail')!;
      final BrowserTab private = browser.newTab(isPrivate: true)!;
      browser.addToGroup(private, g);
      expect(private.groupId, isNull);
    });

    test('les groupes sont enregistrés et rouverts', () async {
      final (BrowserController browser, _) = await _controller();
      browser.loadUrl('https://a.ml/');
      final TabGroup g = browser.createGroup('Foot', tab: browser.current)!;
      browser.setGroupColor(g, 3);
      browser.newTab(url: 'https://b.ml/');

      final TabSession reread = TabSession.decode(browser.session.encode());
      expect(reread.groups, [const SavedGroup(id: 'g1', name: 'Foot', colorIndex: 3)]);
      expect(reread.tabs.map((t) => t.groupId), ['g1', null]);

      final (BrowserController restored, _) = await _controller(session: reread);
      expect(restored.groups.single.name, 'Foot');
      expect(restored.tabsIn(restored.groups.single).single.url, 'https://a.ml/');
      // Un nouveau groupe ne reprend pas l'identifiant d'un groupe rouvert
      expect(restored.createGroup('Autre')!.id, isNot('g1'));
    });

    test('relecture : groupe inconnu ignoré, groupe sans onglet supprimé', () {
      const String raw = '{"index":0,"tabs":[{"url":"https://a.ml/","title":"A","group":"g9"}],'
          '"groups":[{"id":"g1","name":"Vide","color":2}]}';
      final TabSession s = TabSession.decode(raw);
      expect(s.tabs.single.groupId, isNull);
      expect(s.groups, isEmpty);
    });
  });

  group('Onglets inactifs', () {
    test('rangés à part après le délai, sauf l\'onglet affiché', () async {
      final _Clock clock = _Clock();
      final (BrowserController browser, _) = await _controller(clock: clock);
      browser.loadUrl('https://ancien.ml/');
      final BrowserTab old = browser.current;
      clock.now = clock.now.add(const Duration(days: 30));
      browser.newTab(url: 'https://recent.ml/');
      expect(browser.inactiveTabs, [old]);

      // Affiché de nouveau : il redevient actif
      browser.switchTo(0);
      expect(browser.inactiveTabs, isEmpty);
    });

    test('« Jamais » : aucun onglet inactif', () async {
      final _Clock clock = _Clock();
      final (BrowserController browser, SettingsService settings) = await _controller(clock: clock);
      settings.inactiveTabDays = 0;
      browser.loadUrl('https://ancien.ml/');
      clock.now = clock.now.add(const Duration(days: 300));
      browser.newTab();
      expect(browser.inactiveTabs, isEmpty);
    });

    test('tout restaurer et tout fermer', () async {
      final _Clock clock = _Clock();
      final (BrowserController browser, _) = await _controller(clock: clock);
      browser.loadUrl('https://a.ml/');
      browser.newTab(url: 'https://b.ml/');
      clock.now = clock.now.add(const Duration(days: 22));
      browser.newTab(url: 'https://c.ml/');
      expect(browser.inactiveTabs, hasLength(2));

      browser.restoreInactiveTabs();
      expect(browser.inactiveTabs, isEmpty);

      clock.now = clock.now.add(const Duration(days: 22));
      browser.newTab();
      browser.closeInactiveTabs();
      expect(browser.tabs, hasLength(1));
      expect(browser.current.isStartPage, isTrue);
    });

    test('la date de dernière consultation est rouverte avec la session', () async {
      final _Clock clock = _Clock();
      final (BrowserController browser, _) = await _controller(clock: clock);
      browser.loadUrl('https://a.ml/');
      browser.newTab(url: 'https://b.ml/');
      final TabSession reread = TabSession.decode(browser.session.encode());
      expect(reread.tabs.first.lastActive, clock.now);

      clock.now = clock.now.add(const Duration(days: 25));
      final (BrowserController restored, _) = await _controller(clock: clock, session: reread);
      // L'onglet affiché à la fermeture (b) est rouvert, donc actif ; a est inactif
      expect(restored.inactiveTabs.map((t) => t.url), ['https://a.ml/']);
    });
  });
}
