import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../entries/entry.dart';
import '../entries/entry_repository.dart';
import '../entries/state_label_field.dart';
import '../l10n/app_localizations.dart';
import 'insight_repository.dart';

String _category(AppLocalizations l, InsightCategory category) =>
    switch (category) {
      InsightCategory.productivity => l.insightProductivity,
      InsightCategory.coping => l.insightCoping,
      InsightCategory.identity => l.insightIdentityCategory,
      InsightCategory.general => l.insightGeneral,
    };

String _entryLabel(BuildContext context, SavedEntry entry) =>
    '${DateFormat.yMMMd(Localizations.localeOf(context).toString()).format(entry.entry.date)} · ${entry.entry.note ?? '#${entry.id}'}';

class InsightsScreen extends StatefulWidget {
  const InsightsScreen({
    super.key,
    required this.store,
    required this.entries,
    required this.openEntry,
    this.entryChanges,
    this.onChanged,
  });
  final InsightStore store;
  final EntryStore entries;
  final void Function(SavedEntry) openEntry;
  final ValueListenable<int>? entryChanges;
  final VoidCallback? onChanged;
  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  @override
  Widget build(BuildContext context) => _InsightList(
    store: widget.store,
    entries: widget.entries,
    openEntry: widget.openEntry,
    entryChanges: widget.entryChanges,
    onChanged: widget.onChanged,
  );
}

class _InsightList extends StatefulWidget {
  const _InsightList({
    required this.store,
    required this.entries,
    required this.openEntry,
    required this.entryChanges,
    required this.onChanged,
    this.trashed = false,
  });
  final InsightStore store;
  final EntryStore entries;
  final void Function(SavedEntry) openEntry;
  final ValueListenable<int>? entryChanges;
  final VoidCallback? onChanged;
  final bool trashed;
  @override
  State<_InsightList> createState() => _InsightListState();
}

class _InsightListState extends State<_InsightList> {
  List<SavedInsight>? items;
  bool error = false;
  InsightCategory? filter;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      items = null;
      error = false;
    });
    try {
      final result = await widget.store.readInsights(trashed: widget.trashed);
      if (mounted) setState(() => items = result);
    } catch (_) {
      if (mounted) setState(() => error = true);
    }
  }

  Future<void> _open(Widget screen) async {
    final result = await Navigator.of(context)
        .push(MaterialPageRoute<dynamic>(builder: (_) => screen));
    if (mounted) {
      if (result is SavedInsight) widget.onChanged?.call();
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final visible = items
        ?.where((item) => filter == null || item.draft.category == filter)
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.trashed ? l.trash : l.insightsTitle),
        actions: [
          if (!widget.trashed)
            IconButton(
              tooltip: l.trash,
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _open(
                _InsightList(
                  store: widget.store,
                  entries: widget.entries,
                  openEntry: widget.openEntry,
                  entryChanges: widget.entryChanges,
                  onChanged: widget.onChanged,
                  trashed: true,
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: error
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(l.insightReadError),
                    TextButton(onPressed: _load, child: Text(l.retry)),
                  ],
                ),
              )
            : items == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (!widget.trashed) ...[
                    Text(
                      l.insightsSubtitle,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => _open(
                        _InsightForm(
                          store: widget.store,
                          entries: widget.entries,
                        ),
                      ),
                      icon: const Icon(Icons.add),
                      label: Text(l.insightNew),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      ChoiceChip(
                        label: Text(l.insightAll),
                        selected: filter == null,
                        onSelected: (_) => setState(() => filter = null),
                      ),
                      for (final category in InsightCategory.values)
                        ChoiceChip(
                          label: Text(_category(l, category)),
                          selected: filter == category,
                          onSelected: (_) => setState(() => filter = category),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (visible!.isEmpty)
                    Text(
                      items!.isEmpty
                          ? (widget.trashed ? l.trashEmpty : l.insightEmpty)
                          : l.insightFilterEmpty,
                    ),
                  for (final item in visible)
                    Card(
                      child: ListTile(
                        title: Text(
                          item.draft.context,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${_category(l, item.draft.category)}\n${item.draft.advice.first}',
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                        isThreeLine: true,
                        onTap: () => _open(
                          InsightDetail(
                            store: widget.store,
                            entries: widget.entries,
                            openEntry: widget.openEntry,
                            entryChanges: widget.entryChanges,
                            onChanged: widget.onChanged,
                            insight: item,
                            trashed: widget.trashed,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

class InsightDetail extends StatefulWidget {
  const InsightDetail({
    super.key,
    required this.store,
    required this.entries,
    required this.openEntry,
    required this.entryChanges,
    required this.insight,
    required this.trashed,
    this.onChanged,
  });
  final InsightStore store;
  final EntryStore entries;
  final void Function(SavedEntry) openEntry;
  final ValueListenable<int>? entryChanges;
  final VoidCallback? onChanged;
  final SavedInsight insight;
  final bool trashed;
  @override
  State<InsightDetail> createState() => _InsightDetailState();
}

class _InsightDetailState extends State<InsightDetail> {
  late SavedInsight insight = widget.insight;
  bool busy = false;
  late Future<SavedEntry?>? linked = _readLink();
  Future<SavedEntry?>? _readLink() => insight.draft.entryId == null
      ? null
      : widget.entries.readById(insight.draft.entryId!);

  @override
  void initState() {
    super.initState();
    widget.entryChanges?.addListener(_refreshLink);
  }

  void _refreshLink() {
    if (mounted) setState(() => linked = _readLink());
  }

  @override
  void dispose() {
    widget.entryChanges?.removeListener(_refreshLink);
    super.dispose();
  }

  Future<void> _change() async {
    if (busy) return;
    final l = AppLocalizations.of(context)!;
    if (!widget.trashed) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l.insightDeleteTitle),
          content: Text(l.insightDeleteMessage),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l.moveToTrash),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted || busy) return;
    }
    setState(() => busy = true);
    try {
      if (widget.trashed) {
        await widget.store.restoreInsight(insight.id);
      } else {
        await widget.store.trashInsight(insight.id);
      }
      widget.onChanged?.call();
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.insightMutationError)));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _edit() async {
    final result = await Navigator.of(context).push<SavedInsight>(
      MaterialPageRoute(
        builder: (_) => _InsightForm(
          store: widget.store,
          entries: widget.entries,
          original: insight,
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        insight = result;
        linked = _readLink();
      });
      widget.onChanged?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final draft = insight.draft;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.insightsTitle),
        actions: [
          if (!widget.trashed)
            IconButton(
              tooltip: l.edit,
              onPressed: busy ? null : _edit,
              icon: const Icon(Icons.edit_outlined),
            ),
          IconButton(
            tooltip: widget.trashed ? l.restore : l.moveToTrash,
            onPressed: busy ? null : _change,
            icon: Icon(widget.trashed ? Icons.restore : Icons.delete_outline),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              _category(l, draft.category),
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 12),
            Text(
              l.insightContext,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(draft.context),
            const SizedBox(height: 16),
            Text(
              l.insightAdvice,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final advice in draft.advice)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(advice),
              ),
            if (draft.identity != null && draft.identity!.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                l.insightIdentity,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(draft.identity!),
            ],
            if (linked != null) ...[
              const SizedBox(height: 16),
              Text(
                l.insightEntry,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              FutureBuilder<SavedEntry?>(
                future: linked,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const CircularProgressIndicator();
                  }
                  if (snapshot.hasError) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l.insightEntryError),
                        TextButton(
                          onPressed: () => setState(() => linked = _readLink()),
                          child: Text(l.retry),
                        ),
                      ],
                    );
                  }
                  final entry = snapshot.data;
                  if (entry == null) return Text(l.insightEntryUnavailable);
                  return TextButton(
                    onPressed: () => widget.openEntry(entry),
                    child: Text(_entryLabel(context, entry)),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InsightForm extends StatefulWidget {
  const _InsightForm({
    required this.store,
    required this.entries,
    this.original,
  });
  final InsightStore store;
  final EntryStore entries;
  final SavedInsight? original;
  @override
  State<_InsightForm> createState() => _InsightFormState();
}

class _InsightFormState extends State<_InsightForm> {
  final form = GlobalKey<FormState>();
  late final TextEditingController contextField;
  late final TextEditingController identity;
  late final List<TextEditingController> advice;
  late InsightCategory category;
  StateLabel? stateLabel;
  StateLabel? periodLabel;
  int? entryId;
  bool busy = false;
  bool failed = false;
  bool invalid = false;
  bool allowPop = false;

  @override
  void initState() {
    super.initState();
    final draft = widget.original?.draft;
    contextField = TextEditingController(text: draft?.context ?? '');
    identity = TextEditingController(text: draft?.identity ?? '');
    advice = (draft?.advice ?? [''])
        .map((text) => TextEditingController(text: text))
        .toList();
    category = draft?.category ?? InsightCategory.general;
    entryId = draft?.entryId;
    stateLabel = draft?.stateLabel;
    periodLabel = draft?.periodLabel;
  }

  bool get dirty {
    final old = widget.original?.draft;
    final originalAdvice = old?.advice ?? [''];
    return contextField.text != (old?.context ?? '') ||
        identity.text != (old?.identity ?? '') ||
        category != (old?.category ?? InsightCategory.general) ||
        stateLabel != old?.stateLabel ||
        periodLabel != old?.periodLabel ||
        entryId != old?.entryId ||
        advice.length != originalAdvice.length ||
        List.generate(advice.length, (i) => advice[i].text).asMap().entries.any(
          (e) =>
              e.key >= originalAdvice.length ||
              e.value != originalAdvice[e.key],
        );
  }

  @override
  void dispose() {
    contextField.dispose();
    identity.dispose();
    for (final c in advice) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _back() async {
    if (busy) return;
    if (dirty) {
      final l = AppLocalizations.of(context)!;
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l.insightDiscardTitle),
          content: Text(l.discardMessage),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l.keepEditing),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l.discard),
            ),
          ],
        ),
      );
      if (discard != true || !mounted) return;
    }
    setState(() => allowPop = true);
    Navigator.pop(context);
  }

  Future<void> _save() async {
    if (busy) return;
    if (!form.currentState!.validate()) {
      setState(() {
        invalid = true;
        failed = false;
      });
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      failed = false;
      invalid = false;
    });
    final draft = InsightDraft(
      context: contextField.text,
      category: category,
      advice: advice.map((c) => c.text).toList(),
      identity: identity.text.isEmpty ? null : identity.text,
      entryId: entryId,
      stateLabel: stateLabel,
      periodLabel: periodLabel,
    );
    try {
      final saved = widget.original == null
          ? await widget.store.createInsight(draft)
          : await widget.store.updateInsight(widget.original!.id, draft);
      if (mounted) {
        setState(() => allowPop = true);
        Navigator.pop(context, saved);
      }
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    String? requiredText(String? value) =>
        value == null || value.trim().isEmpty ? l.insightRequired : null;
    return PopScope(
      canPop: allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.original == null ? l.insightNew : l.insightEdit),
        ),
        body: SafeArea(
          child: AbsorbPointer(
            absorbing: busy,
            child: Form(
              key: form,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    MergeSemantics(
                      child: Semantics(
                        label: l.insightContext,
                        child: TextFormField(
                          controller: contextField,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: InputDecoration(
                            labelText: l.insightContext,
                          ),
                          maxLines: null,
                          validator: requiredText,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<InsightCategory>(
                      initialValue: category,
                      decoration: InputDecoration(labelText: l.insightCategory),
                      isExpanded: true,
                      items: [
                        for (final value in InsightCategory.values)
                          DropdownMenuItem(
                            value: value,
                            child: Text(_category(l, value)),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => category = value);
                      },
                    ),
                    const SizedBox(height: 16),
                    StateLabelField(
                      label: l.insightEntryStateLabel,
                      value: stateLabel,
                      onChanged: (value) => setState(() => stateLabel = value),
                    ),
                    const SizedBox(height: 16),
                    StateLabelField(
                      label: l.insightPeriodLabel,
                      value: periodLabel,
                      onChanged: (value) => setState(() => periodLabel = value),
                    ),
                    const SizedBox(height: 16),
                    for (var i = 0; i < advice.length; i++)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: MergeSemantics(
                              child: Semantics(
                                label: '${l.insightAdvice} ${i + 1}',
                                child: TextFormField(
                                  key: ObjectKey(advice[i]),
                                  controller: advice[i],
                                  textCapitalization:
                                      TextCapitalization.sentences,
                                  decoration: InputDecoration(
                                    labelText: '${l.insightAdvice} ${i + 1}',
                                  ),
                                  maxLines: null,
                                  validator: requiredText,
                                ),
                              ),
                            ),
                          ),
                          if (advice.length > 1)
                            IconButton(
                              tooltip: l.insightRemoveAdvice,
                              onPressed: () {
                                final removed = advice.removeAt(i);
                                setState(() {});
                                WidgetsBinding.instance.addPostFrameCallback(
                                  (_) => removed.dispose(),
                                );
                              },
                              icon: const Icon(Icons.remove_circle_outline),
                            ),
                        ],
                      ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () =>
                            setState(() => advice.add(TextEditingController())),
                        icon: const Icon(Icons.add),
                        label: Text(l.insightAddAdvice),
                      ),
                    ),
                    MergeSemantics(
                      child: Semantics(
                        label: l.insightIdentity,
                        child: TextFormField(
                          controller: identity,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: InputDecoration(
                            labelText: l.insightIdentity,
                          ),
                          maxLines: null,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(l.insightEntry),
                    if (entryId != null)
                      _FormLink(entries: widget.entries, entryId: entryId!),
                    Wrap(
                      spacing: 8,
                      children: [
                        TextButton(
                          onPressed: () async {
                            final selected = await Navigator.push<SavedEntry>(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    _EntryPicker(entries: widget.entries),
                              ),
                            );
                            if (selected != null && mounted) {
                              setState(() => entryId = selected.id);
                            }
                          },
                          child: Text(l.insightChooseEntry),
                        ),
                        if (entryId != null)
                          TextButton(
                            onPressed: () => setState(() => entryId = null),
                            child: Text(l.insightRemoveEntry),
                          ),
                      ],
                    ),
                    if (invalid)
                      Text(
                        l.insightRequired,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    if (failed)
                      Text(
                        l.saveError,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: busy ? null : _save,
                      child: Text(
                        widget.original == null ? l.insightSave : l.saveChanges,
                      ),
                    ),
                  ],
                ),
              ),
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
    return FutureBuilder<SavedEntry?>(
      future: entries.readById(entryId),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const LinearProgressIndicator();
        }
        if (snapshot.hasError) return Text(l.insightEntryError);
        return Text(
          snapshot.data == null
              ? l.insightEntryUnavailable
              : _entryLabel(context, snapshot.data!),
        );
      },
    );
  }
}

class _EntryPicker extends StatefulWidget {
  const _EntryPicker({required this.entries});
  final EntryStore entries;
  @override
  State<_EntryPicker> createState() => _EntryPickerState();
}

class _EntryPickerState extends State<_EntryPicker> {
  final List<SavedEntry> items = [];
  bool loading = false;
  bool error = false;
  bool end = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (loading || end) return;
    setState(() {
      loading = true;
      error = false;
    });
    try {
      final page = await widget.entries.readPage(
        before: items.isEmpty ? null : items.last.entry.date,
      );
      if (mounted) {
        setState(() {
          items.addAll(page);
          end = page.isEmpty;
        });
      }
    } catch (_) {
      if (mounted) setState(() => error = true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l.insightChooseEntry)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final entry in items)
              ListTile(
                title: Text(_entryLabel(context, entry)),
                onTap: () => Navigator.pop(context, entry),
              ),
            if (loading)
              const Center(child: CircularProgressIndicator())
            else if (error)
              Column(
                children: [
                  Text(l.insightEntryError),
                  TextButton(onPressed: _load, child: Text(l.retry)),
                ],
              )
            else if (end)
              Text(l.insightEntriesEmpty)
            else
              TextButton(onPressed: _load, child: Text(l.loadMore)),
          ],
        ),
      ),
    );
  }
}
