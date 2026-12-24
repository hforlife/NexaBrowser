import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants.dart';
import 'tab_group.dart';

/// Onglet enregistré pour être rouvert au prochain démarrage.
@immutable
class SavedTab {
  const SavedTab({required this.url, this.title = '', this.lastActive, this.groupId});

  /// Adresse de la page (vide : page d'accueil).
  final String url;
  final String title;

  /// Dernière fois que l'onglet a été affiché (null : inconnu, fichier ancien).
  final DateTime? lastActive;

  /// Groupe de l'onglet, s'il en a un.
  final String? groupId;

  Map<String, Object> toJson() => {
        'url': url,
        'title': title,
        if (lastActive != null) 'active': lastActive!.millisecondsSinceEpoch,
        if (groupId != null) 'group': groupId!,
      };

  /// Null si l'entrée est illisible (fichier ancien ou abîmé).
  static SavedTab? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? url = json['url'];
    final Object? title = json['title'];
    final Object? active = json['active'];
    final Object? group = json['group'];
    if (url is! String) return null;
    return SavedTab(
      url: url,
      title: title is String ? title : '',
      lastActive: active is int ? DateTime.fromMillisecondsSinceEpoch(active) : null,
      groupId: group is String && group.isNotEmpty ? group : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SavedTab &&
      other.url == url &&
      other.title == title &&
      other.lastActive == lastActive &&
      other.groupId == groupId;

  @override
  int get hashCode => Object.hash(url, title, lastActive, groupId);
}

/// Onglets ouverts et onglet affiché, tels qu'ils étaient à la fermeture.
@immutable
class TabSession {
  const TabSession({required this.tabs, required this.currentIndex, this.groups = const <SavedGroup>[]});

  static const TabSession empty = TabSession(tabs: <SavedTab>[], currentIndex: 0);

  final List<SavedTab> tabs;
  final int currentIndex;

  /// Groupes d'onglets ; un onglet dont le groupe est absent n'a pas de groupe.
  final List<SavedGroup> groups;

  bool get isEmpty => tabs.isEmpty;

  String encode() => jsonEncode({
        'index': currentIndex,
        'tabs': [for (final SavedTab tab in tabs) tab.toJson()],
        if (groups.isNotEmpty) 'groups': [for (final SavedGroup g in groups) g.toJson()],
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
      final Object? rawGroups = json['groups'];
      final List<SavedGroup> groups = rawGroups is List
          ? rawGroups.map(SavedGroup.fromJson).whereType<SavedGroup>().toList()
          : const <SavedGroup>[];
      final Set<String> groupIds = {for (final SavedGroup g in groups) g.id};
      final Object? index = json['index'];
      final int current = index is int ? index : 0;
      return TabSession(
        // Un onglet qui cite un groupe inconnu n'a pas de groupe
        tabs: [
          for (final SavedTab t in tabs)
            groupIds.contains(t.groupId) || t.groupId == null
                ? t
                : SavedTab(url: t.url, title: t.title, lastActive: t.lastActive),
        ],
        currentIndex: tabs.isEmpty ? 0 : current.clamp(0, tabs.length - 1),
        // Les groupes sans aucun onglet ne sont pas gardés
        groups: [
          for (final SavedGroup g in groups)
            if (tabs.any((SavedTab t) => t.groupId == g.id)) g,
        ],
      );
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
