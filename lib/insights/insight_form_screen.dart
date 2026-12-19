import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../entries/entry.dart';
import '../entries/entry_repository.dart';
import '../l10n/app_localizations.dart';
import '../scales/diary_scale.dart';
import 'conditions_editor.dart';
import 'insight_repository.dart';
import 'insight_ui.dart';

class InsightFormDraft {
  const InsightFormDraft({
    this.text = '',
    this.conditions = const [],
    this.entryId,
  });

  final String text;
  final List<InsightCondition> conditions;
  final int? entryId;
}

/// Opens the new-thought form and returns the saved thought, or null when the
/// user cancels/discards it. Root navigation can call this from any tab.
Future<SavedInsight?> openNewInsight(
  BuildContext context, {
  required InsightStore store,
  required EntryStore entries,
  InsightFormDraft? initialDraft,
}) {
  return Navigator.of(context).push<SavedInsight>(
    MaterialPageRoute(
      builder: (_) => InsightFormScreen(
        store: store,
        entries: entries,
        initialDraft: initialDraft,
      ),
    ),
  );
}

class InsightFormScreen extends StatefulWidget {
  const InsightFormScreen({
    super.key,
    required this.store,
    required this.entries,
    this.original,
    this.initialDraft,
  });

  final InsightStore store;
  final EntryStore entries;
  final SavedInsight? original;
  final InsightFormDraft? initialDraft;

  @override
  State<InsightFormScreen> createState() => _InsightFormScreenState();
}

class _InsightFormScreenState extends State<InsightFormScreen> {
  late final TextEditingController _textController;
  late final String _initialText;
  late List<InsightCondition> _conditions;
  late final List<InsightCondition> _initialConditions;
  int? _entryId;
  int? _initialEntryId;
  List<DiaryScale> _scales = const [];
  bool _busy = false;
  bool _failed = false;
  bool _invalidText = false;
  bool _allowPop = false;

  @override
  void initState() {
    super.initState();
    final original = widget.original;
    final draft = widget.initialDraft;
    final initialText = original != null
        ? insightEffectiveText(original)
        : draft?.text ?? '';
    _initialText = initialText;
    _textController = TextEditingController(text: initialText);
    _initialConditions = List<InsightCondition>.of(
      original?.conditions ?? draft?.conditions ?? const [],
    );
    _conditions = List<InsightCondition>.of(_initialConditions);
    _initialEntryId = original != null ? original.entryId : draft?.entryId;
    _entryId = _initialEntryId;
    _loadScales();
  }

  Future<void> _loadScales() async {
    final scales = await loadInsightScales(widget.entries);
    if (mounted) setState(() => _scales = scales);
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  bool get _dirty =>
      _textController.text != _initialText ||
      !listEquals(_conditions, _initialConditions) ||
      _entryId != _initialEntryId;

  Future<void> _back() async {
    if (_busy) return;
    if (!_dirty) {
      _leave();
      return;
    }
    final l = AppLocalizations.of(context)!;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          widget.original == null
              ? l.libraryDiscardNewTitle
              : l.libraryDiscardEditTitle,
        ),
        content: Text(
          widget.original == null
              ? l.libraryDiscardNewText
              : l.libraryDiscardEditText,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.keepEditing),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              widget.original == null ? l.discard : l.libraryExitWithoutSaving,
            ),
          ),
        ],
      ),
    );
    if (discard == true && mounted) _leave();
  }

  void _leave([SavedInsight? saved]) {
    if (!mounted) return;
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop(saved);
    });
  }

  Future<void> _openConditions() async {
    if (_busy) return;
    if (_scales.isEmpty) await _loadScales();
    if (!mounted) return;
    final result = await Navigator.of(context).push<List<InsightCondition>>(
      MaterialPageRoute(
        builder: (_) => ConditionsEditor(
          initialConditions: List<InsightCondition>.of(_conditions),
          scales: _scales,
          readEntries: () => loadAllInsightEntries(widget.entries),
          previewText: _textController.text,
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() => _conditions = List<InsightCondition>.of(result));
    }
  }

  Future<void> _pickEntry() async {
    if (_busy) return;
    final selected = await Navigator.of(context).push<SavedEntry>(
      MaterialPageRoute(
        builder: (_) => _InsightEntryPicker(entries: widget.entries),
      ),
    );
    if (selected != null && mounted) setState(() => _entryId = selected.id);
  }

  Future<void> _save() async {
    if (_busy) return;
    final text = _textController.text;
    if (text.trim().isEmpty) {
      setState(() {
        _invalidText = true;
        _failed = false;
      });
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _failed = false;
      _invalidText = false;
    });
    final draft = InsightDraft(
      text: text,
      conditions: List<InsightCondition>.of(_conditions),
      entryId: _entryId,
    );
    SavedInsight? saved;
    try {
      saved = widget.original == null
          ? await widget.store.createInsight(draft)
          : await widget.store.updateInsight(widget.original!.id, draft);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (saved != null && mounted) {
      final l = AppLocalizations.of(context)!;
      showInsightSnack(
        context,
        widget.original == null ? l.libraryThoughtSaved : l.libraryChangesSaved,
      );
      _leave(saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isEdit = widget.original != null;
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _back();
      },
      child: Scaffold(
        key: const ValueKey('insight-form-screen'),
        appBar: AppBar(
          leading: IconButton(
            key: const ValueKey('insight-back'),
            icon: const Icon(Icons.arrow_back),
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onPressed: _busy ? null : _back,
          ),
          title: Text(isEdit ? l.libraryEditThought : l.libraryNewThought),
        ),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  isEdit ? l.libraryFormIntroEdit : l.libraryFormIntroNew,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const ValueKey('insight-text-field'),
                  controller: _textController,
                  enabled: !_busy,
                  minLines: 7,
                  maxLines: null,
                  keyboardType: TextInputType.multiline,
                  textCapitalization: TextCapitalization.sentences,
                  style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
                  onChanged: (_) {
                    if (_invalidText) setState(() => _invalidText = false);
                  },
                  decoration: InputDecoration(
                    labelText: l.libraryTextLabel,
                    hintText: l.libraryTextHint,
                    alignLabelWithHint: true,
                    errorText: _invalidText ? l.libraryTextRequired : null,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
                if (_failed)
                  Padding(
                    key: const ValueKey('insight-form-error'),
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      l.saveError,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                Card.outlined(
                  margin: EdgeInsets.zero,
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(8),
                              child: Icon(Icons.tune, color: colors.primary),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l.libraryConditionsOptionTitle,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _conditions.isEmpty
                                        ? l.libraryConditionsOptionSubUnassigned
                                        : l.libraryConditionsOptionSubAssigned,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            TextButton(
                              key: const ValueKey('insight-conditions-open'),
                              onPressed: _busy ? null : _openConditions,
                              child: Text(
                                _conditions.isEmpty ? l.librarySetUp : l.edit,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_conditions.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(52, 0, 12, 12),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: InsightConditionChips(
                              conditions: _conditions,
                              scales: _scales,
                            ),
                          ),
                        ),
                      const Divider(height: 1),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: Icon(
                                    Icons.link,
                                    color: colors.primary,
                                  ),
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        l.libraryLinkedEntry,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        l.libraryLinkOptional,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: colors.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                TextButton(
                                  key: const ValueKey('insight-link-choose'),
                                  onPressed: _busy ? null : _pickEntry,
                                  child: Text(
                                    _entryId == null
                                        ? l.libraryChooseEntry
                                        : l.libraryChange,
                                  ),
                                ),
                              ],
                            ),
                            if (_entryId != null)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(40, 0, 8, 4),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: _FormLink(
                                        entries: widget.entries,
                                        entryId: _entryId!,
                                      ),
                                    ),
                                    IconButton(
                                      key: const ValueKey('insight-link-clear'),
                                      tooltip: l.libraryUnlink,
                                      onPressed: _busy
                                          ? null
                                          : () =>
                                                setState(() => _entryId = null),
                                      icon: const Icon(Icons.close),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  key: const ValueKey('insight-form-save'),
                  onPressed: _busy ? null : _save,
                  icon: const Icon(Icons.save_outlined, size: 20),
                  label: Text(isEdit ? l.saveChanges : l.librarySaveThought),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FormLink extends StatelessWidget {
  const _FormLink({required this.entries, required this.entryId});

  final EntryStore entries;
  final int entryId;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    return FutureBuilder<SavedEntry?>(
      key: ValueKey('insight-link-preview-$entryId'),
      future: entries.readById(entryId),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const LinearProgressIndicator();
        }
        if (snapshot.hasError) {
          return Text(
            l.libraryLinkedEntryError,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: colors.error),
          );
        }
        final entry = snapshot.data;
        if (entry == null) {
          return Text(
            l.libraryLinkedEntryMissingTitle,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: colors.onSurfaceVariant),
          );
        }
        return Text(
          insightEntryDateLabel(context, entry),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall,
        );
      },
    );
  }
}

class _InsightEntryPicker extends StatefulWidget {
  const _InsightEntryPicker({required this.entries});

  final EntryStore entries;

  @override
  State<_InsightEntryPicker> createState() => _InsightEntryPickerState();
}

class _InsightEntryPickerState extends State<_InsightEntryPicker> {
  final List<SavedEntry> _items = [];
  bool _loading = false;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final entries = await loadAllInsightEntries(widget.entries);
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(entries);
      });
    } catch (_) {
      if (mounted) setState(() => _error = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Scaffold(
      key: const ValueKey('insight-entry-picker-screen'),
      appBar: AppBar(title: Text(l.libraryLinkEntrySheetTitle)),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Text(
              l.libraryLinkEntrySheetSub,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            for (final entry in _items) ...[
              Card.outlined(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  key: ValueKey('insight-entry-${entry.id}'),
                  onTap: () => Navigator.of(context).pop(entry),
                  title: Text(
                    insightEntryDateLabel(context, entry),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right),
                ),
              ),
            ],
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error)
              Column(
                children: [
                  Text(l.libraryEntriesError),
                  TextButton(onPressed: _load, child: Text(l.retry)),
                ],
              )
            else if (_items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  l.libraryEntriesEmpty,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
