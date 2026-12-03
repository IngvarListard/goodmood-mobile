// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'diary_scale.dart';
import 'diary_scale_catalog.dart';
import 'diary_scale_editor.dart';
import 'diary_scale_presentation.dart';

/// Returns whether the catalog changed so the diary can refresh its scales.
class DiaryScalesScreen extends StatefulWidget {
  const DiaryScalesScreen({required this.catalog, super.key});

  final DiaryScaleCatalog catalog;

  @override
  State<DiaryScalesScreen> createState() => _DiaryScalesScreenState();
}

class _DiaryScalesScreenState extends State<DiaryScalesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  List<DiaryScale>? _scales;
  bool _readFailed = false;
  String? _orderId;
  String? _announcement;
  bool _busy = false;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this)..addListener(_tabChanged);
    _read();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _read() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _readFailed = false;
    });
    try {
      final scales = await widget.catalog.readAll();
      if (!mounted) return;
      setState(() {
        _scales = scales;
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _readFailed = true;
        _busy = false;
      });
    }
  }

  void _tabChanged() {
    if (_orderId != null || _announcement != null) {
      setState(() {
        _orderId = null;
        _announcement = null;
      });
    }
  }

  Future<void> _edit([DiaryScale? scale]) async {
    if (_busy) return;
    final result = await Navigator.of(context).push<DiaryScaleEditResult>(
      MaterialPageRoute(
        builder: (_) => DiaryScaleEditor(catalog: widget.catalog, scale: scale),
      ),
    );
    if (!mounted || result == null) return;
    if (result == DiaryScaleEditResult.disabled) _tabs.animateTo(1);
    setState(() {
      _changed = true;
      _orderId = null;
      _announcement = null;
    });
    await _read();
  }

  Future<void> _mutate(
    Future<void> Function() action, {
    String? announcement,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _changed = true;
        _announcement = announcement;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.scaleWriteError)),
      );
      return;
    }
    if (_busy || !mounted) return;
    await _read();
  }

  void _move(List<DiaryScale> scales, int from, int to) {
    if (from == to) return;
    final l = AppLocalizations.of(context)!;
    final ids = [for (final scale in scales) scale.id];
    ids.insert(to, ids.removeAt(from));
    _mutate(
      () => widget.catalog.reorder(ids),
      announcement:
          '${diaryScaleName(l, scales[from])}: '
          '${l.scaleMoved(to + 1, ids.length)}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final all = _scales;
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(l.scaleCatalogTitle),
          bottom: TabBar(
            controller: _tabs,
            tabs: [
              Tab(text: l.scaleActiveTab),
              Tab(text: l.scaleDisabledTab),
            ],
          ),
        ),
        body: SafeArea(
          top: false,
          child: _readFailed
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(l.scaleReadError),
                        TextButton(onPressed: _read, child: Text(l.retry)),
                      ],
                    ),
                  ),
                )
              : all == null
              ? const Center(child: CircularProgressIndicator())
              : TabBarView(
                  controller: _tabs,
                  children: [
                    _active(l, all.where((scale) => scale.isEnabled).toList()),
                    _disabled(
                      l,
                      all.where((scale) => !scale.isEnabled).toList(),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _active(AppLocalizations l, List<DiaryScale> scales) {
    final colors = Theme.of(context).colorScheme;
    // Производная шкала «Состояние» закреплена первой строкой
    // и не участвует в сортировке.
    final pinned = [
      for (final scale in scales)
        if (scale.id == summaryScaleId) scale,
    ];
    final ordinary = [
      for (final scale in scales)
        if (scale.id != summaryScaleId) scale,
    ];
    return ReorderableListView.builder(
      key: const PageStorageKey('diary-scales-active'),
      padding: const EdgeInsets.all(16),
      buildDefaultDragHandles: false,
      onReorderItem: (from, to) => _move(ordinary, from, to),
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.tonalIcon(
            onPressed: _busy ? null : () => _edit(),
            icon: const Icon(Icons.add),
            label: Text(l.scaleAdd),
          ),
          const SizedBox(height: 12),
          for (final scale in pinned) _pinnedRow(l, scale),
          if (ordinary.length > 1)
            Text(
              l.scaleOrderHint,
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
          if (_announcement case final announcement?)
            Semantics(
              liveRegion: true,
              child: Text(
                announcement,
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
            ),
          if (scales.isEmpty)
            _ScaleEmpty(title: l.scaleNoActive, hint: l.scaleNoActiveHint),
          const SizedBox(height: 8),
        ],
      ),
      itemCount: ordinary.length,
      itemBuilder: (context, index) {
        final scale = ordinary[index];
        final open = _orderId == scale.id;
        return Card.outlined(
          key: ValueKey('scale-row-${scale.id}'),
          margin: const EdgeInsets.only(bottom: 8),
          child: Column(
            children: [
              Row(
                children: [
                  if (ordinary.length > 1)
                    ReorderableDragStartListener(
                      key: ValueKey('scale-handle-${scale.id}'),
                      index: index,
                      enabled: !_busy,
                      child: Semantics(
                        expanded: open,
                        child: IconButton(
                          tooltip:
                              '${l.scaleOrderHandle}: ${diaryScaleName(l, scale)}',
                          onPressed: _busy
                              ? null
                              : () => setState(
                                  () => _orderId = open ? null : scale.id,
                                ),
                          icon: const Icon(Icons.drag_indicator),
                        ),
                      ),
                    ),
                  Expanded(child: _editTile(l, scale)),
                ],
              ),
              if (open)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      OutlinedButton.icon(
                        key: ValueKey('scale-up-${scale.id}'),
                        onPressed: _busy || index == 0
                            ? null
                            : () => _move(ordinary, index, index - 1),
                        icon: const Icon(Icons.arrow_upward),
                        label: Text(l.catalogMoveUp),
                      ),
                      OutlinedButton.icon(
                        key: ValueKey('scale-down-${scale.id}'),
                        onPressed: _busy || index == ordinary.length - 1
                            ? null
                            : () => _move(ordinary, index, index + 1),
                        icon: const Icon(Icons.arrow_downward),
                        label: Text(l.catalogMoveDown),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  /// Закреплённая строка «Состояние»: без ручки перетаскивания,
  /// открывает ограниченный редактор внешнего вида.
  Widget _pinnedRow(AppLocalizations l, DiaryScale scale) => Card.outlined(
    key: ValueKey('scale-row-${scale.id}'),
    margin: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Icon(
            Icons.push_pin,
            size: 20,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        Expanded(child: _editTile(l, scale)),
      ],
    ),
  );

  Widget _disabled(AppLocalizations l, List<DiaryScale> scales) => ListView(
    key: const PageStorageKey('diary-scales-disabled'),
    padding: const EdgeInsets.all(16),
    children: [
      Text(l.scaleDisabledHint),
      const SizedBox(height: 12),
      if (scales.isEmpty)
        _ScaleEmpty(title: l.scaleNoDisabled, hint: l.scaleNoDisabledHint),
      for (final scale in scales)
        Card.outlined(
          margin: const EdgeInsets.only(bottom: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _editTile(l, scale),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: OutlinedButton.icon(
                  key: ValueKey('scale-restore-${scale.id}'),
                  onPressed: _busy
                      ? null
                      : () => _mutate(
                          () => widget.catalog.setEnabled(scale.id, true),
                        ),
                  icon: const Icon(Icons.restore),
                  label: Text(l.scaleRestore),
                ),
              ),
            ],
          ),
        ),
    ],
  );

  Widget _editTile(AppLocalizations l, DiaryScale scale) => ListTile(
    key: ValueKey('scale-edit-${scale.id}'),
    onTap: _busy ? null : () => _edit(scale),
    leading: DiaryScaleMarker(marker: scale.marker, color: scale.color),
    title: Text(diaryScaleName(l, scale)),
    // «Состояние» — производный ряд: обязательность и вклад к нему неприменимы.
    subtitle: scale.id == summaryScaleId
        ? null
        : Text(
            '${scale.isRequired ? l.scaleRequired : l.scaleOptional} · '
            '${scaleContributionLabel(l, scale.contribution)}',
          ),
    trailing: const Icon(Icons.edit_outlined),
  );
}

class _ScaleEmpty extends StatelessWidget {
  const _ScaleEmpty({required this.title, required this.hint});

  final String title;
  final String hint;

  @override
  Widget build(BuildContext context) => Card.outlined(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Semantics(
        liveRegion: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(hint),
          ],
        ),
      ),
    ),
  );
}
