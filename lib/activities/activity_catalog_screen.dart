// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'activity.dart';
import 'activity_catalog.dart';
import 'activity_editor.dart';
import 'activity_presentation.dart';

/// Variant B screen M: manage groups, activities and the archive.
///
/// Pops with `true` when anything in the catalog was changed, so the caller
/// can refresh its data; pops with `false` otherwise.
class ActivityCatalogScreen extends StatefulWidget {
  const ActivityCatalogScreen({required this.catalog, super.key});

  final ActivityCatalog catalog;

  @override
  State<ActivityCatalogScreen> createState() => _ActivityCatalogScreenState();
}

class _ActivityCatalogScreenState extends State<ActivityCatalogScreen> {
  late Future<ActivityCatalogSnapshot> _catalog;
  int? _openId;
  bool _changed = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _catalog = _read();
  }

  Future<ActivityCatalogSnapshot> _read() =>
      Future.sync(widget.catalog.readCatalog);

  void _retry() => setState(() {
    _catalog = _read();
  });

  /// Runs one catalog write, then reloads the snapshot.
  ///
  /// Write failures show a localized explanation; nothing is logged.
  Future<void> _mutate(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _changed = true;
        _openId = null;
        _catalog = _read();
      });
    } on ActivityCatalogException catch (error) {
      if (!mounted) return;
      final l = AppLocalizations.of(context)!;
      setState(() => _busy = false);
      _snack(switch (error.code) {
        'activity_in_use' => l.catalogWriteErrorActivityInUse,
        'group_not_empty' => l.catalogWriteErrorGroupNotEmpty,
        _ => l.catalogWriteError,
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(AppLocalizations.of(context)!.catalogWriteError);
    }
  }

  void _snack(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  Future<bool> _confirm({
    required String title,
    required String text,
    required String confirmLabel,
    bool destructive = false,
  }) async {
    final l = AppLocalizations.of(context)!;
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l.cancel),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  )
                : null,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _info({required String title, required String text}) async {
    final l = AppLocalizations.of(context)!;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l.catalogUnderstood),
          ),
        ],
      ),
    );
  }

  void _moveGroup(ActivityGroup group, int offset) =>
      _mutate(() => widget.catalog.moveGroup(group.id, offset));

  void _moveActivity(Activity activity, int offset) =>
      _mutate(() => widget.catalog.moveActivity(activity.id, offset));

  Future<void> _renameGroup(AppLocalizations l, ActivityGroup group) async {
    final name = await openActivityGroupNameEditor(
      context,
      catalog: widget.catalog,
      group: group,
    );
    if (name == null || !mounted) return;
    _mutate(() => widget.catalog.renameGroup(group.id, name));
  }

  Future<void> _deleteGroup(
    AppLocalizations l,
    ActivityCatalogSnapshot snapshot,
    ActivityGroup group,
  ) async {
    final active = snapshot.activities
        .where((a) => !a.archived && a.groupId == group.id)
        .length;
    final archived = snapshot.activities
        .where((a) => a.archived && a.groupId == group.id)
        .length;
    if (active + archived > 0) {
      await _info(
        title: l.catalogGroupNotEmptyTitle(activityGroupDisplayName(l, group)),
        text: l.catalogGroupNotEmptyText(active, archived),
      );
      return;
    }
    final confirmed = await _confirm(
      title: l.catalogDeleteGroupTitle(activityGroupDisplayName(l, group)),
      text: l.catalogDeleteGroupText,
      confirmLabel: l.catalogDeleteTooltip,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    _mutate(() => widget.catalog.deleteGroup(group.id));
  }

  Future<void> _editActivity(Activity activity) async {
    final id = await openActivityEditor(
      context,
      catalog: widget.catalog,
      activity: activity,
    );
    if (id == null || !mounted) return;
    setState(() {
      _changed = true;
      _openId = null;
      _catalog = _read();
    });
  }

  Future<void> _createActivity({int? initialGroupId}) async {
    final id = await openActivityEditor(
      context,
      catalog: widget.catalog,
      initialGroupId: initialGroupId,
    );
    if (id == null || !mounted) return;
    setState(() {
      _changed = true;
      _catalog = _read();
    });
  }

  Future<void> _archiveActivity(AppLocalizations l, Activity activity) async {
    final confirmed = await _confirm(
      title: l.catalogArchiveTitle(activityDisplayName(l, activity)),
      text: l.catalogArchiveText,
      confirmLabel: l.catalogArchiveTooltip,
    );
    if (!confirmed || !mounted) return;
    _mutate(() => widget.catalog.setArchived(activity.id, archived: true));
  }

  Future<void> _deleteActivity(
    AppLocalizations l,
    bool used,
    Activity activity,
  ) async {
    final name = activityDisplayName(l, activity);
    if (used) {
      await _info(
        title: l.catalogDeleteUsedTitle(name),
        text: l.catalogDeleteUsedText,
      );
      return;
    }
    final confirmed = await _confirm(
      title: l.catalogDeleteTitle(name),
      text: l.catalogDeleteUnusedText,
      confirmLabel: l.catalogDeleteTooltip,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    _mutate(() => widget.catalog.deleteActivity(activity.id));
  }

  void _restoreActivity(Activity activity) =>
      _mutate(() => widget.catalog.setArchived(activity.id, archived: false));

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: DefaultTabController(
        length: 2,
        child: FutureBuilder<ActivityCatalogSnapshot>(
          future: _catalog,
          builder: (context, result) {
            final archiveCount = result.hasData
                ? result.data!.activities.where((a) => a.archived).length
                : 0;
            return Scaffold(
              appBar: AppBar(
                title: Text(l.catalogTitle),
                toolbarHeight: 60,
                titleSpacing: 0,
                titleTextStyle: theme.textTheme.titleLarge?.copyWith(
                  color: theme.colorScheme.onSurface,
                  fontWeight: FontWeight.w500,
                ),
                bottom: TabBar(
                  tabs: [
                    Tab(text: l.catalogActiveTab),
                    Tab(text: l.catalogArchiveTab(archiveCount)),
                  ],
                ),
              ),
              body: SafeArea(
                top: false,
                child: FutureBuilder<ActivityCatalogSnapshot>(
                  future: _catalog,
                  builder: (context, result) {
                    if (result.connectionState != ConnectionState.done) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (result.hasError) {
                      return Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(l.activityReadError),
                            TextButton(onPressed: _retry, child: Text(l.retry)),
                          ],
                        ),
                      );
                    }
                    final snapshot = result.requireData;
                    return TabBarView(
                      children: [
                        _activeTab(l, snapshot),
                        _archiveTab(l, snapshot),
                      ],
                    );
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _activeTab(AppLocalizations l, ActivityCatalogSnapshot snapshot) {
    final activeByGroup = <int, List<Activity>>{};
    for (final activity in snapshot.activities) {
      if (activity.archived) continue;
      (activeByGroup[activity.groupId] ??= []).add(activity);
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: OutlinedButton(
            key: const ValueKey('catalog-new-activity'),
            onPressed: _busy ? null : () => _createActivity(),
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
        ),
        for (var i = 0; i < snapshot.groups.length; i++)
          _groupCard(l, snapshot, snapshot.groups[i], i, activeByGroup),
      ],
    );
  }

  Widget _groupCard(
    AppLocalizations l,
    ActivityCatalogSnapshot snapshot,
    ActivityGroup group,
    int index,
    Map<int, List<Activity>> activeByGroup,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final activities = activeByGroup[group.id] ?? const <Activity>[];
    final groupCount = snapshot.groups.length;
    return Container(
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
            padding: const EdgeInsetsDirectional.only(start: 4, bottom: 4),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      '${activityGroupDisplayName(l, group)} · '
                      '${activities.length}',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                _iconButton(
                  key: ValueKey('catalog-group-up-${group.id}'),
                  tooltip: l.catalogMoveUp,
                  icon: Icons.keyboard_arrow_up,
                  onPressed: index == 0 ? null : () => _moveGroup(group, -1),
                ),
                _iconButton(
                  key: ValueKey('catalog-group-down-${group.id}'),
                  tooltip: l.catalogMoveDown,
                  icon: Icons.keyboard_arrow_down,
                  onPressed: index == groupCount - 1
                      ? null
                      : () => _moveGroup(group, 1),
                ),
                _iconButton(
                  tooltip: l.catalogRenameGroupTooltip,
                  icon: Icons.edit_outlined,
                  onPressed: () => _renameGroup(l, group),
                ),
                _iconButton(
                  key: ValueKey('catalog-group-delete-${group.id}'),
                  tooltip: l.catalogDeleteGroupTooltip,
                  icon: Icons.delete_outline,
                  onPressed: () => _deleteGroup(l, snapshot, group),
                ),
              ],
            ),
          ),
          if (activities.isEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 4, top: 4),
              child: Text(
                l.catalogGroupEmpty,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            )
          else
            for (var i = 0; i < activities.length; i++)
              _activityItem(l, snapshot, activities, i, activities[i]),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 4, top: 4),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                key: ValueKey('catalog-group-add-${group.id}'),
                onPressed: _busy
                    ? null
                    : () => _createActivity(initialGroupId: group.id),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.standard,
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                ),
                icon: const Icon(Icons.add, size: 18),
                label: Text(l.catalogAdd),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _iconButton({
    Key? key,
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
  }) {
    return IconButton(
      key: key,
      style: IconButton.styleFrom(
        minimumSize: const Size.square(48),
        tapTargetSize: MaterialTapTargetSize.padded,
        visualDensity: VisualDensity.standard,
      ),
      tooltip: tooltip,
      onPressed: _busy ? null : onPressed,
      icon: Icon(icon, size: 24),
    );
  }

  Widget _activityItem(
    AppLocalizations l,
    ActivityCatalogSnapshot snapshot,
    List<Activity> siblings,
    int index,
    Activity activity,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final used = snapshot.usedIds.contains(activity.id);
    final open = _openId == activity.id;
    return Column(
      key: ValueKey('catalog-activity-${activity.id}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Material(
          color: colors.surfaceContainerLowest,
          shape: const StadiumBorder(),
          child: InkWell(
            key: ValueKey('catalog-activity-row-${activity.id}'),
            onTap: _busy
                ? null
                : () => setState(() => _openId = open ? null : activity.id),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
              child: Row(
                children: [
                  SizedBox(
                    width: 24,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: ActivityGlyph(icon: activity.icon),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      activityDisplayName(l, activity),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _badge(used ? l.catalogUsed : l.catalogUnused, on: used),
                  const SizedBox(width: 4),
                  Icon(
                    open ? Icons.expand_less : Icons.expand_more,
                    size: 20,
                    color: colors.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (open)
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: 36,
              top: 4,
              bottom: 8,
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _panelAction(
                  key: ValueKey('catalog-activity-up-${activity.id}'),
                  icon: Icons.keyboard_arrow_up,
                  label: l.catalogMoveUp,
                  onPressed: index == 0
                      ? null
                      : () => _moveActivity(activity, -1),
                ),
                _panelAction(
                  key: ValueKey('catalog-activity-down-${activity.id}'),
                  icon: Icons.keyboard_arrow_down,
                  label: l.catalogMoveDown,
                  onPressed: index == siblings.length - 1
                      ? null
                      : () => _moveActivity(activity, 1),
                ),
                _panelAction(
                  icon: Icons.edit_outlined,
                  label: l.catalogRenameTooltip,
                  onPressed: () => _editActivity(activity),
                ),
                _panelAction(
                  icon: Icons.mood_outlined,
                  label: l.catalogChangeIconTooltip,
                  onPressed: () => _editActivity(activity),
                ),
                _panelAction(
                  icon: Icons.swap_horiz,
                  label: l.catalogMoveTooltip,
                  onPressed: () => _editActivity(activity),
                ),
                _panelAction(
                  icon: Icons.archive_outlined,
                  label: l.catalogArchiveTooltip,
                  onPressed: () => _archiveActivity(l, activity),
                ),
                _panelAction(
                  icon: used ? Icons.lock_outline : Icons.delete_outline,
                  label: l.catalogDeleteTooltip,
                  destructive: !used,
                  onPressed: () => _deleteActivity(l, used, activity),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _badge(String label, {required bool on}) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: on ? colors.primaryContainer : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: on ? colors.onPrimaryContainer : colors.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _panelAction({
    Key? key,
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
    bool destructive = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      height: 48,
      child: OutlinedButton.icon(
        key: key,
        onPressed: _busy ? null : onPressed,
        style: OutlinedButton.styleFrom(
          visualDensity: VisualDensity.standard,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 16, 6),
          foregroundColor: destructive ? colors.error : null,
        ),
        icon: Icon(icon, size: 18),
        label: Text(label),
      ),
    );
  }

  Widget _archiveTab(AppLocalizations l, ActivityCatalogSnapshot snapshot) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final archived = snapshot.activities.where((a) => a.archived).toList();
    if (archived.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Semantics(
            liveRegion: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l.catalogArchiveEmptyTitle,
                  style: theme.textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  l.catalogArchiveEmptyText,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      );
    }
    final groupNames = <int, String>{
      for (final group in snapshot.groups)
        group.id: activityGroupDisplayName(l, group),
    };
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 4, bottom: 12),
          child: Text(
            l.catalogArchiveHint,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLowest,
            border: Border.all(color: colors.outlineVariant),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final activity in archived)
                _archiveRow(l, snapshot, activity, groupNames),
            ],
          ),
        ),
      ],
    );
  }

  Widget _archiveRow(
    AppLocalizations l,
    ActivityCatalogSnapshot snapshot,
    Activity activity,
    Map<int, String> groupNames,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final used = snapshot.usedIds.contains(activity.id);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(4, 12, 4, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 24,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: ActivityGlyph(icon: activity.icon),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  activityDisplayName(l, activity),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge,
                ),
              ),
              if (used) ...[
                const SizedBox(width: 8),
                _badge(l.catalogInEntry, on: true),
              ],
            ],
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 36, top: 2),
            child: Text(
              '${l.catalogGroupLabel}: ${groupNames[activity.groupId] ?? '—'}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: _panelAction(
              key: ValueKey('catalog-restore-${activity.id}'),
              icon: Icons.restore,
              label: l.catalogRestoreTooltip,
              onPressed: () => _restoreActivity(activity),
            ),
          ),
        ],
      ),
    );
  }
}
