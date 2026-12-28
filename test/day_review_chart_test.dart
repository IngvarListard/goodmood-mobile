// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/day_review_chart.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/scales/diary_scale.dart';

const _moodColor = 0xff3a7045;
const _energyColor = 0xffa35d02;
const _focusColor = 0xff89529b;

const _mood = DiaryScale(
  id: 'mood',
  name: null,
  isRequired: true,
  color: _moodColor,
  marker: ScaleMarker.circle,
  contribution: ScaleContribution.direct,
  isEnabled: true,
  position: 0,
);
const _energy = DiaryScale(
  id: 'energy',
  name: null,
  isRequired: true,
  color: _energyColor,
  marker: ScaleMarker.square,
  contribution: ScaleContribution.direct,
  isEnabled: true,
  position: 1,
);
const _focus = DiaryScale(
  id: 'focus',
  name: null,
  isRequired: false,
  color: _focusColor,
  marker: ScaleMarker.triangle,
  contribution: ScaleContribution.direct,
  isEnabled: true,
  position: 2,
);

SavedEntry _saved(int id, int minute, Map<String, int> ratings) => SavedEntry(
  id: id,
  createdAt: DateTime.utc(2026, 12, 15, 12),
  entry: Entry(
    date: DateTime(2026, 12, 15),
    eventMinuteOfDay: minute,
    ratings: ratings,
  ),
);

double? _valueFor(SavedEntry entry, String scaleId) =>
    entry.entry.ratings[scaleId]?.toDouble();

Widget _chart({
  required List<SavedEntry> entries,
  required List<DiaryScale> scales,
  required int? selectedMinute,
  required ValueChanged<int> onSelectMinute,
  String semanticLabel = 'Ratings during the day',
}) => DayReviewChart(
  timedEntries: entries,
  scales: scales,
  valueFor: _valueFor,
  selectedMinute: selectedMinute,
  onSelectMinute: onSelectMinute,
  semanticLabel: semanticLabel,
);

Widget _app(
  Widget child, {
  Locale locale = const Locale('en'),
  ThemeData? theme,
  TextScaler? scaler,
  double width = 420,
}) => MaterialApp(
  locale: locale,
  theme: theme,
  builder: scaler == null
      ? null
      : (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: scaler),
          child: child!,
        ),
  home: Scaffold(
    body: Center(
      child: SizedBox(width: width, child: child),
    ),
  ),
);

class _DrawCall {
  _DrawCall(this.method, this.args, this.paint);

  final String method;
  final List<Object?> args;
  final Map<String, Object?> paint;

  Color get color => paint['color']! as Color;
  PaintingStyle get style => paint['style']! as PaintingStyle;
  double get strokeWidth => paint['strokeWidth']! as double;
}

class _RecordingCanvas implements Canvas {
  final calls = <_DrawCall>[];

  Map<String, Object?> _snapshot(Paint paint) => {
    'color': paint.color,
    'style': paint.style,
    'strokeWidth': paint.strokeWidth,
  };

  @override
  void drawLine(Offset p1, Offset p2, Paint paint) {
    calls.add(_DrawCall('line', [p1, p2], _snapshot(paint)));
  }

  @override
  void drawCircle(Offset c, double radius, Paint paint) {
    calls.add(_DrawCall('circle', [c, radius], _snapshot(paint)));
  }

  @override
  void drawRRect(RRect rrect, Paint paint) {
    calls.add(_DrawCall('rrect', [rrect], _snapshot(paint)));
  }

  @override
  void drawPath(Path path, Paint paint) {
    calls.add(_DrawCall('path', [path], _snapshot(paint)));
  }

  @override
  void drawRect(Rect rect, Paint paint) {
    calls.add(_DrawCall('rect', [rect], _snapshot(paint)));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

({_RecordingCanvas canvas, Size size}) _recordChart(WidgetTester tester) {
  final plot = find.byKey(const ValueKey('day-review-chart-plot'));
  final customPaint = tester.widget<CustomPaint>(plot);
  final canvas = _RecordingCanvas();
  final size = tester.getSize(plot);
  customPaint.painter!.paint(canvas, size);
  return (canvas: canvas, size: size);
}

({double left, double right, double top, double bottom}) _plotBounds(
  _RecordingCanvas canvas,
) {
  final horizontal = canvas.calls.where((call) {
    if (call.method != 'line') return false;
    final a = call.args[0] as Offset;
    final b = call.args[1] as Offset;
    return a.dy == b.dy && (b.dx - a.dx).abs() > 1;
  }).toList();
  expect(horizontal, hasLength(6));
  var left = double.infinity;
  var right = double.negativeInfinity;
  var top = double.infinity;
  var bottom = double.negativeInfinity;
  for (final call in horizontal) {
    final a = call.args[0] as Offset;
    final b = call.args[1] as Offset;
    left = a.dx < left ? a.dx : left;
    right = b.dx > right ? b.dx : right;
    top = a.dy < top ? a.dy : top;
    bottom = a.dy > bottom ? a.dy : bottom;
  }
  return (left: left, right: right, top: top, bottom: bottom);
}

double _xAt(double plotLeft, double plotRight, int minute) =>
    plotLeft + (plotRight - plotLeft) * minute / 1440;

Iterable<_DrawCall> _fillCircles(_RecordingCanvas canvas, int color) =>
    canvas.calls.where(
      (call) =>
          call.method == 'circle' &&
          call.style == PaintingStyle.fill &&
          call.color.toARGB32() == Color(color).toARGB32(),
    );

Iterable<_DrawCall> _fillRRects(_RecordingCanvas canvas, int color) =>
    canvas.calls.where(
      (call) =>
          call.method == 'rrect' &&
          call.style == PaintingStyle.fill &&
          call.color.toARGB32() == Color(color).toARGB32(),
    );

void main() {
  testWidgets(
    'plots factual minutes on 00:00-24:00 and 0-10 axes without extending 23:59 to 24:00',
    (tester) async {
      await tester.pumpWidget(
        _app(
          _chart(
            entries: [
              _saved(1, 0, const {'mood': 0}),
              _saved(2, 1439, const {'mood': 10}),
            ],
            scales: const [_mood],
            selectedMinute: null,
            onSelectMinute: (_) {},
          ),
        ),
      );

      for (final label in [
        '0',
        '2',
        '4',
        '6',
        '8',
        '10',
        '00:00',
        '06:00',
        '12:00',
        '18:00',
        '24:00',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      final theme = Theme.of(tester.element(find.byType(DayReviewChart)));
      final axisText = tester.widget<Text>(find.text('00:00'));
      expect(axisText.style?.color, theme.colorScheme.onSurfaceVariant);

      final recorded = _recordChart(tester);
      final plot = _plotBounds(recorded.canvas);
      final markers = _fillCircles(recorded.canvas, _moodColor).toList();
      expect(markers, hasLength(2));

      final zero = markers.first.args[0] as Offset;
      final lastMinute = markers.last.args[0] as Offset;
      expect(zero.dx, closeTo(plot.left, .01));
      expect(zero.dy, closeTo(plot.bottom, .01));
      expect(markers.first.args[1], closeTo(3.5, .01));

      final expectedLast = _xAt(plot.left, plot.right, 1439);
      expect(lastMinute.dx, closeTo(expectedLast, .01));
      expect(lastMinute.dx, lessThan(plot.right));
      expect(lastMinute.dy, closeTo(plot.top, .01));
    },
  );

  testWidgets(
    'breaks each scale line at missing values, keeps a single dot, and plots duplicate times',
    (tester) async {
      await tester.pumpWidget(
        _app(
          _chart(
            entries: [
              _saved(1, 60, const {'mood': 3, 'energy': 4, 'focus': 0}),
              _saved(2, 120, const {'mood': 5}),
              _saved(3, 180, const {'energy': 6}),
              _saved(4, 240, const {'mood': 7, 'energy': 6}),
              _saved(5, 240, const {'mood': 8}),
            ],
            scales: const [_mood, _energy, _focus],
            selectedMinute: null,
            onSelectMinute: (_) {},
          ),
        ),
      );

      final recorded = _recordChart(tester);
      final plot = _plotBounds(recorded.canvas);
      final linePaths = recorded.canvas.calls
          .where(
            (call) =>
                call.method == 'path' &&
                call.style == PaintingStyle.stroke &&
                (call.strokeWidth - 1.8).abs() < .01,
          )
          .toList();
      expect(linePaths, hasLength(2));

      final moodLine = linePaths.firstWhere(
        (call) =>
            call.color.toARGB32() & 0xffffff ==
            Color(_moodColor).toARGB32() & 0xffffff,
      );
      final energyLine = linePaths.firstWhere(
        (call) =>
            call.color.toARGB32() & 0xffffff ==
            Color(_energyColor).toARGB32() & 0xffffff,
      );
      expect(
        (moodLine.args[0]! as Path).computeMetrics().length,
        2,
        reason: 'missing mood at 180 breaks the line into two runs',
      );
      expect(
        (energyLine.args[0]! as Path).computeMetrics().length,
        1,
        reason: 'missing energy at 120 breaks the line before 180',
      );
      expect(
        (energyLine.args[0]! as Path).getBounds().left,
        closeTo(_xAt(plot.left, plot.right, 180), .01),
      );
      expect(
        linePaths.any(
          (call) =>
              call.color.toARGB32() & 0xffffff ==
              Color(_focusColor).toARGB32() & 0xffffff,
        ),
        isFalse,
        reason: 'a single point has a dot but no line',
      );

      final moodMarkers = _fillCircles(recorded.canvas, _moodColor).toList();
      expect(moodMarkers, hasLength(4));
      final duplicateX = _xAt(plot.left, plot.right, 240);
      final duplicateMarkers = moodMarkers.where((call) {
        final center = call.args[0]! as Offset;
        return (center.dx - duplicateX).abs() < .01;
      }).toList();
      expect(duplicateMarkers, hasLength(2));
      expect(
        (duplicateMarkers[0].args[0]! as Offset).dy,
        isNot(closeTo((duplicateMarkers[1].args[0]! as Offset).dy, .01)),
      );

      final energyMarkers = _fillRRects(recorded.canvas, _energyColor).toList();
      expect(energyMarkers, hasLength(3));

      final focusMarkers = recorded.canvas.calls
          .where(
            (call) =>
                call.method == 'path' &&
                call.style == PaintingStyle.fill &&
                call.color.toARGB32() == Color(_focusColor).toARGB32(),
          )
          .toList();
      expect(focusMarkers, hasLength(1));
      expect(
        (focusMarkers.single.args[0]! as Path).getBounds().center.dy,
        closeTo(plot.bottom, .5),
        reason: 'zero is a real value at the baseline',
      );
    },
  );

  testWidgets(
    'taps select the nearest rated moment using the full plot height',
    (tester) async {
      final selected = <int>[];
      await tester.pumpWidget(
        _app(
          _chart(
            entries: [
              _saved(1, 60, const {'mood': 2}),
              _saved(2, 600, const {'energy': 5}),
              _saved(3, 1200, const {'mood': 8}),
            ],
            scales: const [_mood],
            selectedMinute: null,
            onSelectMinute: selected.add,
          ),
        ),
      );

      final recorded = _recordChart(tester);
      final plot = _plotBounds(recorded.canvas);
      final origin = tester.getTopLeft(
        find.byKey(const ValueKey('day-review-chart-plot')),
      );

      await tester.tapAt(
        origin + Offset(_xAt(plot.left, plot.right, 600), plot.top + 2),
      );
      await tester.pump();
      expect(selected, [
        60,
      ], reason: 'minute 600 only has an unselected rating');

      await tester.tapAt(
        origin + Offset(_xAt(plot.left, plot.right, 1200), plot.bottom - 2),
      );
      await tester.pump();
      expect(selected, [60, 1200]);
    },
  );

  testWidgets(
    'semantic adjust actions and arrow keys move selection and paint the selected highlight',
    (tester) async {
      const label = 'Оценки в течение дня';
      final history = <int>[];
      int? selected;
      late StateSetter rebuild;
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(
          StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return _chart(
                entries: [
                  _saved(1, 60, const {'mood': 2}),
                  _saved(2, 300, const {'mood': 0}),
                  _saved(3, 900, const {'mood': 9}),
                ],
                scales: const [_mood],
                selectedMinute: selected,
                onSelectMinute: (minute) {
                  history.add(minute);
                  rebuild(() => selected = minute);
                },
                semanticLabel: label,
              );
            },
          ),
        ),
      );
      await tester.pump();

      final nodeFinder = find.semantics.byLabel(label);
      expect(nodeFinder.evaluate(), hasLength(1));
      final initial = nodeFinder.evaluate().single.getSemanticsData();
      expect(initial.label, label);
      expect(initial.hasAction(SemanticsAction.increase), isTrue);
      expect(initial.hasAction(SemanticsAction.decrease), isTrue);

      tester.semantics.increase(nodeFinder);
      await tester.pump();
      expect(selected, 60);
      tester.semantics.increase(nodeFinder);
      await tester.pump();
      expect(selected, 300);
      tester.semantics.increase(nodeFinder);
      await tester.pump();
      expect(selected, 900);
      final last = nodeFinder.evaluate().single.getSemanticsData();
      expect(last.hasAction(SemanticsAction.increase), isFalse);
      expect(last.hasAction(SemanticsAction.decrease), isTrue);

      final focus = Focus.of(
        tester.element(find.byKey(const ValueKey('day-review-chart-plot'))),
      );
      focus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(selected, 300);
      expect(history, [60, 300, 900, 300]);

      final theme = Theme.of(tester.element(find.byType(DayReviewChart)));
      final recorded = _recordChart(tester);
      final plot = _plotBounds(recorded.canvas);
      final halo = recorded.canvas.calls.where(
        (call) =>
            call.method == 'circle' &&
            call.style == PaintingStyle.stroke &&
            (call.strokeWidth - 1.6).abs() < .01 &&
            call.color.toARGB32() ==
                Color(_moodColor).withValues(alpha: .6).toARGB32(),
      );
      expect(halo, hasLength(1));
      expect(
        (halo.single.args[0]! as Offset).dx,
        closeTo(_xAt(plot.left, plot.right, 300), .01),
      );
      final selectedStroke = recorded.canvas.calls.where(
        (call) =>
            call.method == 'circle' &&
            call.style == PaintingStyle.stroke &&
            (call.strokeWidth - 1.9).abs() < .01 &&
            call.color.toARGB32() == theme.colorScheme.onSurface.toARGB32(),
      );
      expect(selectedStroke, hasLength(1));
      final band = recorded.canvas.calls.where(
        (call) =>
            call.method == 'rrect' &&
            call.style == PaintingStyle.fill &&
            call.color.toARGB32() ==
                theme.colorScheme.primary.withValues(alpha: .07).toARGB32(),
      );
      expect(band, hasLength(1));
      semantics.dispose();
    },
  );

  testWidgets(
    'scales numeric axis labels for narrow dark Russian layout with large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const semanticLabel = 'Оценки в течение дня';
      await tester.pumpWidget(
        _app(
          _chart(
            entries: [
              _saved(1, 0, const {'mood': 0}),
              _saved(2, 720, const {'mood': 5}),
              _saved(3, 1439, const {'mood': 10}),
            ],
            scales: const [_mood],
            selectedMinute: null,
            onSelectMinute: (_) {},
            semanticLabel: semanticLabel,
          ),
          locale: const Locale('ru'),
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xff345836),
              brightness: Brightness.dark,
            ),
          ),
          scaler: const TextScaler.linear(2),
          width: 320,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(find.text('00:00'), findsOneWidget);
      expect(find.text('24:00'), findsOneWidget);
      expect(find.text('0'), findsOneWidget);
      expect(find.text('10'), findsOneWidget);
      expect(find.bySemanticsLabel(semanticLabel), findsOneWidget);

      final yRects = [
        for (final label in ['0', '2', '4', '6', '8', '10'])
          tester.getRect(find.text(label)),
      ];
      for (var i = 0; i < yRects.length - 1; i++) {
        expect(yRects[i].overlaps(yRects[i + 1]), isFalse);
      }
      final xRects = [
        for (final label in ['00:00', '06:00', '12:00', '18:00', '24:00'])
          if (find.text(label).evaluate().isNotEmpty)
            tester.getRect(find.text(label)),
      ];
      for (var i = 0; i < xRects.length; i++) {
        for (var j = i + 1; j < xRects.length; j++) {
          expect(xRects[i].overlaps(xRects[j]), isFalse);
        }
      }

      final recorded = _recordChart(tester);
      final plot = _plotBounds(recorded.canvas);
      for (final marker in _fillCircles(recorded.canvas, _moodColor)) {
        final center = marker.args[0]! as Offset;
        expect(center.dx, inInclusiveRange(0, recorded.size.width));
        expect(center.dy, inInclusiveRange(0, recorded.size.height));
      }
      expect(plot.left, greaterThan(0));
      expect(plot.right, lessThan(recorded.size.width));
      expect(tester.takeException(), isNull);
    },
  );
}
