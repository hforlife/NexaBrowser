import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/url_utils.dart';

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
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: letter.isEmpty
          ? Icon(Icons.public, size: size * 0.45, color: scheme.onSurfaceVariant)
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
