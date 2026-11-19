// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'entries/entry.dart';
import 'entries/entry_repository.dart';
import 'l10n/app_localizations.dart';

void main() => runApp(const GoodMoodApp());

class GoodMoodApp extends StatelessWidget {
  const GoodMoodApp({super.key, this.openStore});

  final Future<EntryStore> Function()? openStore;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      localeResolutionCallback: (locale, supported) =>
          locale?.languageCode == 'ru'
          ? const Locale('ru')
          : const Locale('en'),
      theme: ThemeData(
        colorSchemeSeed: const Color(0xff315c39),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorSchemeSeed: const Color(0xff315c39),
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      home: HistoryScreen(openStore: openStore ?? EntryRepository.open),
    );
  }
}

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.openStore,
    this.readOnly = false,
  });
  final Future<EntryStore> Function() openStore;
  final bool readOnly;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  EntryStore? store;
  final entries = <SavedEntry>[];
  bool loading = true;
  bool error = false;
  bool hasMore = true;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    setState(() {
      loading = true;
      error = false;
    });
    try {
      store ??= await widget.openStore();
      entries.clear();
      final page = await store!.readPage();
      entries.addAll(page);
      hasMore = page.isNotEmpty;
    } catch (_) {
      error = true;
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _loadMore() async {
    setState(() {
      loading = true;
      error = false;
    });
    try {
      final page = await store!.readPage(before: entries.last.entry.date);
      entries.addAll(page);
      hasMore = page.isNotEmpty;
    } catch (_) {
      error = true;
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  void dispose() {
    if (!widget.readOnly) store?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final material = MaterialLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.history)),
      floatingActionButton: widget.readOnly || error || store == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () async {
                final saved = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(builder: (_) => EntryForm(store: store!)),
                );
                if (saved == true && mounted) await _open();
              },
              icon: const Icon(Icons.add),
              label: Text(l.newEntry),
            ),
      body: loading && entries.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : error && entries.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(l.historyError),
                  ),
                  FilledButton(onPressed: _open, child: Text(l.retry)),
                ],
              ),
            )
          : entries.isEmpty
          ? Center(child: Text(l.empty))
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              itemCount: entries.length + 1,
              itemBuilder: (context, index) {
                if (index == entries.length) {
                  if (error) {
                    return Column(
                      children: [
                        Text(l.historyError),
                        TextButton(onPressed: _loadMore, child: Text(l.retry)),
                      ],
                    );
                  }
                  if (loading) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  return hasMore
                      ? Center(
                          child: TextButton(
                            onPressed: _loadMore,
                            child: Text(l.loadMore),
                          ),
                        )
                      : const SizedBox.shrink();
                }
                final saved = entries[index];
                final date = saved.entry.date;
                final first =
                    index == 0 || entries[index - 1].entry.date != date;
                final today = DateUtils.dateOnly(DateTime.now());
                final title = date == today
                    ? l.today
                    : date == DateTime(today.year, today.month, today.day - 1)
                    ? l.yesterday
                    : material.formatFullDate(date);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (first)
                      Padding(
                        padding: const EdgeInsets.only(top: 16, bottom: 8),
                        child: Text(
                          title,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    Card(
                      child: ListTile(
                        title: Text(
                          '${l.mood}: ${saved.entry.mood} · ${l.energy}: ${saved.entry.energy} · ${l.anxiety}: ${saved.entry.anxiety}',
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${l.added}: ${material.formatShortDate(saved.createdAt.toLocal())} ${material.formatTimeOfDay(TimeOfDay.fromDateTime(saved.createdAt.toLocal()))}',
                            ),
                            if (saved.entry.note != null)
                              Text(
                                saved.entry.note!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                          ],
                        ),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => EntryDetail(saved: saved),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }
}

class EntryForm extends StatefulWidget {
  const EntryForm({super.key, required this.store});
  final EntryStore store;
  @override
  State<EntryForm> createState() => _EntryFormState();
}

class _EntryFormState extends State<EntryForm> {
  final formKey = GlobalKey<FormState>();
  final mood = TextEditingController();
  final energy = TextEditingController();
  final anxiety = TextEditingController();
  final focus = TextEditingController();
  final aggression = TextEditingController();
  final hours = TextEditingController();
  final minutes = TextEditingController();
  final note = TextEditingController();
  DateTime date = DateUtils.dateOnly(DateTime.now());
  bool dirty = false;
  bool saving = false;
  bool saveError = false;
  bool saveUnknown = false;
  bool leaving = false;

  @override
  void dispose() {
    for (final controller in [
      mood,
      energy,
      anxiety,
      focus,
      aggression,
      hours,
      minutes,
      note,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _exit() async {
    if (saving) return;
    if (!dirty) {
      setState(() => leaving = true);
      Navigator.of(context).pop(saveUnknown);
      return;
    }
    final l = AppLocalizations.of(context)!;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.discardTitle),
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
    if (discard == true && mounted) {
      setState(() => leaving = true);
      Navigator.of(context).pop(saveUnknown);
    }
  }

  Future<void> _save() async {
    if (saving || saveUnknown || !formKey.currentState!.validate()) return;
    if (date.isAfter(DateUtils.dateOnly(DateTime.now()))) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.futureDate)),
      );
      return;
    }
    setState(() {
      saving = true;
      saveError = false;
    });
    final hasSleep = hours.text.isNotEmpty || minutes.text.isNotEmpty;
    try {
      await widget.store.create(
        Entry(
          date: date,
          mood: int.parse(mood.text),
          energy: int.parse(energy.text),
          anxiety: int.parse(anxiety.text),
          focus: int.tryParse(focus.text),
          aggression: int.tryParse(aggression.text),
          sleepMinutes: hasSleep
              ? (int.tryParse(hours.text) ?? 0) * 60 +
                    (int.tryParse(minutes.text) ?? 0)
              : null,
          note: note.text.isEmpty ? null : note.text,
        ),
      );
    } on EntryCreateRolledBack catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          saveError = true;
        });
      }
      return;
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          saveUnknown = true;
        });
      }
      return;
    }
    if (!mounted) return;
    setState(() => leaving = true);
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final material = MaterialLocalizations.of(context);
    Widget score(
      String label,
      TextEditingController controller, {
      bool required = false,
    }) {
      final number = int.tryParse(controller.text);
      final selected = number != null && number >= 0 && number <= 10;
      void select(double value) {
        setState(() {
          controller.text = value.round().toString();
          dirty = true;
        });
      }

      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              controller: controller,
              enabled: !saving,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: '$label (0–10)',
                border: const OutlineInputBorder(),
                suffixIcon: !required && controller.text.isNotEmpty
                    ? IconButton(
                        tooltip: material.clearButtonTooltip,
                        onPressed: saving
                            ? null
                            : () => setState(() {
                                controller.clear();
                                dirty = true;
                              }),
                        icon: const Icon(Icons.clear),
                      )
                    : null,
              ),
              onChanged: (_) => setState(() => dirty = true),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return required ? l.requiredScore : null;
                }
                final number = int.tryParse(value);
                return number == null || number > 10
                    ? (required ? l.requiredScore : l.optionalScore)
                    : null;
              },
            ),
            Semantics(
              label: label,
              child: Slider(
                value: selected ? number.toDouble() : 5,
                min: 0,
                max: 10,
                divisions: 10,
                label: selected ? controller.text : l.scoreUnset,
                semanticFormatterCallback: (value) =>
                    selected ? value.round().toString() : l.scoreUnset,
                onChangeStart: saving ? null : select,
                onChanged: saving ? null : select,
              ),
            ),
            if (!selected) Text(l.scoreUnset),
          ],
        ),
      );
    }

    String? validateSleep(String? _) {
      final h = hours.text.isEmpty ? 0 : int.tryParse(hours.text);
      final m = minutes.text.isEmpty ? 0 : int.tryParse(minutes.text);
      if (h == null || m == null || h > 24 || m > 59 || h * 60 + m > 1440) {
        return l.invalidSleep;
      }
      return null;
    }

    return PopScope(
      canPop: leaving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _exit();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(l.newEntry)),
        body: Form(
          key: formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              OutlinedButton.icon(
                onPressed: saving
                    ? null
                    : () async {
                        final today = DateUtils.dateOnly(DateTime.now());
                        final selected = await showDatePicker(
                          context: context,
                          initialDate: date.isAfter(today) ? today : date,
                          firstDate: DateTime(1),
                          lastDate: today,
                        );
                        if (selected != null && mounted) {
                          setState(() {
                            date = selected;
                            dirty = true;
                          });
                        }
                      },
                icon: const Icon(Icons.calendar_today),
                label: Text('${l.date}: ${material.formatFullDate(date)}'),
              ),
              const SizedBox(height: 16),
              score(l.mood, mood, required: true),
              score(l.energy, energy, required: true),
              score(l.anxiety, anxiety, required: true),
              score(l.focus, focus),
              score(l.aggression, aggression),
              Text(l.sleep, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: hours,
                      enabled: !saving,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (_) => dirty = true,
                      decoration: InputDecoration(
                        labelText: l.hours,
                        border: const OutlineInputBorder(),
                      ),
                      validator: validateSleep,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: minutes,
                      enabled: !saving,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (_) => dirty = true,
                      decoration: InputDecoration(
                        labelText: l.minutes,
                        border: const OutlineInputBorder(),
                      ),
                      validator: validateSleep,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: note,
                enabled: !saving,
                minLines: 3,
                maxLines: null,
                keyboardType: TextInputType.multiline,
                onChanged: (_) => dirty = true,
                decoration: InputDecoration(
                  labelText: l.note,
                  border: const OutlineInputBorder(),
                ),
              ),
              if (saveError)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(
                    l.saveError,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              if (saveUnknown) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(
                    l.saveUnknown,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
                OutlinedButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => HistoryScreen(
                        openStore: () async => widget.store,
                        readOnly: true,
                      ),
                    ),
                  ),
                  child: Text(l.checkHistory),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: saving || saveUnknown ? null : _save,
                child: Text(l.save),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

class EntryDetail extends StatelessWidget {
  const EntryDetail({super.key, required this.saved});
  final SavedEntry saved;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final material = MaterialLocalizations.of(context);
    final entry = saved.entry;
    final created = saved.createdAt.toLocal();
    Widget line(String label, String value) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text('$label: $value'),
    );
    return Scaffold(
      appBar: AppBar(title: Text(l.detail)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          line(l.date, material.formatFullDate(entry.date)),
          line(
            l.added,
            '${material.formatFullDate(created)} ${material.formatTimeOfDay(TimeOfDay.fromDateTime(created))}',
          ),
          line(l.mood, '${entry.mood}'),
          line(l.energy, '${entry.energy}'),
          line(l.anxiety, '${entry.anxiety}'),
          line(l.focus, entry.focus?.toString() ?? '—'),
          line(l.aggression, entry.aggression?.toString() ?? '—'),
          line(
            l.sleep,
            entry.sleepMinutes == null
                ? '—'
                : '${entry.sleepMinutes! ~/ 60} ${l.hours}, ${entry.sleepMinutes! % 60} ${l.minutes}',
          ),
          Text(l.note, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(entry.note ?? '—', softWrap: true),
        ],
      ),
    );
  }
}
