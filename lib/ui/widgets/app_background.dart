import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// Fond en dégradé radial violet de l'accueil et de l'écran des onglets.
class AppBackground extends StatelessWidget {
  const AppBackground({super.key, required this.child, this.enabled = true});

  final Widget child;

  /// Faux : fond uni (une page web est affichée par-dessus de toute façon).
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return DecoratedBox(
      decoration: enabled
          ? BoxDecoration(gradient: AppTheme.backgroundGradient(theme.brightness))
          : BoxDecoration(color: theme.colorScheme.surface),
      child: child,
    );
  }
}
