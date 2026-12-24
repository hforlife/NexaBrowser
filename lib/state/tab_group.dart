import 'package:flutter/foundation.dart';

/// Groupe d'onglets nommé (« Travail », « Recettes »…), avec une couleur.
/// Modifié uniquement par le [BrowserController], qui prévient l'interface.
class TabGroup {
  TabGroup({required this.id, required this.name, this.colorIndex = 0});

  /// Nombre de couleurs proposées (voir AppTheme.groupColor).
  static const int colorCount = 6;

  final String id;
  String name;
  int colorIndex;

  @override
  String toString() => 'TabGroup($id, $name)';
}

/// Groupe enregistré dans la session.
@immutable
class SavedGroup {
  const SavedGroup({required this.id, required this.name, this.colorIndex = 0});

  final String id;
  final String name;
  final int colorIndex;

  Map<String, Object> toJson() => {'id': id, 'name': name, 'color': colorIndex};

  static SavedGroup? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? id = json['id'];
    final Object? name = json['name'];
    final Object? color = json['color'];
    if (id is! String || id.isEmpty || name is! String) return null;
    return SavedGroup(
      id: id,
      name: name,
      colorIndex: color is int ? color.clamp(0, TabGroup.colorCount - 1) : 0,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SavedGroup && other.id == id && other.name == name && other.colorIndex == colorIndex;

  @override
  int get hashCode => Object.hash(id, name, colorIndex);
}
