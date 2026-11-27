// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import 'entry.dart';
import 'periods_screen.dart';
import 'state_label_field.dart';
import 'state_period.dart';

class CurrentPeriod extends StatefulWidget {
  const CurrentPeriod({
    super.key,
    required this.store,
    required this.refresh,
    required this.onChanged,
  });
  final PeriodStore store;
  final Listenable refresh;
  final VoidCallback onChanged;

  @override
  State<CurrentPeriod> createState() => _CurrentPeriodState();
}

class _CurrentPeriodState extends State<CurrentPeriod> {
  late Future<StatePeriod?> current;
  void load() => setState(() {
    current = widget.store.readCurrentPeriod();
  });

  @override
  void initState() {
    super.initState();
    current = widget.store.readCurrentPeriod();
    widget.refresh.addListener(load);
  }

  @override
  void didUpdateWidget(CurrentPeriod oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refresh != widget.refresh) {
      oldWidget.refresh.removeListener(load);
      widget.refresh.addListener(load);
    }
    if (oldWidget.store != widget.store) {
      current = widget.store.readCurrentPeriod();
    }
  }

  @override
  void dispose() {
    widget.refresh.removeListener(load);
    super.dispose();
  }

  Future<void> history() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PeriodsScreen(store: widget.store),
      ),
    );
    if (mounted) {
      load();
      widget.onChanged();
    }
  }

  void error(Object error) {
    final l = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error is PeriodConflict ? l.periodConflict : l.periodWriteError,
        ),
        action: error is PeriodConflict
            ? SnackBarAction(label: l.periods, onPressed: history)
            : null,
      ),
    );
  }

  Future<void> undo(Future<void> Function() operation) async {
    try {
      await operation();
      if (mounted) {
        load();
        widget.onChanged();
      }
    } catch (e) {
      if (mounted) error(e);
    }
  }

  Future<void> change(StatePeriod? period) async {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _QuickPeriodForm(
          store: widget.store,
          current: period,
          onHistoryReturn: widget.onChanged,
        ),
      ),
    );
    if (!mounted) return;
    load();
    if (result != null) widget.onChanged();
    if (result == true && period != null) {
      final l = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          persist: false,
          content: Text(l.periodChanged),
          action: SnackBarAction(
            label: l.periodUndo,
            onPressed: () => undo(
              () => widget.store.switchPeriod(
                period.id,
                period.start,
                period.label,
              ),
            ),
          ),
        ),
      );
    }
  }

  Future<void> finish(StatePeriod period) async {
    try {
      await widget.store.finishPeriod(
        period.id,
        DateUtils.dateOnly(DateTime.now()),
      );
      if (mounted) {
        load();
        widget.onChanged();
      }
    } catch (e) {
      if (mounted) error(e);
    }
  }

  Future<void> remove(StatePeriod period) async {
    try {
      await widget.store.deletePeriod(period.id);
      if (!mounted) return;
      load();
      widget.onChanged();
      final l = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          persist: false,
          content: Text(l.periodRemoved),
          action: SnackBarAction(
            label: l.periodUndo,
            onPressed: () => undo(() => widget.store.restorePeriod(period)),
          ),
        ),
      );
    } catch (e) {
      if (mounted) error(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return FutureBuilder<StatePeriod?>(
      future: current,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return TextButton(onPressed: load, child: Text(l.periodsReadError));
        }
        if (snapshot.connectionState != ConnectionState.done) {
          return const LinearProgressIndicator();
        }
        final period = snapshot.data;
        if (period == null) {
          return TextButton.icon(
            onPressed: () => change(null),
            icon: const Icon(Icons.add),
            label: Text(l.periodStartQuick),
          );
        }
        return ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${l.periodCurrent}: ${stateLabelText(l, period.label)}'),
          subtitle: Text(
            '${l.periodStart}: ${DateFormat.yMd(l.localeName).format(period.start)}',
          ),
          trailing: PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'switch') change(period);
              if (value == 'finish') finish(period);
              if (value == 'remove') remove(period);
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'switch', child: Text(l.periodSwitch)),
              PopupMenuItem(value: 'finish', child: Text(l.periodFinish)),
              PopupMenuItem(value: 'remove', child: Text(l.periodRemove)),
            ],
          ),
          onTap: () => change(period),
        );
      },
    );
  }
}

class _QuickPeriodForm extends StatefulWidget {
  const _QuickPeriodForm({
    required this.store,
    required this.current,
    required this.onHistoryReturn,
  });
  final PeriodStore store;
  final StatePeriod? current;
  final VoidCallback onHistoryReturn;
  @override
  State<_QuickPeriodForm> createState() => _QuickPeriodFormState();
}

class _QuickPeriodFormState extends State<_QuickPeriodForm> {
  DateTime start = DateUtils.dateOnly(DateTime.now());
  StateLabel? label;
  bool pending = false;
  bool invalid = false;
  bool conflict = false;
  bool failed = false;
  DateTime? suggestedStart;
  bool suggestionFailed = false;
  int suggestionRequest = 0;

  Future<void> selectLabel(StateLabel? value) async {
    final request = ++suggestionRequest;
    setState(() {
      label = value;
      invalid = false;
      suggestedStart = null;
      suggestionFailed = false;
    });
    if (value == null) return;
    try {
      final result = await widget.store.readSuggestedPeriodStart(
        value,
        DateUtils.dateOnly(DateTime.now()),
      );
      if (mounted && request == suggestionRequest) {
        setState(() => suggestedStart = result);
      }
    } catch (_) {
      if (mounted && request == suggestionRequest) {
        setState(() => suggestionFailed = true);
      }
    }
  }

  Future<void> save() async {
    if (label == null) {
      setState(() => invalid = true);
      return;
    }
    final period = widget.current;
    final same = period != null && DateUtils.isSameDay(start, period.start);
    if (same) {
      final l = AppLocalizations.of(context)!;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l.periodReplaceTitle),
          content: Text(l.periodReplaceMessage),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l.periodReplace),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() {
      pending = true;
      failed = false;
      conflict = false;
    });
    try {
      if (period == null) {
        await widget.store.startPeriod(start, label!);
      } else {
        await widget.store.switchPeriod(period.id, start, label!);
      }
      if (mounted) Navigator.pop(context, same);
    } on PeriodConflict {
      if (mounted) {
        setState(() {
          pending = false;
          conflict = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          pending = false;
          failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final today = DateUtils.dateOnly(DateTime.now());
    return PopScope(
      canPop: !pending,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.current == null ? l.periodStartQuick : l.periodSwitch,
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              '${l.periodStart}: ${DateFormat.yMd(l.localeName).format(start)}',
            ),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: Text(l.today),
                  selected: DateUtils.isSameDay(start, today),
                  onSelected: pending
                      ? null
                      : (_) => setState(() => start = today),
                ),
                ChoiceChip(
                  label: Text(l.yesterday),
                  selected: DateUtils.isSameDay(
                    start,
                    DateTime(today.year, today.month, today.day - 1),
                  ),
                  onSelected: pending
                      ? null
                      : (_) => setState(
                          () => start = DateTime(
                            today.year,
                            today.month,
                            today.day - 1,
                          ),
                        ),
                ),
                TextButton.icon(
                  onPressed: pending
                      ? null
                      : () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: start,
                            firstDate: DateTime(1900),
                            lastDate: today,
                          );
                          if (picked != null && mounted) {
                            setState(() => start = picked);
                          }
                        },
                  icon: const Icon(Icons.calendar_today),
                  label: Text(l.periodOtherDate),
                ),
              ],
            ),
            DropdownButtonFormField<StateLabel>(
              initialValue: label,
              decoration: InputDecoration(
                labelText: l.periodLabel,
                errorText: invalid ? l.periodChooseLabel : null,
              ),
              items: [
                for (final value in StateLabel.values)
                  DropdownMenuItem(
                    value: value,
                    child: Text(stateLabelText(l, value)),
                  ),
              ],
              onChanged: pending ? null : selectLabel,
            ),
            if (suggestedStart != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: pending
                      ? null
                      : () => setState(() => start = suggestedStart!),
                  child: Text(
                    l.periodFromEntries(
                      DateFormat.yMd(l.localeName).format(suggestedStart!),
                    ),
                  ),
                ),
              ),
            if (suggestionFailed)
              Text(
                l.periodSuggestionReadError,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (failed)
              Text(
                l.periodWriteError,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (conflict) ...[
              Text(
                l.periodConflict,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              TextButton(
                onPressed: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => PeriodsScreen(store: widget.store),
                    ),
                  );
                  if (mounted) widget.onHistoryReturn();
                },
                child: Text(l.periods),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: pending ? null : save,
              child: Text(l.saveChanges),
            ),
          ],
        ),
      ),
    );
  }
}
