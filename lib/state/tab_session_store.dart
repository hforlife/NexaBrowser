import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants.dart';

/// Onglet enregistré pour être rouvert au prochain démarrage.
@immutable
class SavedTab {
  const SavedTab({required this.url, this.title = ''});

  /// Adresse de la page (vide : page d'accueil).
  final String url;
  final String title;

  Map<String, Object> toJson() => {'url': url, 'title': title};

  /// Null si l'entrée est illisible (fichier ancien ou abîmé).
  static SavedTab? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? url = json['url'];
    final Object? title = json['title'];
    if (url is! String) return null;
    return SavedTab(url: url, title: title is String ? title : '');
  }

  @override
  bool operator ==(Object other) => other is SavedTab && other.url == url && other.title == title;

  @override
  int get hashCode => Object.hash(url, title);
}

/// Onglets ouverts et onglet affiché, tels qu'ils étaient à la fermeture.
@immutable
class TabSession {
  const TabSession({required this.tabs, required this.currentIndex});

  static const TabSession empty = TabSession(tabs: <SavedTab>[], currentIndex: 0);

  final List<SavedTab> tabs;
  final int currentIndex;

  bool get isEmpty => tabs.isEmpty;

  String encode() => jsonEncode({
        'index': currentIndex,
        'tabs': [for (final SavedTab tab in tabs) tab.toJson()],
      });

  /// Lecture tolérante : un contenu illisible donne une session vide.
  static TabSession decode(String? raw) {
    if (raw == null || raw.isEmpty) return empty;
    try {
      final Object? json = jsonDecode(raw);
      if (json is! Map) return empty;
      final Object? rawTabs = json['tabs'];
      if (rawTabs is! List) return empty;
      final List<SavedTab> tabs = rawTabs
          .map(SavedTab.fromJson)
          .whereType<SavedTab>()
          .where((SavedTab t) => _isRestorable(t.url))
          .take(AppConstants.maxTabs)
          .toList();
      final Object? index = json['index'];
      final int current = index is int ? index : 0;
      return TabSession(tabs: tabs, currentIndex: tabs.isEmpty ? 0 : current.clamp(0, tabs.length - 1));
    } on FormatException {
      return empty;
    }
  }

  /// Seules les pages web (et la page d'accueil) sont rouvertes : pas de « data: »,
  /// « javascript: »… qu'une page aurait pu faire afficher.
  static bool _isRestorable(String url) {
    if (url.isEmpty) return true;
    final Uri? uri = Uri.tryParse(url);
    return uri != null && (uri.isScheme('http') || uri.isScheme('https')) && uri.host.isNotEmpty;
  }
}

/// Enregistre les onglets (hors navigation privée) dans les préférences.
class TabSessionStore {
  TabSessionStore(this._prefs);

  static const String _key = 'tab_session';

  final SharedPreferences _prefs;

  TabSession load() => TabSession.decode(_prefs.getString(_key));

  Future<void> save(TabSession session) => _prefs.setString(_key, session.encode());
}
