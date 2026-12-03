// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'diary_scale.dart';
import 'diary_scale_catalog.dart';
import 'diary_scale_presentation.dart';

enum DiaryScaleEditResult { saved, disabled }

String scaleContributionLabel(AppLocalizations l, ScaleContribution value) =>
    switch (value) {
      ScaleContribution.direct => l.scaleDirect,
      ScaleContribution.reverse => l.scaleReverse,
      ScaleContribution.none => l.scaleNoContribution,
    };

class DiaryScaleEditor extends StatefulWidget {
  const DiaryScaleEditor({
    required this.catalog,
    required this.scale,
    super.key,
  });

  final DiaryScaleCatalog catalog;
  final DiaryScale? scale;

  @override
  State<DiaryScaleEditor> createState() => _DiaryScaleEditorState();
}

class _DiaryScaleEditorState extends State<DiaryScaleEditor> {
  static const _green = 0xff4b7657;
  final _name = TextEditingController();
  final _nameFocus = FocusNode();
  final _firstContributionFocus = FocusNode();
  final _contributionGroup = GlobalKey();
  late bool _required;
  late int _color;
  late ScaleMarker _marker;
  late ScaleContribution? _contribution;
  bool _initializedName = false;
  bool _nameError = false;
  bool _contributionError = false;
  bool _writeError = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final scale = widget.scale;
    _required = scale?.isRequired ?? false;
    _color = scale?.color ?? _green;
    _marker = scale?.marker ?? ScaleMarker.circle;
    _contribution = scale?.contribution;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initializedName) return;
    _initializedName = true;
    if (widget.scale case final scale?) {
      _name.text = diaryScaleName(AppLocalizations.of(context)!, scale);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    _firstContributionFocus.dispose();
    super.dispose();
  }

  Future<bool> _confirm({
    required String title,
    required String body,
    required String action,
    bool destructive = false,
  }) async {
    final cancel = AppLocalizations.of(context)!.cancel;
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(title),
            content: Text(body),
            actions: [
              TextButton(
                autofocus: true,
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(cancel),
              ),
              if (destructive)
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text(action),
                )
              else
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text(action),
                ),
            ],
          ),
        ) ==
        true;
  }

  Future<void> _save() async {
    if (_busy) return;
    // Для производной шкалы «Состояние» меняются только цвет и маркер:
    // имя, обязательность и вклад не редактируются.
    if (widget.scale?.id == summaryScaleId) {
      FocusScope.of(context).unfocus();
      final draft = DiaryScaleDraft(
        name: null,
        isRequired: false,
        color: _color,
        marker: _marker,
        contribution: ScaleContribution.none,
      );
      await _write(
        () => widget.catalog.update(widget.scale!.id, draft),
        DiaryScaleEditResult.saved,
      );
      return;
    }
    final l = AppLocalizations.of(context)!;
    final name = _name.text.trim();
    final contribution = _contribution;
    setState(() {
      _nameError = name.isEmpty;
      _contributionError = contribution == null;
      _writeError = false;
    });
    if (name.isEmpty) {
      _nameFocus.requestFocus();
      return;
    }
    if (contribution == null) {
      _firstContributionFocus.requestFocus();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final group = _contributionGroup.currentContext;
        if (group != null) {
          Scrollable.ensureVisible(
            group,
            duration: const Duration(milliseconds: 200),
          );
        }
      });
      return;
    }
    final scale = widget.scale;
    if (scale != null && contribution != scale.contribution) {
      final accepted = await _confirm(
        title: l.scaleRecalculate,
        body: l.scaleRecalculateHint,
        action: l.scaleRecalculateAction,
      );
      if (!accepted || !mounted) return;
    }
    final draft = DiaryScaleDraft(
      // Keep untouched built-in names localized in every locale.
      name:
          scale != null &&
              scale.name == null &&
              name == diaryScaleName(l, scale)
          ? null
          : name,
      isRequired: _required,
      color: _color,
      marker: _marker,
      contribution: contribution,
    );
    await _write(() async {
      if (scale == null) {
        await widget.catalog.create(draft);
      } else {
        await widget.catalog.update(scale.id, draft);
      }
    }, DiaryScaleEditResult.saved);
  }

  Future<void> _disable() async {
    final l = AppLocalizations.of(context)!;
    if (_busy ||
        !await _confirm(
          title: l.scaleDisableTitle,
          body: l.scaleDisableHint,
          action: l.scaleDisable,
          destructive: true,
        ) ||
        !mounted) {
      return;
    }
    await _write(
      () => widget.catalog.setEnabled(widget.scale!.id, false),
      DiaryScaleEditResult.disabled,
    );
  }

  Future<void> _write(
    Future<void> Function() action,
    DiaryScaleEditResult result,
  ) async {
    setState(() {
      _busy = true;
      _writeError = false;
    });
    try {
      await action();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _writeError = true;
      });
      return;
    }
    if (mounted) Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final scale = widget.scale;
    // Ограниченный режим для производной шкалы «Состояние»:
    // доступны только цвет, маркер и предпросмотр.
    final isSummary = scale?.id == summaryScaleId;
    final palette = {
      _green: l.scaleGreen,
      0xff42759f: l.scaleBlue,
      0xff765c9d: l.scalePurple,
      0xffa4466a: l.scalePink,
      0xffa35b39: l.scaleTerracotta,
      0xff7b691c: l.scaleOlive,
    };
    if (scale != null) {
      palette.putIfAbsent(scale.color, () => l.scaleCurrentColor);
    }
    final markerLabels = {
      ScaleMarker.circle: l.scaleCircle,
      ScaleMarker.triangle: l.scaleTriangle,
      ScaleMarker.square: l.scaleSquare,
      ScaleMarker.diamond: l.scaleDiamond,
    };
    final hints = {
      ScaleContribution.direct: l.scaleDirectHint,
      ScaleContribution.reverse: l.scaleReverseHint,
      ScaleContribution.none: l.scaleNoContributionHint,
    };
    return PopScope<DiaryScaleEditResult>(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            scale == null
                ? l.scaleNew
                : isSummary
                ? diaryScaleName(l, scale)
                : l.scaleEdit,
          ),
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  children: [
                    if (isSummary) ...[
                      Text(
                        diaryScaleName(l, scale!),
                        key: const ValueKey('scale-summary-name'),
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 16),
                    ] else ...[
                      TextField(
                        key: const ValueKey('scale-name'),
                        controller: _name,
                        focusNode: _nameFocus,
                        autofocus: scale == null,
                        enabled: !_busy,
                        textCapitalization: TextCapitalization.sentences,
                        onChanged: (_) => setState(() => _nameError = false),
                        decoration: InputDecoration(
                          labelText: l.scaleName,
                          hintText: l.scaleNameExample,
                          errorText: _nameError ? l.scaleNameError : null,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Card.outlined(
                        margin: EdgeInsets.zero,
                        child: SwitchListTile(
                          title: Text(l.scaleRequiredTitle),
                          subtitle: Text(l.scaleRequiredHint),
                          value: _required,
                          onChanged: _busy
                              ? null
                              : (value) => setState(() => _required = value),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    Text(l.scaleColor, style: theme.textTheme.titleSmall),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final entry in palette.entries)
                          _swatch(
                            label: entry.value,
                            color: entry.key,
                            marker: ScaleMarker.circle,
                            selected: _color == entry.key,
                            onPressed: () => setState(() => _color = entry.key),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(l.scaleMarker, style: theme.textTheme.titleSmall),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final entry in markerLabels.entries)
                          _swatch(
                            label: entry.value,
                            color: _color,
                            marker: entry.key,
                            selected: _marker == entry.key,
                            onPressed: () =>
                                setState(() => _marker = entry.key),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _preview(l),
                    const SizedBox(height: 16),
                    if (!isSummary)
                      Column(
                        key: _contributionGroup,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l.scaleContribution,
                            style: theme.textTheme.titleMedium,
                          ),
                          Text(l.scaleContributionHint),
                          const SizedBox(height: 6),
                          RadioGroup<ScaleContribution>(
                            groupValue: _contribution,
                            onChanged: (value) => setState(() {
                              _contribution = value;
                              _contributionError = false;
                            }),
                            child: Column(
                              children: [
                                for (final value in ScaleContribution.values)
                                  Card.outlined(
                                    margin: const EdgeInsets.only(bottom: 8),
                                    child: RadioListTile<ScaleContribution>(
                                      key: ValueKey(
                                        'scale-contribution-${value.name}',
                                      ),
                                      value: value,
                                      enabled: !_busy,
                                      focusNode:
                                          value == ScaleContribution.direct
                                          ? _firstContributionFocus
                                          : null,
                                      title: Text(
                                        scaleContributionLabel(l, value),
                                      ),
                                      subtitle: Text(hints[value]!),
                                      controlAffinity:
                                          ListTileControlAffinity.leading,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (_contributionError)
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                l.scaleContributionError,
                                style: TextStyle(color: colors.error),
                              ),
                            ),
                        ],
                      ),
                    if (!isSummary &&
                        scale != null &&
                        _contribution != scale.contribution)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          l.scaleRecalculateHint,
                          style: TextStyle(color: colors.onSurfaceVariant),
                        ),
                      ),
                    if (!isSummary && (scale?.isEnabled ?? false))
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: OutlinedButton(
                          key: const ValueKey('scale-disable'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: colors.error,
                          ),
                          onPressed: _busy ? null : _disable,
                          child: Text(l.scaleDisable),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_writeError)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          l.scaleWriteError,
                          style: TextStyle(color: colors.error),
                        ),
                      ),
                    OverflowBar(
                      alignment: MainAxisAlignment.end,
                      spacing: 8,
                      overflowSpacing: 4,
                      children: [
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => Navigator.of(context).pop(),
                          child: Text(l.cancel),
                        ),
                        FilledButton(
                          key: const ValueKey('scale-save'),
                          onPressed: _busy ? null : _save,
                          child: Text(
                            scale == null ? l.scaleAdd : l.activityEditorSave,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _swatch({
    required String label,
    required int color,
    required ScaleMarker marker,
    required bool selected,
    required VoidCallback onPressed,
  }) => IconButton.outlined(
    tooltip: label,
    isSelected: selected,
    style: IconButton.styleFrom(
      minimumSize: const Size.square(48),
      visualDensity: VisualDensity.standard,
      side: BorderSide(
        color: selected
            ? Theme.of(context).colorScheme.primary
            : Theme.of(context).colorScheme.outlineVariant,
        width: selected ? 2 : 1,
      ),
    ),
    onPressed: _busy ? null : onPressed,
    icon: DiaryScaleMarker(marker: marker, color: color, size: 27),
  );

  Widget _preview(AppLocalizations l) {
    final theme = Theme.of(context);
    // В ограниченном режиме имя производной шкалы локализовано
    // и не редактируется, признак обязательности не показывается.
    final scale = widget.scale;
    final isSummary = scale?.id == summaryScaleId;
    final name = isSummary ? diaryScaleName(l, scale!) : _name.text.trim();
    return Card.filled(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.scalePreview, style: theme.textTheme.labelMedium),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DiaryScaleMarker(marker: _marker, color: _color),
                Text(
                  name.isEmpty ? l.scalePreviewName : name,
                  style: theme.textTheme.titleSmall,
                ),
                if (!isSummary)
                  Text(_required ? l.scaleRequired : l.scaleOptional),
              ],
            ),
            const SizedBox(height: 4),
            const ExcludeSemantics(
              child: Row(
                children: [
                  Text('0'),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.all(8),
                      child: Divider(),
                    ),
                  ),
                  Text('10'),
                ],
              ),
            ),
            Text(l.scaleRange, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
