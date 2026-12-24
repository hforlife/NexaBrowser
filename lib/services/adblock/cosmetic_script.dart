/// Scripts de masquage cosmétique injectés dans les pages.
library;

import 'dart:convert';

/// Nom du gestionnaire JS appelé par [genericCosmeticScript].
const String cosmeticJsHandler = 'nexaCosmetic';

/// Ajoute (ou remplace) la feuille de style des règles propres à la page.
/// Sans effet si la page ne contient pas encore d'élément racine.
String pageCosmeticScript(String css) => '''
(function (css) {
  var root = document.head || document.documentElement;
  if (!root) return;
  var style = document.getElementById('nexa-cosmetic');
  if (!style) {
    style = document.createElement('style');
    style.id = 'nexa-cosmetic';
    root.appendChild(style);
  }
  style.textContent = css;
})(${jsonEncode(css)});
''';

/// Relève les classes et identifiants de la page, les envoie à l'app qui
/// répond par les règles génériques correspondantes (« ##.pub »), puis
/// recommence quand la page ajoute des éléments (au plus toutes les
/// secondes, 30 fois). Pensé pour les téléphones modestes : chaque classe ou
/// identifiant n'est envoyé qu'une fois, au plus 4000 éléments lus par passage.
const String genericCosmeticScript = '''
(function () {
  if (window.__nexaCosmetic) return;
  window.__nexaCosmetic = true;
  var seenClasses = new Set(), seenIds = new Set(), passes = 0, timer = null;

  function collect() {
    // Le pont vers l'app peut arriver après ce script : on attend qu'il soit
    // prêt avant de relever quoi que ce soit (sinon ces classes seraient perdues)
    if (!window.flutter_inappwebview || !window.flutter_inappwebview.callHandler) {
      window.addEventListener('flutterInAppWebViewPlatformReady', collect, { once: true });
      return;
    }
    var classes = [], ids = [];
    var elements = document.querySelectorAll('[class],[id]');
    var max = Math.min(elements.length, 4000);
    for (var i = 0; i < max; i++) {
      var el = elements[i];
      if (el.id && !seenIds.has(el.id)) { seenIds.add(el.id); ids.push(el.id); }
      var list = el.classList;
      if (!list) continue;
      for (var j = 0; j < list.length; j++) {
        var c = list[j];
        if (!seenClasses.has(c)) { seenClasses.add(c); classes.push(c); }
      }
    }
    if (!classes.length && !ids.length) return;
    window.flutter_inappwebview.callHandler('$cosmeticJsHandler', { classes: classes, ids: ids })
      .then(function (css) {
        if (!css) return;
        var style = document.createElement('style');
        style.className = 'nexa-generic';
        style.textContent = css;
        (document.head || document.documentElement).appendChild(style);
      });
  }

  collect();
  new MutationObserver(function () {
    if (timer || passes >= 30) return;
    timer = setTimeout(function () { timer = null; passes++; collect(); }, 1000);
  }).observe(document.documentElement, { childList: true, subtree: true });
})();
''';
