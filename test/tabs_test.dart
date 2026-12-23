// Tests des onglets (déchargement, session, liens entrants) et des liens
// échangés avec les autres apps : « flutter test ».
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexa_browser/core/constants.dart';
import 'package:nexa_browser/core/intent_uri.dart';
import 'package:nexa_browser/core/url_utils.dart';
import 'package:nexa_browser/models/detected_media.dart';
import 'package:nexa_browser/services/database_service.dart';
import 'package:nexa_browser/services/settings_service.dart';
import 'package:nexa_browser/state/app_lifecycle_handler.dart';
import 'package:nexa_browser/state/browser_controller.dart';
import 'package:nexa_browser/state/browser_tab.dart';
import 'package:nexa_browser/state/tab_session_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Contrôleur sans base ni enregistrement (aucune visite n'est enregistrée ici).
Future<BrowserController> _controller({TabSession session = TabSession.empty}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final SettingsService settings = SettingsService();
  await settings.load();
  return BrowserController(db: DatabaseService(), settings: settings, session: session);
}

/// Onglets chargés en mémoire (ni page d'accueil, ni déchargés).
int _liveCount(BrowserController browser) =>
    browser.tabs.where((BrowserTab t) => !t.isStartPage && !t.isDiscarded).length;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('BrowserController : mémoire', () {
    test('au-delà de la limite, les onglets les moins récents sont déchargés', () async {
      final BrowserController browser = await _controller();
      browser.loadUrl('https://site0.ml/');
      for (int i = 1; i <= 4; i++) {
        browser.newTab(url: 'https://site$i.ml/');
      }
      expect(_liveCount(browser), AppConstants.maxLiveWebViews);
      // Les deux premiers onglets ouverts sont déchargés, adresse et page à recharger gardées
      expect(browser.tabs[0].isDiscarded, isTrue);
      expect(browser.tabs[1].isDiscarded, isTrue);
      expect(browser.tabs[0].url, 'https://site0.ml/');
      expect(browser.tabs[0].pendingUrl, 'https://site0.ml/');
      expect(browser.current.isDiscarded, isFalse);
    });

    test('revenir sur un onglet déchargé le recharge et décharge le plus ancien', () async {
      final BrowserController browser = await _controller();
      browser.loadUrl('https://site0.ml/');
      for (int i = 1; i <= 3; i++) {
        browser.newTab(url: 'https://site$i.ml/');
      }
      final BrowserTab first = browser.tabs[0];
      expect(first.isDiscarded, isTrue);
      final int generation = first.webViewGeneration;

      browser.switchTo(0);
      expect(first.isDiscarded, isFalse);
      expect(first.webViewGeneration, generation + 1); // WebView neuve
      expect(browser.tabs[1].isDiscarded, isTrue); // le moins récemment affiché
      expect(_liveCount(browser), AppConstants.maxLiveWebViews);
    });

    test('manque de mémoire : seule la page affichée reste chargée', () async {
      final BrowserController browser = await _controller();
      browser.loadUrl('https://a.ml/');
      browser.newTab(url: 'https://b.ml/');
      browser.newTab(url: 'https://c.ml/');
      browser.discardBackgroundTabs();
      expect(_liveCount(browser), 1);
      expect(browser.current.url, 'https://c.ml/');
      expect(browser.current.isDiscarded, isFalse);
    });

    test('moteur de rendu arrêté : page affichée recréée, les autres déchargées', () async {
      final BrowserController browser = await _controller();
      browser.loadUrl('https://a.ml/');
      final BrowserTab background = browser.current;
      browser.newTab(url: 'https://b.ml/');
      final BrowserTab shown = browser.current;
      final int generation = shown.webViewGeneration;

      browser.onRendererGone(background);
      browser.onRendererGone(shown);
      expect(background.isDiscarded, isTrue);
      expect(shown.isDiscarded, isFalse);
      expect(shown.webViewGeneration, generation + 1);
      expect(shown.pendingUrl, 'https://b.ml/');
    });

    test('la page d\'accueil n\'est jamais déchargée', () async {
      final BrowserController browser = await _controller();
      browser.current.discard();
      expect(browser.current.isDiscarded, isFalse);
      expect(browser.current.isStartPage, isTrue);
    });

    test('fermer l\'onglet affiché recharge son voisin s\'il était déchargé', () async {
      final BrowserController browser = await _controller();
      browser.loadUrl('https://a.ml/');
      browser.newTab(url: 'https://b.ml/');
      browser.discardBackgroundTabs();
      expect(browser.tabs[0].isDiscarded, isTrue);
      browser.closeTab(browser.current);
      expect(browser.current.url, 'https://a.ml/');
      expect(browser.current.isDiscarded, isFalse);
    });
  });

  group('BrowserController : session', () {
    test('rouvre les onglets : seul l\'onglet affiché est rechargé', () async {
      final BrowserController browser = await _controller(
        session: const TabSession(
          tabs: [
            SavedTab(url: 'https://a.ml/', title: 'A'),
            SavedTab(url: 'https://b.ml/', title: 'B'),
            SavedTab(url: ''),
          ],
          currentIndex: 1,
        ),
      );
      expect(browser.tabs.length, 3);
      expect(browser.currentIndex, 1);
      expect(browser.current.isDiscarded, isFalse);
      expect(browser.current.pendingUrl, 'https://b.ml/');
      expect(browser.tabs[0].isDiscarded, isTrue);
      expect(browser.tabs[0].displayTitle, 'A');
      expect(browser.tabs[2].isStartPage, isTrue);
    });

    test('les onglets privés ne sont pas enregistrés', () async {
      final BrowserController browser = await _controller();
      browser.loadUrl('https://a.ml/');
      browser.newTab(url: 'https://secret.ml/', isPrivate: true);
      final TabSession session = browser.session;
      expect(session.tabs.map((SavedTab t) => t.url), ['https://a.ml/']);
      expect(session.currentIndex, 0); // onglet privé affiché : le dernier onglet normal
    });

    test('enregistrement puis relecture', () {
      const TabSession session = TabSession(
        tabs: [SavedTab(url: 'https://a.ml/', title: 'Été'), SavedTab(url: '')],
        currentIndex: 1,
      );
      final TabSession read = TabSession.decode(session.encode());
      expect(read.tabs, session.tabs);
      expect(read.currentIndex, 1);
    });

    test('relecture tolérante : contenu abîmé, adresses dangereuses, index hors limites', () {
      expect(TabSession.decode('pas du json').isEmpty, isTrue);
      expect(TabSession.decode('{"tabs": 3}').isEmpty, isTrue);
      final TabSession read = TabSession.decode(
        '{"index": 9, "tabs": [{"url": "javascript:alert(1)"}, {"url": "https://a.ml/"}, {"title": "x"}]}',
      );
      expect(read.tabs.map((SavedTab t) => t.url), ['https://a.ml/']);
      expect(read.currentIndex, 0);
    });
  });

  group('BrowserController.openIncoming', () {
    test('page d\'accueil affichée : le lien s\'ouvre dans cet onglet', () async {
      final BrowserController browser = await _controller();
      browser.openIncoming('https://maliweb.net/article');
      expect(browser.tabs.length, 1);
      expect(browser.current.pendingUrl, 'https://maliweb.net/article');
    });

    test('page ouverte : le lien s\'ouvre dans un nouvel onglet', () async {
      final BrowserController browser = await _controller();
      browser.loadUrl('https://a.ml/');
      browser.openIncoming('Regarde ça : https://site.ml/video?id=3 !');
      expect(browser.tabs.length, 2);
      expect(browser.current.url, 'https://site.ml/video?id=3');
    });

    test('texte partagé sans lien : recherche', () async {
      final BrowserController browser = await _controller();
      browser.openIncoming('prix du riz Bamako');
      expect(browser.current.pendingUrl, startsWith(SearchEngine.google.queryUrl));
    });

    test('onglet privé affiché : le lien n\'y est pas ouvert', () async {
      final BrowserController browser = await _controller();
      browser.newTab(isPrivate: true);
      browser.openIncoming('https://a.ml/');
      expect(browser.current.isPrivate, isFalse);
      expect(browser.current.url, 'https://a.ml/');
    });
  });

  group('AppLifecycleHandler', () {
    testWidgets('lien reçu en arrière-plan : ouvert au retour au premier plan', (WidgetTester tester) async {
      final BrowserController browser = await _controller();
      final AppLifecycleHandler handler = AppLifecycleHandler(browser)..attach();
      addTearDown(handler.detach);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      handler.openLink('https://a.ml/');
      expect(browser.current.isStartPage, isTrue); // pas de page créée en arrière-plan

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(browser.current.pendingUrl, 'https://a.ml/');
    });

    testWidgets('lien reçu app ouverte : ouvert tout de suite', (WidgetTester tester) async {
      final BrowserController browser = await _controller();
      final AppLifecycleHandler handler = AppLifecycleHandler(browser)..attach();
      addTearDown(handler.detach);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      handler.openLink('https://b.ml/');
      expect(browser.current.pendingUrl, 'https://b.ml/');
    });

    testWidgets('manque de mémoire : onglets en arrière-plan déchargés', (WidgetTester tester) async {
      final BrowserController browser = await _controller();
      final AppLifecycleHandler handler = AppLifecycleHandler(browser)..attach();
      addTearDown(handler.detach);
      browser.loadUrl('https://a.ml/');
      browser.newTab(url: 'https://b.ml/');
      tester.binding.handleMemoryPressure();
      expect(browser.tabs.first.isDiscarded, isTrue);
      expect(browser.current.isDiscarded, isFalse);
    });
  });

  group('UrlUtils.extractSharedUrl', () {
    test('premier lien du texte, sans la ponctuation finale', () {
      expect(UrlUtils.extractSharedUrl('Lis ça https://site.ml/a?b=1, vraiment.'), 'https://site.ml/a?b=1');
      expect(UrlUtils.extractSharedUrl('(voir http://x.ml/page)'), 'http://x.ml/page');
      expect(UrlUtils.extractSharedUrl('«https://x.ml/»'), 'https://x.ml/');
    });

    test('pas de lien', () {
      expect(UrlUtils.extractSharedUrl('bonjour'), isNull);
      expect(UrlUtils.extractSharedUrl('https://'), isNull);
    });
  });

  group('IntentUri', () {
    const String whatsapp = 'intent://send?text=salut#Intent;scheme=whatsapp;package=com.whatsapp;'
        'S.browser_fallback_url=https%3A%2F%2Fweb.whatsapp.com%2F;end';

    test('page de secours et app visée', () {
      expect(IntentUri.fallbackUrl(whatsapp), 'https://web.whatsapp.com/');
      expect(IntentUri.packageName(whatsapp), 'com.whatsapp');
    });

    test('page de secours refusée si elle n\'est pas http(s)', () {
      expect(IntentUri.fallbackUrl('intent://x#Intent;S.browser_fallback_url=javascript%3Aalert(1);end'), isNull);
      expect(IntentUri.fallbackUrl('intent://x#Intent;S.browser_fallback_url=%E0%A4%A;end'), isNull);
      expect(IntentUri.fallbackUrl('intent://x#Intent;scheme=a;end'), isNull);
    });

    test('nom d\'app invalide ignoré', () {
      expect(IntentUri.packageName('intent://x#Intent;package=../../etc;end'), isNull);
      expect(IntentUri.storeWebUrl('com.whatsapp'), 'https://play.google.com/store/apps/details?id=com.whatsapp');
    });
  });

  group('DetectedMedia.suggestedFileName', () {
    DetectedMedia media(String url, {MediaKind kind = MediaKind.video, String? title = 'HTML Video'}) =>
        DetectedMedia(url: url, kind: kind, source: MediaSource.page, pageUrl: 'https://site.ml/', pageTitle: title);

    test('nom réel du fichier quand il est parlant', () {
      expect(media('https://site.ml/media/mov_bbb.mp4').suggestedFileName, 'mov_bbb.mp4');
      expect(media('https://site.ml/Concert%20Bamako.webm').suggestedFileName, 'Concert Bamako.webm');
    });

    test('titre de la page pour les noms génériques, les identifiants et les flux', () {
      expect(media('https://cdn.ml/v/index.mp4').suggestedFileName, 'HTML Video.mp4');
      expect(media('https://cdn.ml/v/8f3a9c0e1b2d4f5a6b7c.mp4').suggestedFileName, 'HTML Video.mp4');
      expect(media('https://cdn.ml/v/1734907.mp4').suggestedFileName, 'HTML Video.mp4');
      expect(media('https://cdn.ml/hls/clip.m3u8', kind: MediaKind.stream).suggestedFileName, 'HTML Video.mp4');
      expect(media('https://cdn.ml/watch.php?id=4').suggestedFileName, 'HTML Video.mp4');
    });

    test('ni nom parlant ni titre : nom tiré de l\'adresse', () {
      expect(media('https://cdn.ml/v/index.mp4', title: '').suggestedFileName, 'index.mp4');
    });
  });
}
