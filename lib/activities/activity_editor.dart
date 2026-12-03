// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'activity.dart';
import 'activity_catalog.dart';
import 'activity_presentation.dart';

/// Variant B wizard: create or edit one activity.
///
/// Returns the created/updated activity id, or null when cancelled. On cancel
/// nothing is written; on save every write happens here in one editor session.
Future<int?> openActivityEditor(
  BuildContext context, {
  required ActivityCatalog catalog,
  int? initialGroupId,
  Activity? activity,
}) => Navigator.of(context).push<int>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (context) => _ActivityEditorPage(
      catalog: catalog,
      initialGroupId: initialGroupId,
      activity: activity,
    ),
  ),
);

/// Group-name dialog used to create or rename a group.
///
/// Returns the new name, or null when cancelled. Nothing is written to the
/// catalog here; the caller persists it.
Future<String?> openActivityGroupNameEditor(
  BuildContext context, {
  required ActivityCatalog catalog,
  ActivityGroup? group,
}) async {
  final groups = (await catalog.readCatalog()).groups;
  if (!context.mounted) return null;
  return showDialog<String>(
    context: context,
    builder: (context) =>
        _ActivityGroupNameDialog(groups: groups, group: group),
  );
}

class _ActivityEditorPage extends StatefulWidget {
  const _ActivityEditorPage({
    required this.catalog,
    this.initialGroupId,
    this.activity,
  });

  final ActivityCatalog catalog;
  final int? initialGroupId;
  final Activity? activity;

  @override
  State<_ActivityEditorPage> createState() => _ActivityEditorPageState();
}

class _ActivityEditorPageState extends State<_ActivityEditorPage> {
  static const _newGroupValue = '__new';
  static const _totalSteps = 3;

  final _name = TextEditingController();
  final _iconSearch = TextEditingController();
  final _emoji = TextEditingController();
  late Future<ActivityCatalogSnapshot> _catalog;
  var _prefilled = false;
  var _step = 1;
  var _saving = false;
  var _nameError = '';
  var _groupError = '';
  var _iconError = '';
  var _newGroupMode = false;
  String? _newGroupName;
  int? _groupId;
  int? _createdGroupId;
  var _builtinKey = activityBuiltinIconKeys.first;
  var _emojiValue = '';

  Activity? get _edited => widget.activity;

  @override
  void initState() {
    super.initState();
    _catalog = Future.sync(widget.catalog.readCatalog);
    _groupId = widget.initialGroupId ?? widget.activity?.groupId;
    final activity = widget.activity;
    if (activity != null) {
      if (activity.icon.kind == activityEmojiIconKind) {
        _emojiValue = activity.icon.value;
      } else if (activityBuiltinIconKeys.contains(activity.icon.value)) {
        _builtinKey = activity.icon.value;
      }
    }
  }

  /// Группа, которая выделена в мастере: явный выбор, иначе первая.
  ///
  /// Не даёт плитке «Новая группа…» быть выделенной без реального выбора:
  /// повторный тап по уже отмеченной радио-плитке не вызывает onChanged.
  int? _effectiveGroupId(List<ActivityGroup> groups) {
    if (_newGroupMode || groups.isEmpty) return null;
    final id = _groupId;
    if (id != null && groups.any((group) => group.id == id)) return id;
    return groups.first.id;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prefilled) return;
    _prefilled = true;
    final activity = widget.activity;
    if (activity != null) {
      _name.text = activityDisplayName(AppLocalizations.of(context)!, activity);
      if (_emojiValue.isNotEmpty) _emoji.text = _emojiValue;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _iconSearch.dispose();
    _emoji.dispose();
    super.dispose();
  }

  void _retry() => setState(() {
    _catalog = Future.sync(widget.catalog.readCatalog);
  });

  void _back() {
    if (_step == 1) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _step -= 1;
      _nameError = '';
      _groupError = '';
      _iconError = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return PopScope(
      canPop: _step == 1 && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _saving) return;
        _back();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: _back),
          title: Text(
            _edited == null
                ? l.activityEditorNewTitle
                : l.activityEditorEditTitle,
          ),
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
            builder: (context, result) {
              return Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                      children: [
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            l.activityEditorStep(_step),
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                        const SizedBox(height: 12),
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
                        else if (_step == 1)
                          _nameStep(context)
                        else if (_step == 2)
                          _groupStep(context, result.requireData)
                        else
                          _iconStep(context),
                      ],
                    ),
                  ),
                  _footer(context, result.data),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _heading(BuildContext context, String title, String hint) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: theme.textTheme.titleMedium),
          ),
          const SizedBox(height: 2),
          Text(
            hint,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _nameStep(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading(
          context,
          AppLocalizations.of(context)!.activityEditorNameLabel,
          AppLocalizations.of(context)!.activityEditorNameHint,
        ),
        TextField(
          key: const ValueKey('activity-editor-name'),
          controller: _name,
          autofocus: true,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            errorText: _nameError.isEmpty ? null : _nameError,
            constraints: const BoxConstraints(minHeight: 48),
          ),
          onChanged: (_) => setState(() => _nameError = ''),
        ),
      ],
    );
  }

  Widget _groupStep(BuildContext context, ActivityCatalogSnapshot snapshot) {
    final l = AppLocalizations.of(context)!;
    final groups = snapshot.groups;
    final newMode = _newGroupMode || groups.isEmpty;
    final selectedId = _effectiveGroupId(groups);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading(
          context,
          l.activityEditorGroupLabel,
          l.activityEditorGroupHint,
        ),
        RadioGroup<String>(
          groupValue: newMode || selectedId == null
              ? _newGroupValue
              : 'g$selectedId',
          onChanged: (value) {
            if (_saving || value == null) return;
            if (value == _newGroupValue) {
              _pickNewGroupName(l);
              return;
            }
            setState(() {
              _createdGroupId = null;
              _groupId = int.tryParse(value.substring(1));
              _newGroupMode = false;
              _groupError = '';
            });
          },
          child: Column(
            children: [
              for (final group in groups)
                RadioListTile<String>(
                  key: ValueKey('activity-editor-group-${group.id}'),
                  value: 'g${group.id}',
                  title: Text(activityGroupDisplayName(l, group)),
                ),
              RadioListTile<String>(
                key: const ValueKey('activity-editor-new-group'),
                value: _newGroupValue,
                title: Text(l.activityEditorNewGroup),
                subtitle: newMode && _newGroupName != null
                    ? Text(_newGroupName!)
                    : null,
              ),
            ],
          ),
        ),
        if (_groupError.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _groupError,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    );
  }

  Future<void> _pickNewGroupName(AppLocalizations l) async {
    setState(() {
      _newGroupMode = true;
      _groupError = '';
    });
    String? name;
    try {
      name = await openActivityGroupNameEditor(
        context,
        catalog: widget.catalog,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.activityEditorWriteError)));
      }
    }
    if (!mounted) return;
    setState(() {
      if (name != null) {
        _newGroupName = name;
        _createdGroupId = null;
      } else if (_newGroupName == null) {
        _newGroupMode = false;
      }
    });
  }

  Widget _iconStep(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final query = _iconSearch.text.trim().toLowerCase();
    final keys = [
      for (final key in activityBuiltinIconKeys)
        if (query.isEmpty ||
            activityBuiltinDisplayName(l, key).toLowerCase().contains(query))
          key,
    ];
    final emojiActive = _emojiValue.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading(context, l.activityEditorIconLabel, l.activityEditorIconHint),
        TextField(
          key: const ValueKey('activity-editor-icon-search'),
          controller: _iconSearch,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            labelText: l.activityEditorIconSearch,
            floatingLabelBehavior: FloatingLabelBehavior.never,
            prefixIcon: const Icon(Icons.search, size: 20),
            isDense: true,
            constraints: const BoxConstraints(minHeight: 48),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 10,
            ),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        if (keys.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(
                l.activityEditorIconSearchEmpty,
                textAlign: TextAlign.center,
              ),
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final key in keys)
                Semantics(
                  selected: !emojiActive && key == _builtinKey,
                  child: IconButton(
                    key: ValueKey('activity-editor-builtin-$key'),
                    tooltip: activityBuiltinDisplayName(l, key),
                    iconSize: 28,
                    style: IconButton.styleFrom(
                      backgroundColor: !emojiActive && key == _builtinKey
                          ? colors.primaryContainer
                          : null,
                      foregroundColor: !emojiActive && key == _builtinKey
                          ? colors.onPrimaryContainer
                          : null,
                    ),
                    onPressed: () => setState(() {
                      _builtinKey = key;
                      _emojiValue = '';
                      _emoji.clear();
                      _iconError = '';
                    }),
                    icon: ActivityGlyph(
                      icon: ActivityIcon(activityBuiltinIconKind, key),
                      size: 28,
                    ),
                  ),
                ),
            ],
          ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('activity-editor-emoji'),
          controller: _emoji,
          decoration: InputDecoration(
            labelText: l.activityEditorEmojiLabel,
            hintText: l.activityEditorEmojiHint,
            errorText: _iconError.isEmpty ? null : _iconError,
            constraints: const BoxConstraints(minHeight: 48),
          ),
          onChanged: _emojiChanged,
        ),
      ],
    );
  }

  void _emojiChanged(String value) {
    final l = AppLocalizations.of(context)!;
    final raw = value.trim();
    if (raw.isEmpty) {
      setState(() {
        _emojiValue = '';
        _iconError = '';
      });
      return;
    }
    final cluster = value.characters.first;
    if (isValidActivityEmoji(cluster)) {
      setState(() {
        _emojiValue = cluster;
        _iconError = '';
      });
      if (value != cluster) {
        _emoji.value = TextEditingValue(
          text: cluster,
          selection: TextSelection.collapsed(offset: cluster.length),
        );
      }
    } else {
      setState(() {
        _emojiValue = '';
        _iconError = l.activityEditorEmojiInvalid;
      });
    }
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

  Widget _footer(BuildContext context, ActivityCatalogSnapshot? snapshot) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final last = _step == _totalSteps;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Row(
        children: [
          TextButton(
            style: TextButton.styleFrom(visualDensity: VisualDensity.standard),
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: Text(l.activityEditorCancel),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton(
              key: ValueKey(
                last ? 'activity-editor-save' : 'activity-editor-next',
              ),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 52),
                visualDensity: VisualDensity.standard,
                shape: const StadiumBorder(),
                textStyle: theme.textTheme.titleMedium,
              ),
              onPressed: (snapshot != null && !_saving)
                  ? () {
                      FocusScope.of(context).unfocus();
                      _advance(snapshot);
                    }
                  : null,
              child: _saving
                  ? SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        semanticsLabel: l.activityEditorSave,
                      ),
                    )
                  : Text(
                      last ? l.activityEditorSave : l.activityEditorNext,
                      textAlign: TextAlign.center,
                    ),
            ),
          ),
        ],
      ),
    );
  }

  void _advance(ActivityCatalogSnapshot snapshot) {
    final l = AppLocalizations.of(context)!;
    if (_step == 1) {
      final name = _name.text.trim();
      if (!isValidActivityName(name)) {
        setState(() => _nameError = l.activityEditorNameRequired);
        return;
      }
      final wanted = name.toLowerCase();
      final taken = snapshot.activities.any(
        (activity) =>
            activity.id != _edited?.id &&
            activityDisplayName(l, activity).toLowerCase() == wanted,
      );
      if (taken) {
        setState(() => _nameError = l.activityEditorNameTaken);
        return;
      }
      setState(() {
        _step = 2;
        _nameError = '';
      });
      return;
    }
    if (_step == 2) {
      if (_newGroupMode || snapshot.groups.isEmpty) {
        final groupName = (_newGroupName ?? '').trim();
        if (!isValidActivityName(groupName)) {
          setState(() => _groupError = l.activityEditorGroupNameRequired);
          return;
        }
        final wanted = groupName.toLowerCase();
        final taken = snapshot.groups.any(
          (group) => activityGroupDisplayName(l, group).toLowerCase() == wanted,
        );
        if (taken) {
          setState(() => _groupError = l.activityEditorGroupNameTaken);
          return;
        }
        _newGroupName = groupName;
      } else if (_effectiveGroupId(snapshot.groups) == null) {
        setState(() => _groupError = l.activityEditorGroupRequired);
        return;
      }
      setState(() {
        _step = 3;
        _groupError = '';
      });
      return;
    }
    _save(snapshot);
  }

  Future<void> _save(ActivityCatalogSnapshot snapshot) async {
    final l = AppLocalizations.of(context)!;
    FocusScope.of(context).unfocus();
    if (_emoji.text.trim().isNotEmpty && _emojiValue.isEmpty) {
      setState(() => _iconError = l.activityEditorEmojiInvalid);
      return;
    }
    final newMode = _newGroupMode || snapshot.groups.isEmpty;
    final createdGroupId = _createdGroupId;
    var groupId = createdGroupId ?? _effectiveGroupId(snapshot.groups);
    if (newMode && createdGroupId == null) {
      final groupName = (_newGroupName ?? '').trim();
      if (!isValidActivityName(groupName)) {
        setState(() => _groupError = l.activityEditorGroupNameRequired);
        return;
      }
    } else if (createdGroupId == null &&
        (groupId == null ||
            !snapshot.groups.any((group) => group.id == groupId))) {
      setState(() => _groupError = l.activityEditorGroupRequired);
      return;
    }
    setState(() => _saving = true);
    try {
      if (newMode && createdGroupId == null) {
        groupId = await widget.catalog.createGroup(_newGroupName!.trim());
        _createdGroupId = groupId;
      }
      final name = _name.text.trim();
      final icon = _emojiValue.isEmpty
          ? ActivityIcon(activityBuiltinIconKind, _builtinKey)
          : ActivityIcon(activityEmojiIconKind, _emojiValue);
      final edited = _edited;
      if (edited == null) {
        final created = await widget.catalog.createActivity(
          groupId: groupId!,
          name: name,
          icon: icon,
        );
        if (mounted) Navigator.of(context).pop(created);
      } else {
        await widget.catalog.updateActivity(
          edited.id,
          name: name,
          icon: icon,
          groupId: groupId != edited.groupId ? groupId : null,
        );
        if (mounted) Navigator.of(context).pop(edited.id);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.activityEditorWriteError)));
      }
    }
  }
}

class _ActivityGroupNameDialog extends StatefulWidget {
  const _ActivityGroupNameDialog({required this.groups, this.group});

  final List<ActivityGroup> groups;
  final ActivityGroup? group;

  @override
  State<_ActivityGroupNameDialog> createState() =>
      _ActivityGroupNameDialogState();
}

class _ActivityGroupNameDialogState extends State<_ActivityGroupNameDialog> {
  final _name = TextEditingController();
  var _error = '';

  @override
  void initState() {
    super.initState();
    _name.text = widget.group?.name ?? '';
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save(AppLocalizations l) {
    final name = _name.text.trim();
    if (!isValidActivityName(name)) {
      setState(() => _error = l.activityEditorGroupNameRequired);
      return;
    }
    final wanted = name.toLowerCase();
    final taken = widget.groups
        .where((group) => group.id != widget.group?.id)
        .any(
          (group) => activityGroupDisplayName(l, group).toLowerCase() == wanted,
        );
    if (taken) {
      setState(() => _error = l.activityEditorGroupNameTaken);
      return;
    }
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(
        widget.group == null
            ? l.activityEditorGroupNewTitle
            : l.activityEditorGroupRenameTitle,
      ),
      content: TextField(
        key: const ValueKey('activity-group-name'),
        controller: _name,
        autofocus: true,
        decoration: InputDecoration(
          labelText: l.activityEditorGroupNameLabel,
          errorText: _error.isEmpty ? null : _error,
          constraints: const BoxConstraints(minHeight: 48),
        ),
        onSubmitted: (_) => _save(l),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.activityEditorCancel),
        ),
        FilledButton(
          key: const ValueKey('activity-group-save'),
          onPressed: () => _save(l),
          child: Text(l.activityEditorSave),
        ),
      ],
    );
  }
}
