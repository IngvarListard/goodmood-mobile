// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'activity.dart';
import 'activity_catalog.dart';
import 'activity_presentation.dart';
import 'activity_editor.dart';

class ActivityPicker extends StatefulWidget {
  const ActivityPicker({
    required this.catalog,
    required this.selection,
    required this.onSelectionChanged,
    required this.onSave,
    required this.onBack,
    this.saving = false,
    this.saveError = false,
    this.saveUnknown = false,
    this.onCheckHistory,
    this.retainedArchivedIds = const {},
    super.key,
  });

  final ActivityCatalog catalog;
  final Set<int> selection;

  /// Archived activities already linked to the edited entry. They stay visible
  /// while selected so the link can be kept or removed, but an archived
  /// activity cannot be added back after it has been removed.
  final Set<int> retainedArchivedIds;
  final ValueChanged<Set<int>> onSelectionChanged;
  final VoidCallback onSave;
  final VoidCallback onBack;
  final bool saving;
  final bool saveError;
  final bool saveUnknown;
  final VoidCallback? onCheckHistory;

  @override
  State<ActivityPicker> createState() => _ActivityPickerState();
}

class _ActivityPickerState extends State<ActivityPicker> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  late Future<ActivityCatalogSnapshot> _catalog;
  var _query = '';

  @override
  void initState() {
    super.initState();
    _catalog = _readCatalog();
  }

  @override
  void didUpdateWidget(covariant ActivityPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.catalog != oldWidget.catalog) _catalog = _readCatalog();
    if ((widget.saveError && !oldWidget.saveError) ||
        (widget.saveUnknown && !oldWidget.saveUnknown)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
      });
    }
  }

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<ActivityCatalogSnapshot> _readCatalog() =>
      Future.sync(widget.catalog.readCatalog);

  void _retry() => setState(() {
    _catalog = _readCatalog();
  });

  void _searchChanged(String value) => setState(() {
    _query = value;
  });

  void _toggle(int id) {
    final next = {...widget.selection};
    if (!next.remove(id)) next.add(id);
    widget.onSelectionChanged(next);
  }

  Future<void> _addActivity() async {
    FocusScope.of(context).unfocus();
    final id = await openActivityEditor(context, catalog: widget.catalog);
    if (!mounted || id == null) return;
    _search.clear();
    setState(() {
      _query = '';
      _catalog = _readCatalog();
    });
    widget.onSelectionChanged({...widget.selection, id});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Semantics(
          liveRegion: true,
          child: Text(AppLocalizations.of(context)!.catalogActivityAdded),
        ),
      ),
    );
  }

  Widget _addButton(BuildContext context, AppLocalizations l) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: OutlinedButton(
        key: const ValueKey('activity-add'),
        onPressed: widget.saving || widget.saveUnknown ? null : _addActivity,
        style: OutlinedButton.styleFrom(
          visualDensity: VisualDensity.standard,
          minimumSize: const Size.fromHeight(48),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape: const StadiumBorder(),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.add, size: 20),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                l.catalogAdd,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: widget.onBack),
        title: Text(l.activityTitle),
        toolbarHeight: 60,
        titleSpacing: 0,
        titleTextStyle: theme.textTheme.titleLarge?.copyWith(
          color: theme.colorScheme.onSurface,
          fontWeight: FontWeight.w500,
        ),
      ),
      body: SafeArea(
        top: false,
        child: FutureBuilder<ActivityCatalogSnapshot>(
          future: _catalog,
          builder: (context, result) => Column(
            children: [
              Expanded(
                child: ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  children: [
                    _searchField(context, l),
                    const SizedBox(height: 8),
                    _addButton(context, l),
                    if (widget.saveUnknown)
                      _notice(
                        context,
                        l.saveUnknown,
                        actionLabel: l.checkHistory,
                        onAction: widget.onCheckHistory,
                      )
                    else if (widget.saveError)
                      _notice(context, l.saveError),
                    if (result.connectionState != ConnectionState.done)
                      const Center(
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: CircularProgressIndicator(),
                        ),
                      )
                    else if (result.hasError)
                      _notice(
                        context,
                        l.activityReadError,
                        actionLabel: l.retry,
                        onAction: _retry,
                      )
                    else
                      ..._groups(context, l, result.requireData),
                  ],
                ),
              ),
              _footer(
                context,
                l,
                ready:
                    result.hasData &&
                    result.connectionState == ConnectionState.done,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _searchField(BuildContext context, AppLocalizations l) {
    final colors = Theme.of(context).colorScheme;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(28),
      borderSide: BorderSide(color: colors.outlineVariant),
    );
    return TextField(
      key: const ValueKey('activities-search'),
      controller: _search,
      textInputAction: TextInputAction.search,
      onChanged: _searchChanged,
      decoration: InputDecoration(
        labelText: l.activitySearch,
        floatingLabelBehavior: FloatingLabelBehavior.never,
        prefixIcon: const Icon(Icons.search, size: 20),
        suffixIcon: _query.isEmpty
            ? null
            : IconButton(
                tooltip: l.activityClearSearch,
                onPressed: () {
                  _search.clear();
                  _searchChanged('');
                },
                icon: const Icon(Icons.clear, size: 20),
              ),
        isDense: true,
        constraints: const BoxConstraints(minHeight: 48),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 10,
        ),
        filled: true,
        fillColor: colors.surfaceContainerLowest,
        border: border,
        enabledBorder: border,
      ),
    );
  }

  List<Widget> _groups(
    BuildContext context,
    AppLocalizations l,
    ActivityCatalogSnapshot catalog,
  ) {
    final query = _query.trim().toLowerCase();
    final byGroup = <int, List<Widget>>{};
    var hasActive = false;
    for (final activity in catalog.activities) {
      final retainedArchived =
          activity.archived &&
          widget.retainedArchivedIds.contains(activity.id) &&
          widget.selection.contains(activity.id);
      if (activity.archived && !retainedArchived) continue;
      hasActive = true;
      final name = activityDisplayName(l, activity);
      if (query.isNotEmpty && !name.toLowerCase().contains(query)) continue;
      final selected = widget.selection.contains(activity.id);
      (byGroup[activity.groupId] ??= []).add(
        _ActivityButton(
          key: ValueKey('activity-${activity.id}'),
          icon: activity.icon,
          name: name,
          selected: selected,
          archived: activity.archived,
          onPressed: widget.saving || widget.saveUnknown
              ? null
              : () => _toggle(activity.id),
        ),
      );
    }
    if (byGroup.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
          child: Semantics(
            liveRegion: true,
            child: Text(
              hasActive ? l.activityNoResults : l.activityEmpty,
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ];
    }

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return [
      for (final group in catalog.groups)
        if (byGroup[group.id] case final buttons?)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLowest,
              border: Border.all(color: colors.outlineVariant),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: 4,
                    bottom: 8,
                  ),
                  child: Semantics(
                    header: true,
                    child: Text(
                      activityGroupDisplayName(l, group),
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                Wrap(spacing: 8, runSpacing: 8, children: buttons),
              ],
            ),
          ),
    ];
  }

  Widget _notice(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              message,
              style: TextStyle(color: colors.onErrorContainer),
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(onPressed: onAction, child: Text(actionLabel)),
        ],
      ),
    );
  }

  Widget _footer(
    BuildContext context,
    AppLocalizations l, {
    required bool ready,
  }) {
    final theme = Theme.of(context);
    final count = widget.selection.length;
    final countWidth = MediaQuery.textScalerOf(context)
        .scale(84)
        .clamp(84.0, 116.0)
        .toDouble();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: countWidth,
            child: Semantics(
              liveRegion: true,
              label: l.activitySelectionCount(count),
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    MaterialLocalizations.of(context).formatDecimal(count),
                    style: theme.textTheme.titleLarge,
                  ),
                  Text(l.activitySelected, style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton(
              key: const ValueKey('activities-save'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 52),
                visualDensity: VisualDensity.standard,
                shape: const StadiumBorder(),
                textStyle: theme.textTheme.titleMedium,
              ),
              onPressed: ready && !widget.saving && !widget.saveUnknown
                  ? () {
                      FocusScope.of(context).unfocus();
                      widget.onSave();
                    }
                  : null,
              child: widget.saving
                  ? SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        semanticsLabel: l.activitySave,
                      ),
                    )
                  : Text(l.activitySave, textAlign: TextAlign.center),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActivityButton extends StatelessWidget {
  const _ActivityButton({
    required this.icon,
    required this.name,
    required this.selected,
    required this.onPressed,
    this.archived = false,
    super.key,
  });

  final ActivityIcon icon;
  final String name;
  final bool selected;
  final bool archived;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final indicatorColor = selected
        ? (onPressed == null ? colors.onSurfaceVariant : colors.primary)
        : colors.outline;
    return Semantics(
      selected: selected,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          visualDensity: VisualDensity.standard,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsetsDirectional.fromSTEB(8, 6, 14, 6),
          foregroundColor: selected
              ? colors.onPrimaryContainer
              : colors.onSurface,
          backgroundColor: selected ? colors.primaryContainer : colors.surface,
          side: BorderSide(
            color: selected ? indicatorColor : colors.outlineVariant,
            width: 2,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected
                    ? indicatorColor
                    : colors.surfaceContainerLowest,
                border: Border.all(color: indicatorColor, width: 2),
              ),
              child: selected
                  ? Icon(
                      Icons.check,
                      size: 14,
                      color: onPressed == null
                          ? colors.surface
                          : colors.onPrimary,
                    )
                  : null,
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 24,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: ActivityGlyph(icon: icon),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(child: Text(name)),
            if (archived) ...[
              const SizedBox(width: 6),
              const ActivityArchivedBadge(),
            ],
          ],
        ),
      ),
    );
  }
}
