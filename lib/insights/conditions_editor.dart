// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../entries/entry.dart';
import '../l10n/app_localizations.dart';
import '../scales/diary_scale.dart';
import '../scales/diary_scale_presentation.dart';
import 'insight_repository.dart';

/// Assigns inclusive 0..10 scale ranges to a thought.
///
/// The editor works on a clone of [initialConditions] and never persists,
/// changes the thought link, or reads insight text. It returns through
/// [Navigator.pop]: `null` keeps the previous conditions, `[]` clears them,
/// and a non-empty list replaces the conditions. Entry ratings used for
/// substitution are copied into ranges (a snapshot), not kept as a link.
class ConditionsEditor extends StatefulWidget {
  const ConditionsEditor({
    super.key,
    required this.initialConditions,
    required this.scales,
    required this.readEntries,
    this.previewText = '',
  });

  final List<InsightCondition> initialConditions;
  final List<DiaryScale> scales;
  final Future<List<SavedEntry>> Function() readEntries;
  final String previewText;

  @override
  State<ConditionsEditor> createState() => _ConditionsEditorState();
}

enum _PresetKind { low, mid, high }

enum _RussianGender { neuter, feminine, masculine }

class _Preset {
  const _Preset(this.kind, this.from, this.to);
  final _PresetKind kind;
  final int from;
  final int to;
  String get key => kind.name;
}

const _presets = [
  _Preset(_PresetKind.low, 0, 3),
  _Preset(_PresetKind.mid, 4, 6),
  _Preset(_PresetKind.high, 7, 10),
];

class _ConditionsEditorState extends State<ConditionsEditor> {
  late final List<InsightCondition> _working;
  final _scrollController = ScrollController();
  final _scalePickerKey = GlobalKey();

  List<SavedEntry>? _entries;
  var _entriesLoading = true;
  var _entriesError = false;
  var _scalePickerOpen = false;
  List<InsightCondition>? _beforeSubstitution;
  SavedEntry? _substitutedEntry;
  List<String> _skippedNames = const [];

  @override
  void initState() {
    super.initState();
    _working = List<InsightCondition>.of(widget.initialConditions);
    _loadEntries();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadEntries() async {
    try {
      final result = await widget.readEntries();
      if (!mounted) return;
      final sorted = List<SavedEntry>.of(result)..sort(_newestFirst);
      setState(() {
        _entries = sorted;
        _entriesLoading = false;
        _entriesError = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _entries = null;
        _entriesLoading = false;
        _entriesError = true;
      });
    }
  }

  void _retryEntries() {
    setState(() {
      _entriesLoading = true;
      _entriesError = false;
    });
    _loadEntries();
  }

  /// Matches `EntryStore.readLatest`: local event time, then creation, then ID.
  /// Missing event time never guesses and sorts after a known time on that day.
  static int _newestFirst(SavedEntry a, SavedEntry b) {
    final byDate = b.entry.date.compareTo(a.entry.date);
    if (byDate != 0) return byDate;
    final aMinute = a.entry.eventMinuteOfDay;
    final bMinute = b.entry.eventMinuteOfDay;
    if (aMinute != bMinute) {
      if (aMinute == null) return 1;
      if (bMinute == null) return -1;
      return bMinute.compareTo(aMinute);
    }
    final aCreated = a.createdAt;
    final bCreated = b.createdAt;
    if (aCreated != null && bCreated != null) {
      final byCreated = bCreated.compareTo(aCreated);
      if (byCreated != 0) return byCreated;
    } else if (aCreated != null) {
      return -1;
    } else if (bCreated != null) {
      return 1;
    }
    return b.id.compareTo(a.id);
  }

  DiaryScale? _scaleById(String id) {
    for (final scale in widget.scales) {
      if (scale.id == id) return scale;
    }
    return null;
  }

  String _scaleName(AppLocalizations l, String id) {
    final scale = _scaleById(id);
    return scale == null ? id : diaryScaleName(l, scale);
  }

  String _scaleLabel(AppLocalizations l, String id) {
    final scale = _scaleById(id);
    if (scale == null) return id;
    final name = diaryScaleName(l, scale);
    return scale.isEnabled ? name : l.entryDisabledScale(name);
  }

  String _formatDate(BuildContext context, DateTime date) => DateFormat.yMMMd(
    Localizations.localeOf(context).toString(),
  ).format(date);

  String _presetLabel(AppLocalizations l, String scaleId, _PresetKind kind) {
    final gender = switch (scaleId) {
      'mood' => _RussianGender.neuter,
      'focus' => _RussianGender.masculine,
      _ => _RussianGender.feminine,
    };
    return switch (kind) {
      _PresetKind.low => switch (gender) {
        _RussianGender.neuter => l.presetLowNeuter,
        _RussianGender.feminine => l.presetLowFeminine,
        _RussianGender.masculine => l.presetLowMasculine,
      },
      _PresetKind.mid => switch (gender) {
        _RussianGender.neuter => l.presetMidNeuter,
        _RussianGender.feminine => l.presetMidFeminine,
        _RussianGender.masculine => l.presetMidMasculine,
      },
      _PresetKind.high => switch (gender) {
        _RussianGender.neuter => l.presetHighNeuter,
        _RussianGender.feminine => l.presetHighFeminine,
        _RussianGender.masculine => l.presetHighMasculine,
      },
    };
  }

  List<DiaryScale> _availableScales() {
    final used = {for (final condition in _working) condition.scaleId};
    return [
      for (final scale in widget.scales)
        if (scale.id != summaryScaleId &&
            scale.isEnabled &&
            !used.contains(scale.id))
          scale,
    ];
  }

  void _toggleScalePicker() {
    setState(() => _scalePickerOpen = !_scalePickerOpen);
    if (!_scalePickerOpen) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = _scalePickerKey.currentContext;
      if (!mounted || context == null) return;
      Scrollable.ensureVisible(
        context,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    });
  }

  void _addScale(DiaryScale scale) {
    if (_working.any((condition) => condition.scaleId == scale.id)) return;
    setState(() {
      _working.add(InsightCondition(scale.id, 4, 6));
      _scalePickerOpen = false;
    });
  }

  void _removeCondition(int index) {
    if (index < 0 || index >= _working.length) return;
    setState(() {
      _working.removeAt(index);
      _scalePickerOpen = false;
    });
  }

  void _setPreset(int index, int from, int to) {
    if (index < 0 || index >= _working.length) return;
    setState(() {
      final current = _working[index];
      _working[index] = InsightCondition(current.scaleId, from, to);
    });
  }

  void _setRange(int index, RangeValues values) {
    if (index < 0 || index >= _working.length) return;
    final current = _working[index];
    final from = values.start.round().clamp(0, 10);
    final to = values.end.round().clamp(0, 10);
    final low = from <= to ? from : to;
    final high = from <= to ? to : from;
    if (low == current.from && high == current.to) return;
    setState(() {
      _working[index] = InsightCondition(current.scaleId, low, high);
    });
  }

  void _applyEntry(SavedEntry entry, AppLocalizations l) {
    final before = List<InsightCondition>.of(_working);
    final next = <InsightCondition>[];
    final skipped = <String>[];
    final known = <String>{};
    for (final scale in widget.scales) {
      if (scale.id == summaryScaleId) continue;
      known.add(scale.id);
      final value = entry.entry.ratings[scale.id];
      if (value == null) {
        if (scale.isEnabled) skipped.add(diaryScaleName(l, scale));
        continue;
      }
      final rating = value.clamp(0, 10);
      next.add(
        InsightCondition(
          scale.id,
          (rating - 1).clamp(0, 10),
          (rating + 1).clamp(0, 10),
        ),
      );
    }
    // Ratings can only refer to catalog scales, but keep an unknown rating
    // visible as a normal condition if a synthetic caller passes one.
    final extraRatings = [
      for (final rating in entry.entry.ratings.entries)
        if (rating.key != summaryScaleId &&
            !known.contains(rating.key) &&
            rating.value >= 0 &&
            rating.value <= 10)
          rating,
    ]..sort((a, b) => a.key.compareTo(b.key));
    for (final rating in extraRatings) {
      next.add(
        InsightCondition(
          rating.key,
          (rating.value - 1).clamp(0, 10),
          (rating.value + 1).clamp(0, 10),
        ),
      );
    }
    setState(() {
      _beforeSubstitution = before;
      _working
        ..clear()
        ..addAll(next);
      _substitutedEntry = entry;
      _skippedNames = skipped;
      _scalePickerOpen = false;
    });
  }

  void _undoSubstitution() {
    final before = _beforeSubstitution;
    if (before == null) return;
    setState(() {
      _working
        ..clear()
        ..addAll(before);
      _beforeSubstitution = null;
      _substitutedEntry = null;
      _skippedNames = const [];
      _scalePickerOpen = false;
    });
  }

  void _cancel() => Navigator.of(context).pop();

  void _save() =>
      Navigator.of(context).pop(List<InsightCondition>.of(_working));

  void _openEntryPicker(AppLocalizations l) {
    final entries = _entries;
    if (entries == null || entries.isEmpty) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        final media = MediaQuery.of(sheetContext);
        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: media.size.height * 0.82),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 8, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          l.conditionChooseEntry,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: MaterialLocalizations.of(
                          sheetContext,
                        ).closeButtonTooltip,
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.of(sheetContext).pop(),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: Text(
                    l.conditionSourceNote,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                    itemCount: entries.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      return _entryOption(
                        context,
                        l,
                        entry,
                        latest: index == 0,
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          _applyEntry(entry, l);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final preview = widget.previewText.trim();
    final available = _availableScales();
    return Scaffold(
      key: const ValueKey('conditions-editor-screen'),
      appBar: AppBar(
        leading: IconButton(
          key: const ValueKey('condition-back'),
          icon: const Icon(Icons.arrow_back),
          tooltip: l.conditionBack,
          onPressed: _cancel,
        ),
        title: Text(l.conditionTitle),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  Text(
                    l.conditionIntro,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (preview.isNotEmpty) ...[
                    Card.outlined(
                      key: const ValueKey('condition-context-preview'),
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l.conditionThoughtPreview,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              preview,
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_working.isEmpty)
                    _emptyCard(l)
                  else
                    for (var index = 0; index < _working.length; index++) ...[
                      _conditionRow(
                        context,
                        l,
                        index,
                        _working[index],
                      ),
                      const SizedBox(height: 10),
                    ],
                  if (_scalePickerOpen)
                    _scalePicker(
                      l,
                      available,
                      key: _scalePickerKey,
                    )
                  else if (available.isNotEmpty)
                    OutlinedButton.icon(
                      key: const ValueKey('condition-add'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        side: BorderSide(color: colors.outlineVariant),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      onPressed: _toggleScalePicker,
                      icon: const Icon(Icons.add),
                      label: Text(l.conditionAdd),
                    )
                  else
                    Text(
                      l.conditionAllScalesAdded,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  if (_substitutedEntry != null) ...[
                    const SizedBox(height: 12),
                    _substitutionNotice(context, l),
                  ],
                  const SizedBox(height: 14),
                  _sourceCard(context, l),
                ],
              ),
            ),
            _bottomActions(l),
          ],
        ),
      ),
    );
  }

  Widget _emptyCard(AppLocalizations l) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card.outlined(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: colors.secondaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.tune, color: colors.onSecondaryContainer),
            ),
            const SizedBox(height: 8),
            Text(
              l.conditionEmptyTitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              l.conditionEmptyHint,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _conditionRow(
    BuildContext context,
    AppLocalizations l,
    int index,
    InsightCondition condition,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final name = _scaleName(l, condition.scaleId);
    return Card.outlined(
      key: ValueKey('condition-row-${condition.scaleId}'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _scaleLabel(l, condition.scaleId),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          l.conditionRangeText(condition.from, condition.to),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  key: ValueKey('condition-remove-${condition.scaleId}'),
                  tooltip: l.conditionRemove(name),
                  icon: const Icon(Icons.close),
                  onPressed: () => _removeCondition(index),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Semantics(
                container: true,
                label: l.conditionPresets(name),
                child: Row(
                  children: [
                    for (var i = 0; i < _presets.length; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      _presetButton(
                        context,
                        l,
                        index,
                        condition,
                        _presets[i],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Semantics(
              label: l.conditionRangeSemantics(name),
              value: l.conditionRangeText(condition.from, condition.to),
              child: RangeSlider(
                key: ValueKey('condition-range-${condition.scaleId}'),
                min: 0,
                max: 10,
                divisions: 10,
                values: RangeValues(
                  condition.from.toDouble(),
                  condition.to.toDouble(),
                ),
                labels: RangeLabels(
                  '${condition.from}',
                  '${condition.to}',
                ),
                onChanged: (values) => _setRange(index, values),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 16, 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final mark in const ['0', '5', '10'])
                    ExcludeSemantics(
                      child: Text(
                        mark,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontFeatures: const [
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _presetButton(
    BuildContext context,
    AppLocalizations l,
    int index,
    InsightCondition condition,
    _Preset preset,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final active =
        condition.from == preset.from && condition.to == preset.to;
    return Expanded(
      child: OutlinedButton(
        key: ValueKey(
          'condition-preset-${condition.scaleId}-${preset.key}',
        ),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 52),
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 5),
          backgroundColor: active ? colors.secondaryContainer : null,
          foregroundColor: active
              ? colors.onSecondaryContainer
              : colors.onSurface,
          side: BorderSide(
            color: active ? colors.primary : colors.outlineVariant,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: theme.textTheme.labelMedium?.copyWith(
            fontWeight: active ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
        onPressed: () => _setPreset(index, preset.from, preset.to),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _presetLabel(l, condition.scaleId, preset.kind),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 1),
            Text(
              '${preset.from}–${preset.to}',
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: active
                    ? colors.onSecondaryContainer
                    : colors.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _scalePicker(
    AppLocalizations l,
    List<DiaryScale> available, {
    required Key key,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return KeyedSubtree(
      key: key,
      child: Card.outlined(
        key: const ValueKey('condition-scale-picker'),
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l.conditionAddScale,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l.conditionCloseScalePicker,
                    icon: const Icon(Icons.close),
                    onPressed: _toggleScalePicker,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              if (available.isEmpty)
                Text(
                  l.conditionAllScalesAdded,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                )
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    final width = ((constraints.maxWidth - 8) / 2)
                        .floorToDouble();
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final scale in available)
                          SizedBox(
                            width: width,
                            child: OutlinedButton(
                              key: ValueKey('condition-scale-${scale.id}'),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 46),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                alignment: Alignment.centerLeft,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: () => _addScale(scale),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      diaryScaleName(l, scale),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(Icons.add, size: 18),
                                ],
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _substitutionNotice(BuildContext context, AppLocalizations l) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final entry = _substitutedEntry!;
    final date = _formatDate(context, entry.entry.date);
    final snapshotText = l.conditionSnapshot(date);
    final skippedText = switch (_skippedNames.length) {
      0 => null,
      1 => l.conditionSkippedOne(_skippedNames.single),
      _ => l.conditionSkippedMany(_skippedNames.join(', ')),
    };
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.secondaryContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              Icons.info_outline,
              size: 19,
              color: colors.onSecondaryContainer,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  snapshotText,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurface,
                    height: 1.4,
                  ),
                ),
                if (skippedText != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      skippedText,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurface,
                        height: 1.4,
                      ),
                    ),
                  ),
                if (_beforeSubstitution != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const ValueKey('condition-undo-substitution'),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: _undoSubstitution,
                      icon: const Icon(Icons.undo, size: 18),
                      label: Text(l.conditionUndoSubstitution),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sourceCard(BuildContext context, AppLocalizations l) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final entries = _entries;
    return Card.outlined(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.calendar_today_outlined,
                    size: 21,
                    color: colors.primary,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l.conditionSourceTitle,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        l.conditionSourceNote,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_entriesLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              )
            else if (_entriesError)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l.conditionEntriesError,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.error,
                      ),
                    ),
                  ),
                  TextButton(
                    key: const ValueKey('condition-entries-retry'),
                    onPressed: _retryEntries,
                    child: Text(l.retry),
                  ),
                ],
              )
            else if (entries == null || entries.isEmpty)
              Text(
                l.conditionSourceEmpty,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              )
            else
              _latestEntry(context, l, entries.first),
          ],
        ),
      ),
    );
  }

  Widget _latestEntry(
    BuildContext context,
    AppLocalizations l,
    SavedEntry latest,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final ratings = _ratingChips(context, l, latest);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _formatDate(context, latest.entry.date),
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          if (ratings.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: ratings),
          ],
          const SizedBox(height: 4),
          Wrap(
            spacing: 4,
            runSpacing: 0,
            children: [
              TextButton.icon(
                key: const ValueKey('condition-source-latest'),
                onPressed: () => _applyEntry(latest, l),
                icon: const Icon(Icons.schedule, size: 18),
                label: Text(l.conditionLatestEntry),
              ),
              TextButton.icon(
                key: const ValueKey('condition-source-other'),
                onPressed: () => _openEntryPicker(l),
                icon: const Icon(Icons.history, size: 18),
                label: Text(l.conditionOtherEntry),
              ),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _ratingChips(
    BuildContext context,
    AppLocalizations l,
    SavedEntry entry,
  ) {
    final ratings = entry.entry.ratings;
    final chips = <Widget>[];
    final seen = <String>{};
    for (final scale in widget.scales) {
      if (scale.id == summaryScaleId) continue;
      final value = ratings[scale.id];
      if (value == null) continue;
      seen.add(scale.id);
      chips.add(_valueChip(context, diaryScaleName(l, scale), value));
    }
    final extra = [
      for (final rating in ratings.entries)
        if (!seen.contains(rating.key) && rating.key != summaryScaleId)
          rating,
    ]..sort((a, b) => a.key.compareTo(b.key));
    for (final rating in extra) {
      chips.add(_valueChip(context, rating.key, rating.value));
    }
    return chips;
  }

  Widget _valueChip(BuildContext context, String label, int value) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: '$label '),
            TextSpan(
              text: '$value',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: colors.onSurface,
              ),
            ),
          ],
        ),
        style: theme.textTheme.labelSmall?.copyWith(
          color: colors.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _entryOption(
    BuildContext context,
    AppLocalizations l,
    SavedEntry entry, {
    required bool latest,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final note = entry.entry.note?.replaceAll(RegExp(r'\s+'), ' ').trim();
    final ratings = _ratingChips(context, l, entry);
    return Card.outlined(
      margin: EdgeInsets.zero,
      child: InkWell(
        key: ValueKey('condition-entry-${entry.id}'),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.calendar_today_outlined,
                    size: 16,
                    color: colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _formatDate(context, entry.entry.date),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (latest)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.secondaryContainer,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        l.conditionLatestBadge,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSecondaryContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                note == null || note.isEmpty ? l.conditionNoNote : note,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
              if (ratings.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: ratings),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _bottomActions(AppLocalizations l) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Row(
          children: [
            TextButton(
              key: const ValueKey('condition-cancel'),
              onPressed: _cancel,
              child: Text(l.cancel),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                key: const ValueKey('condition-save'),
                onPressed: _save,
                child: Text(
                  _working.isEmpty
                      ? l.conditionSaveWithout
                      : l.conditionSave,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
