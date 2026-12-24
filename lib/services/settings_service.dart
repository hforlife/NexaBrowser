import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants.dart';
import 'adblock/filter_lists.dart';

/// Réglages de l'utilisateur, persistés et observables.
class SettingsService extends ChangeNotifier {
  static const String _kSearchEngine = 'search_engine';
  static const String _kAdblock = 'adblock_enabled';
  static const String _kBlocklistAutoUpdate = 'blocklist_auto_update';
  static const String _kDataSaver = 'data_saver';
  static const String _kDesktopMode = 'desktop_mode';
  static const String _kMediaDetection = 'media_detection';
  static const String _kAutoplayVideos = 'autoplay_videos';
  static const String _kDownloadPermissionsAsked = 'download_permissions_asked';
  static const String _kShowRecentSites = 'show_recent_sites';
  static const String _kFilterLists = 'adblock_filter_lists';
  static const String _kCosmeticFiltering = 'adblock_cosmetic';
  static const String _kFilterListsUpdated = 'adblock_lists_updated';
  static const String _kInactiveTabDays = 'inactive_tab_days';

  /// Délais proposés avant qu'un onglet non consulté passe dans « Onglets inactifs » (0 = jamais).
  static const List<int> inactiveTabDayChoices = [7, 14, 21, 0];

  late final SharedPreferences _prefs;

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
  }

  SearchEngine get searchEngine => SearchEngine.fromName(_prefs.getString(_kSearchEngine));
  set searchEngine(SearchEngine value) => _set(() => _prefs.setString(_kSearchEngine, value.name));

  /// Bloqueur de publicités et de traqueurs.
  bool get adblockEnabled => _prefs.getBool(_kAdblock) ?? true;
  set adblockEnabled(bool value) => _set(() => _prefs.setBool(_kAdblock, value));

  /// Mise à jour hebdomadaire de la liste de blocage, en Wi-Fi uniquement.
  bool get blocklistAutoUpdate => _prefs.getBool(_kBlocklistAutoUpdate) ?? true;
  set blocklistAutoUpdate(bool value) => _set(() => _prefs.setBool(_kBlocklistAutoUpdate, value));

  /// Économie de données : les images ne sont pas chargées, pas de lecture automatique.
  bool get dataSaver => _prefs.getBool(_kDataSaver) ?? false;
  set dataSaver(bool value) => _set(() => _prefs.setBool(_kDataSaver, value));

  /// Afficher la version ordinateur des sites.
  bool get desktopMode => _prefs.getBool(_kDesktopMode) ?? false;
  set desktopMode(bool value) => _set(() => _prefs.setBool(_kDesktopMode, value));

  /// Détecter les vidéos présentes dans les pages.
  bool get mediaDetection => _prefs.getBool(_kMediaDetection) ?? true;
  set mediaDetection(bool value) => _set(() => _prefs.setBool(_kMediaDetection, value));

  /// Lecture automatique des vidéos. Désactivée par défaut : les données
  /// mobiles sont chères, la vidéo ne démarre qu'au toucher.
  bool get autoplayVideos => _prefs.getBool(_kAutoplayVideos) ?? false;
  set autoplayVideos(bool value) => _set(() => _prefs.setBool(_kAutoplayVideos, value));

  /// Les permissions des téléchargements (notifications, stockage) ont déjà été
  /// demandées : on ne les redemande pas à chaque fichier.
  bool get downloadPermissionsAsked => _prefs.getBool(_kDownloadPermissionsAsked) ?? false;
  set downloadPermissionsAsked(bool value) =>
      _set(() => _prefs.setBool(_kDownloadPermissionsAsked, value));

  /// Listes de filtres actives (Extensions › Bloqueur de publicités).
  Set<String> get enabledFilterLists {
    final List<String>? saved = _prefs.getStringList(_kFilterLists);
    if (saved == null) return defaultFilterListIds;
    // Listes retirées du catalogue depuis : ignorées
    return {for (final String id in saved) if (filterListById(id) != null) id};
  }

  set enabledFilterLists(Set<String> value) =>
      _set(() => _prefs.setStringList(_kFilterLists, (value.toList()..sort())));

  /// Cacher les emplacements de publicités restés vides et les éléments
  /// visés par les règles « ## » des listes.
  bool get cosmeticFiltering => _prefs.getBool(_kCosmeticFiltering) ?? true;
  set cosmeticFiltering(bool value) => _set(() => _prefs.setBool(_kCosmeticFiltering, value));

  /// Dernière mise à jour réussie des listes de filtres (null : jamais).
  DateTime? get filterListsUpdatedAt {
    final int? ms = _prefs.getInt(_kFilterListsUpdated);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  set filterListsUpdatedAt(DateTime? value) => _set(() => value == null
      ? _prefs.remove(_kFilterListsUpdated)
      : _prefs.setInt(_kFilterListsUpdated, value.millisecondsSinceEpoch));

  /// Afficher les derniers sites visités sur la page d'accueil.
  bool get showRecentSites => _prefs.getBool(_kShowRecentSites) ?? true;
  set showRecentSites(bool value) => _set(() => _prefs.setBool(_kShowRecentSites, value));

  /// Nombre de jours sans consultation avant qu'un onglet soit rangé dans
  /// « Onglets inactifs » ; 0 = jamais.
  int get inactiveTabDays => _prefs.getInt(_kInactiveTabDays) ?? 21;
  set inactiveTabDays(int value) => _set(() => _prefs.setInt(_kInactiveTabDays, value));

  /// Vrai si les vidéos peuvent démarrer seules (jamais en économie de données).
  bool get allowsAutoplay => autoplayVideos && !dataSaver;

  void _set(Future<bool> Function() write) {
    write();
    notifyListeners();
  }
}
