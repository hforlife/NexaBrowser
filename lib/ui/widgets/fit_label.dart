import 'package:flutter/material.dart';

/// Libellé court (tuile, carte) qui ne coupe jamais un mot en deux.
///
/// Si le mot le plus long ne tient pas dans la largeur disponible (écran
/// étroit, grand texte système, police plus large du téléphone), la taille
/// du texte baisse juste ce qu'il faut, jusqu'à [minScale] de la taille
/// prévue. Au-delà, le texte est coupé proprement avec « … ».
class FitLabel extends StatelessWidget {
  const FitLabel(
    this.text, {
    super.key,
    this.style,
    this.maxLines = 2,
    this.textAlign = TextAlign.center,
    this.minScale = 0.75,
  });

  final String text;
  final TextStyle? style;
  final int maxLines;
  final TextAlign textAlign;
  final double minScale;

  @override
  Widget build(BuildContext context) {
    final TextStyle base = DefaultTextStyle.of(context).style.merge(style);
    final TextScaler scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        double factor = 1;
        if (constraints.hasBoundedWidth) {
          final double widest = _widestWord(base, scaler);
          if (widest > constraints.maxWidth) {
            factor = (constraints.maxWidth / widest).clamp(minScale, 1.0);
          }
        }
        final double fontSize = (base.fontSize ?? 14) * factor;
        return Text(
          text,
          maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
          textAlign: textAlign,
          style: base.copyWith(fontSize: fontSize),
        );
      },
    );
  }

  /// Largeur du mot le plus long, à la taille prévue.
  double _widestWord(TextStyle style, TextScaler scaler) {
    double widest = 0;
    for (final String word in text.split(RegExp(r'\s+'))) {
      if (word.isEmpty) continue;
      final TextPainter painter = TextPainter(
        text: TextSpan(text: word, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      if (painter.width > widest) widest = painter.width;
      painter.dispose();
    }
    return widest;
  }
}
