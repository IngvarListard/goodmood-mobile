const summaryScaleId = 'overall';

/// Statistics visibility only; never a diary scale or rating ID.
const sleepSeriesId = 'sleep';

const builtinDiaryScaleIds = [
  'mood',
  'energy',
  'anxiety',
  'focus',
  'aggression',
];

enum ScaleMarker { circle, triangle, square, diamond }

enum ScaleContribution { direct, reverse, none }

class DiaryScale {
  const DiaryScale({
    required this.id,
    required this.name,
    required this.isRequired,
    required this.color,
    required this.marker,
    required this.contribution,
    required this.isEnabled,
    required this.position,
  });

  final String id;

  /// Null means use the localized name for the built-in ID.
  final String? name;
  final bool isRequired;
  final int color;
  final ScaleMarker marker;
  final ScaleContribution contribution;
  final bool isEnabled;
  final int position;
}

class DiaryScaleDraft {
  const DiaryScaleDraft({
    required this.name,
    required this.isRequired,
    required this.color,
    required this.marker,
    required this.contribution,
  });

  final String? name;
  final bool isRequired;
  final int color;
  final ScaleMarker marker;
  final ScaleContribution contribution;
}
