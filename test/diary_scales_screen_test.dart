// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/l10n/app_localizations.dart';
import 'package:goodmood_mobile/scales/diary_scale.dart';
import 'package:goodmood_mobile/scales/diary_scale_catalog.dart';
import 'package:goodmood_mobile/scales/diary_scales_screen.dart';

Finder _control(String key) => find.byKey(ValueKey(key));

Future<AppLocalizations> _open(
  WidgetTester tester,
  _Catalog catalog, {
  String language = 'en',
  Brightness brightness = Brightness.light,
}) async {
  await tester.binding.setSurfaceSize(const Size(360, 760));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      locale: Locale(language),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(brightness: brightness),
      home: DiaryScalesScreen(catalog: catalog),
    ),
  );
  await tester.pumpAndSettle();
  return AppLocalizations.of(tester.element(find.byType(DiaryScalesScreen)))!;
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _scrollTo(WidgetTester tester, Finder target, double delta) async {
  await tester.scrollUntilVisible(
    target,
    delta,
    scrollable: find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final language in ['en', 'ru']) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'empty tabs and editor labels in $language ${brightness.name}',
        (tester) async {
          final catalog = _Catalog([]);
          final l = await _open(
            tester,
            catalog,
            language: language,
            brightness: brightness,
          );
          expect(
            find.text(language == 'en' ? 'Diary scales' : 'Шкалы дневника'),
            findsOneWidget,
          );
          expect(find.text(l.scaleNoActive), findsOneWidget);
          expect(find.text(l.scaleNoActiveHint), findsOneWidget);
          final context = tester.element(find.byType(DiaryScalesScreen));
          expect(Theme.of(context).brightness, brightness);
          await _tap(tester, find.text(l.scaleDisabledTab));
          expect(find.text(l.scaleNoDisabled), findsOneWidget);
          await _tap(tester, find.text(l.scaleActiveTab));
          await _tap(tester, find.text(l.scaleAdd));
          expect(
            find.text(language == 'en' ? 'New scale' : 'Новая шкала'),
            findsOneWidget,
          );
          await _tap(tester, find.text(l.cancel));
          expect(catalog.scales, isEmpty);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'requires a name and explicit contribution; failed write keeps draft',
    (tester) async {
      final catalog = _Catalog([]);
      final l = await _open(tester, catalog);
      await _tap(tester, find.text(l.scaleAdd));
      await _tap(tester, _control('scale-save'));
      expect(find.text(l.scaleNameError), findsOneWidget);
      await tester.enterText(_control('scale-name'), '  Synthetic scale  ');
      await _tap(tester, find.byType(SwitchListTile));
      await _tap(tester, find.byTooltip(l.scaleBlue));
      await _tap(tester, find.byTooltip(l.scaleDiamond));
      await _tap(tester, _control('scale-save'));
      expect(catalog.writeAttempts, 0);
      expect(find.text(l.scaleContributionError).hitTestable(), findsOneWidget);
      await _tap(tester, _control('scale-contribution-none'));
      catalog.failWrite = true;
      await _tap(tester, _control('scale-save'));
      expect(find.text(l.scaleWriteError), findsOneWidget);
      expect(catalog.scales, isEmpty);
      await _scrollTo(tester, _control('scale-name'), -300);
      expect(
        tester.widget<TextField>(_control('scale-name')).controller!.text,
        '  Synthetic scale  ',
      );
      catalog.failWrite = false;
      await _tap(tester, _control('scale-save'));
      final saved = catalog.scales.single;
      expect(saved.name, 'Synthetic scale');
      expect(saved.isRequired, isTrue);
      expect(saved.color, 0xff42759f);
      expect(saved.marker, ScaleMarker.diamond);
      expect(saved.contribution, ScaleContribution.none);
    },
  );

  testWidgets(
    'formula confirmation, cancellation, disable and restore are distinct actions',
    (tester) async {
      final catalog = _Catalog([_scale('mood', 0)]);
      final l = await _open(tester, catalog);
      await _tap(tester, _control('scale-edit-mood'));
      final current = tester.widget<IconButton>(
        find.ancestor(
          of: find.byTooltip(l.scaleCurrentColor),
          matching: find.byType(IconButton),
        ),
      );
      expect(current.isSelected, isTrue);
      final reverse = _control('scale-contribution-reverse');
      await _scrollTo(tester, reverse, 280);
      await _tap(tester, reverse);
      await _tap(tester, _control('scale-save'));
      expect(find.text(l.scaleRecalculate), findsOneWidget);
      await _tap(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(l.cancel),
        ),
      );
      expect(catalog.writeAttempts, 0);
      expect(catalog.scales.single.contribution, ScaleContribution.direct);
      await _tap(tester, _control('scale-save'));
      await _tap(tester, find.text(l.scaleRecalculateAction));
      expect(catalog.scales.single.contribution, ScaleContribution.reverse);
      expect(catalog.scales.single.name, isNull);
      expect(catalog.scales.single.color, 0xff3a7045);

      await _tap(tester, _control('scale-edit-mood'));
      await tester.enterText(_control('scale-name'), 'Uncommitted edit');
      final disable = _control('scale-disable');
      await _scrollTo(tester, disable, 280);
      await _tap(tester, disable);
      expect(find.text(l.scaleDisableTitle), findsOneWidget);
      final dialog = find.byType(AlertDialog);
      await _tap(
        tester,
        find.descendant(of: dialog, matching: find.text(l.cancel)),
      );
      expect(catalog.scales.single.isEnabled, isTrue);
      await _tap(tester, disable);
      final confirm = find.descendant(
        of: dialog,
        matching: find.text(l.scaleDisable),
      );
      catalog.failWrite = true;
      await _tap(tester, confirm);
      expect(find.text(l.scaleWriteError), findsOneWidget);
      expect(catalog.scales.single.isEnabled, isTrue);
      await _scrollTo(tester, _control('scale-name'), -300);
      expect(
        tester.widget<TextField>(_control('scale-name')).controller!.text,
        'Uncommitted edit',
      );
      await _scrollTo(tester, disable, 280);
      catalog.failWrite = false;
      await _tap(tester, disable);
      await _tap(tester, confirm);
      expect(catalog.scales.single.isEnabled, isFalse);
      expect(catalog.scales.single.name, isNull);
      expect(catalog.scales.single.contribution, ScaleContribution.reverse);
      await _tap(tester, find.text(l.scaleActiveTab));
      expect(find.text(l.scaleNoActive), findsOneWidget);
      await _tap(tester, find.text(l.scaleDisabledTab));
      final restore = _control('scale-restore-mood');
      catalog.failWrite = true;
      await _tap(tester, restore);
      expect(find.text(l.scaleWriteError), findsOneWidget);
      expect(catalog.scales.single.isEnabled, isFalse);
      catalog.failWrite = false;
      await _tap(tester, restore);
      expect(find.text(l.scaleNoDisabled), findsOneWidget);
      expect(catalog.scales.single.id, 'mood');
      expect(catalog.scales.single.isEnabled, isTrue);
    },
  );

  testWidgets(
    'drag and accessible buttons persist order, failed reorder leaves it intact',
    (tester) async {
      final catalog = _Catalog([
        _scale('mood', 0),
        _scale('energy', 1),
        _scale('focus', 2),
      ]);
      final l = await _open(tester, catalog);
      final handle = _control('scale-handle-mood');
      await _tap(tester, handle);
      expect(
        tester.widget<OutlinedButton>(_control('scale-up-mood')).onPressed,
        isNull,
      );
      catalog.failWrite = true;
      await _tap(tester, _control('scale-down-mood'));
      expect(find.text(l.scaleWriteError), findsOneWidget);
      expect(catalog.ids, ['mood', 'energy', 'focus']);
      catalog.failWrite = false;
      await _tap(tester, _control('scale-down-mood'));
      expect(catalog.ids, ['energy', 'mood', 'focus']);
      expect(find.text('${l.mood}: ${l.scaleMoved(2, 3)}'), findsOneWidget);
      await _tap(tester, _control('scale-up-mood'));
      expect(catalog.ids, ['mood', 'energy', 'focus']);
      await _tap(tester, handle);
      final start = tester.getCenter(handle);
      final end = tester.getBottomLeft(_control('scale-row-focus'));
      final drag = await tester.startGesture(start);
      await tester.pump();
      // Двигаем указатель постепенно, как реальный пользователь:
      // единственный скачок на всю высоту списка ReorderableListView
      // не раскладывает на промежуточные сдвиги.
      final distance = end.dy + 12 - start.dy;
      for (var step = 0; step < 8; step++) {
        await drag.moveBy(Offset(0, distance / 8));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await drag.up();
      await tester.pumpAndSettle();
      expect(catalog.ids, ['energy', 'focus', 'mood']);
    },
  );

  testWidgets('read error offers retry', (tester) async {
    final catalog = _Catalog([_scale('mood', 0)])..failRead = true;
    final l = await _open(tester, catalog);
    expect(find.text(l.scaleReadError), findsOneWidget);
    catalog.failRead = false;
    await _tap(tester, find.text(l.retry));

    expect(find.text(l.mood), findsOneWidget);
  });

  for (final language in ['en', 'ru']) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'pinned state row opens restricted editor in $language ${brightness.name}',
        (tester) async {
          final catalog = _Catalog([
            _overall(-1),
            _scale('mood', 0),
            _scale('energy', 1),
          ]);
          final l = await _open(
            tester,
            catalog,
            language: language,
            brightness: brightness,
          );
          // Закреплённая строка первая, без ручки и кнопок перестановки.
          expect(find.text(l.summaryOverall), findsOneWidget);
          expect(_control('scale-handle-overall'), findsNothing);
          expect(_control('scale-up-overall'), findsNothing);
          expect(_control('scale-down-overall'), findsNothing);
          expect(_control('scale-handle-mood'), findsOneWidget);
          expect(
            tester.getTopLeft(_control('scale-row-overall')).dy,
            lessThan(tester.getTopLeft(_control('scale-row-mood')).dy),
          );
          // Перестановка обычных шкал не затрагивает «Состояние».
          await _tap(tester, _control('scale-handle-mood'));
          await _tap(tester, _control('scale-down-mood'));
          expect(catalog.lastReorderIds, ['energy', 'mood']);
          expect(catalog.ids.indexOf(summaryScaleId), 0);

          // Ограниченный редактор: только цвет, маркер и предпросмотр.
          await _tap(tester, _control('scale-edit-overall'));
          expect(find.text(l.summaryOverall), findsWidgets);
          expect(_control('scale-name'), findsNothing);
          expect(find.byType(SwitchListTile), findsNothing);
          expect(_control('scale-contribution-none'), findsNothing);
          expect(_control('scale-disable'), findsNothing);
          await _tap(tester, find.byTooltip(l.scaleBlue));
          await _tap(tester, find.byTooltip(l.scaleDiamond));
          // Ошибка записи сохраняет черновик и выбранный внешний вид.
          catalog.failWrite = true;
          await _tap(tester, _control('scale-save'));
          expect(find.text(l.scaleWriteError), findsOneWidget);
          final blue = tester.widget<IconButton>(
            find.ancestor(
              of: find.byTooltip(l.scaleBlue),
              matching: find.byType(IconButton),
            ),
          );
          expect(blue.isSelected, isTrue);
          catalog.failWrite = false;
          await _tap(tester, _control('scale-save'));
          final saved = catalog.scales.firstWhere(
            (s) => s.id == summaryScaleId,
          );
          expect(saved.name, isNull);
          expect(saved.color, 0xff42759f);
          expect(saved.marker, ScaleMarker.diamond);
          expect(saved.contribution, ScaleContribution.none);
          expect(saved.isRequired, isFalse);
        },
      );
    }
  }
}

DiaryScale _scale(String id, int position) => DiaryScale(
  id: id,
  name: null,
  isRequired: true,
  color: 0xff3a7045,
  marker: ScaleMarker.circle,
  contribution: ScaleContribution.direct,
  isEnabled: true,
  position: position,
);

DiaryScale _overall(int position) => DiaryScale(
  id: summaryScaleId,
  name: null,
  isRequired: false,
  color: 0xff315c39,
  marker: ScaleMarker.circle,
  contribution: ScaleContribution.none,
  isEnabled: true,
  position: position,
);

class _Catalog implements DiaryScaleCatalog {
  _Catalog(this.scales);

  final List<DiaryScale> scales;
  final Set<String> _hidden = {};
  bool failRead = false;
  bool failWrite = false;
  int writeAttempts = 0;
  List<String>? lastReorderIds;

  List<String> get ids => [for (final scale in scales) scale.id];

  @override
  Future<List<DiaryScale>> readAll() async {
    if (failRead) throw StateError('Synthetic read error');
    return List.of(scales);
  }

  void _checkWrite() {
    writeAttempts++;
    if (failWrite) throw StateError('Synthetic write error');
  }

  @override
  Future<String> create(DiaryScaleDraft draft) async {
    _checkWrite();
    final scale = _apply(_scale('custom-1', scales.length), draft: draft);
    scales.add(scale);
    return scale.id;
  }

  @override
  Future<void> update(String id, DiaryScaleDraft draft) async {
    _checkWrite();
    final index = ids.indexOf(id);
    scales[index] = _apply(scales[index], draft: draft);
  }

  @override
  Future<void> setEnabled(String id, bool enabled) async {
    _checkWrite();
    final index = ids.indexOf(id);
    scales[index] = _apply(scales[index], enabled: enabled);
  }

  @override
  Future<void> reorder(List<String> enabledIds) async {
    _checkWrite();
    // Полезная нагрузка не содержит закреплённую шкалу «Состояние».
    lastReorderIds = List.of(enabledIds);
    final byId = {for (final scale in scales) scale.id: scale};
    final order = enabledIds.iterator;
    for (var index = 0; index < scales.length; index++) {
      if (scales[index].id == summaryScaleId) continue;
      if (!scales[index].isEnabled) continue;
      order.moveNext();
      scales[index] = _apply(byId[order.current]!, position: index);
    }
  }

  @override
  Future<Set<String>> readHiddenSeries() async => Set.of(_hidden);

  @override
  Future<void> setSeriesVisible(String id, bool visible) async {
    if (visible) {
      _hidden.remove(id);
    } else {
      _hidden.add(id);
    }
  }

  DiaryScale _apply(
    DiaryScale scale, {
    DiaryScaleDraft? draft,
    bool? enabled,
    int? position,
  }) => DiaryScale(
    id: scale.id,
    name: draft == null ? scale.name : draft.name,
    isRequired: draft?.isRequired ?? scale.isRequired,
    color: draft?.color ?? scale.color,
    marker: draft?.marker ?? scale.marker,
    contribution: draft?.contribution ?? scale.contribution,
    isEnabled: enabled ?? scale.isEnabled,
    position: position ?? scale.position,
  );
}
