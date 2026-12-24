import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/url_utils.dart';
import '../../core/app_icons.dart';

/// Initiale d'un site dans un carré arrondi, toujours de la même couleur pour
/// un même site : on reconnaît ses sites sans télécharger leurs icônes
/// (ce qui coûterait des données).
class SiteMonogram extends StatelessWidget {
  const SiteMonogram({
    super.key,
    required this.title,
    required this.url,
    this.size = 56,
  });

  final String title;
  final String url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final String host = UrlUtils.hostOf(url);
    final String source = title.trim().isNotEmpty ? title.trim() : host;
    final String letter = source.isEmpty ? '' : source.characters.first.toUpperCase();
    final Color ink = AppTheme.monogramColor(host.isEmpty ? source : host, theme.brightness);

    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        // Translucide : le dégradé de l'accueil transparaît légèrement
        color: theme.brightness == Brightness.dark
            ? scheme.surfaceContainerHighest.withValues(alpha: 0.85)
            : Colors.white.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: letter.isEmpty
          ? Icon(AppIcons.site, size: size * 0.45, color: scheme.onSurfaceVariant)
          : Text(
              letter,
              textScaler: TextScaler.noScaling, // la taille suit celle du carré
              style: TextStyle(
                fontSize: size * 0.42,
                height: 1,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
    );
  }
}
