// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'diary_scale.dart';

String diaryScaleName(AppLocalizations l, DiaryScale scale) =>
    scale.name ??
    switch (scale.id) {
      'mood' => l.mood,
      'energy' => l.energy,
      'anxiety' => l.anxiety,
      'focus' => l.focus,
      'aggression' => l.aggression,
      'overall' => l.summaryOverall,
      _ => throw StateError('A custom scale must have a name'),
    };

/// The same silhouette identifies a rating in the editor, diary and charts.
class DiaryScaleMarker extends StatelessWidget {
  const DiaryScaleMarker({
    required this.marker,
    required this.color,
    this.size = 20,
    super.key,
  });

  final ScaleMarker marker;
  final int color;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _MarkerPainter(marker, Color(color)),
  );
}

class _MarkerPainter extends CustomPainter {
  const _MarkerPainter(this.marker, this.color);

  final ScaleMarker marker;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    canvas.save();
    canvas.scale(size.width / 20, size.height / 20);
    switch (marker) {
      case ScaleMarker.circle:
        canvas.drawCircle(const Offset(10, 10), 7, paint);
      case ScaleMarker.triangle:
        canvas.drawPath(
          Path()
            ..moveTo(10, 2)
            ..lineTo(18, 17)
            ..lineTo(2, 17)
            ..close(),
          paint,
        );
      case ScaleMarker.square:
        canvas.drawRRect(
          RRect.fromLTRBR(3, 3, 17, 17, const Radius.circular(1)),
          paint,
        );
      case ScaleMarker.diamond:
        canvas.drawPath(
          Path()
            ..moveTo(10, 1.5)
            ..lineTo(18.5, 10)
            ..lineTo(10, 18.5)
            ..lineTo(1.5, 10)
            ..close(),
          paint,
        );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MarkerPainter oldDelegate) =>
      marker != oldDelegate.marker || color != oldDelegate.color;
}
