import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import 'entry.dart';
import 'state_label_field.dart';
import 'state_period.dart';

class PeriodBands extends StatelessWidget {
  const PeriodBands({super.key, required this.periods, required this.days});
  final List<StatePeriod> periods;
  final List<DateTime> days;

  @override
  Widget build(BuildContext context) {
    if (days.isEmpty) return const SizedBox.shrink();
    DateTime day(DateTime d) => DateTime.utc(d.year, d.month, d.day);
    final first = day(days.first);
    final last = day(days.last);
    final visible = periods
        .where(
          (p) =>
              !day(p.end ?? DateTime.now()).isBefore(first) &&
              !day(p.start).isAfter(last),
        )
        .toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    final scaler = MediaQuery.textScalerOf(context);
    final labelWidth = scaler.scale(10) * 1.6;
    final gutter = labelWidth + 3;
    final inset = math.max(13.0, labelWidth / 2);
    final colors = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context)!;
    return Padding(
      padding: EdgeInsets.only(left: gutter, top: 4),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final step = days.length == 1
              ? 0.0
              : (width - 2 * inset) / (days.length - 1);
          return SizedBox(
            height: 12,
            child: Stack(
              children: [
                for (final p in visible)
                  Builder(
                    builder: (context) {
                      final start = math.max(
                        0,
                        day(p.start).difference(first).inDays,
                      );
                      final end = math.min(
                        days.length - 1,
                        day(p.end ?? DateTime.now()).difference(first).inDays,
                      );
                      final left = days.length == 1
                          ? 0.0
                          : math.max(0.0, inset + start * step - step / 2);
                      final right = days.length == 1
                          ? width
                          : math.min(width, inset + end * step + step / 2);
                      return Positioned(
                        left: left,
                        width: math.max(0.0, right - left),
                        top: 1,
                        bottom: 1,
                        child: Semantics(
                          label:
                              '${stateLabelText(l, p.label)}: ${DateFormat.yMd(l.localeName).format(p.start)} – ${p.end == null ? l.periodOngoing : DateFormat.yMd(l.localeName).format(p.end!)}',
                          child: DecoratedBox(
                            key: ValueKey('period-band-${p.id}'),
                            decoration: BoxDecoration(
                              color: Color.alphaBlend(
                                colors.primary.withValues(
                                  alpha: .25 + p.label.index * .07,
                                ),
                                colors.surface,
                              ),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class PeriodsScreen extends StatefulWidget {
  const PeriodsScreen({super.key, required this.store});
  final PeriodStore store;
  @override
  State<PeriodsScreen> createState() => _PeriodsScreenState();
}

class _PeriodsScreenState extends State<PeriodsScreen> {
  late Future<List<StatePeriod>> periods;
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    periods = widget.store.readPeriods();
  }

  Future<void> _edit([StatePeriod? period]) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _PeriodForm(store: widget.store, period: period),
      ),
    );
    if (mounted) setState(_load);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final format = DateFormat.yMd(l.localeName);
    return Scaffold(
      appBar: AppBar(title: Text(l.periods)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _edit,
        icon: const Icon(Icons.add),
        label: Text(l.periodAdd),
      ),
      body: FutureBuilder<List<StatePeriod>>(
        future: periods,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(l.periodsReadError),
                  TextButton(
                    onPressed: () => setState(_load),
                    child: Text(l.retry),
                  ),
                ],
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.data!.isEmpty) {
            return Center(child: Text(l.periodsEmpty));
          }
          return ListView(
            padding: const EdgeInsets.only(bottom: 88),
            children: [
              for (final p in snapshot.data!)
                ListTile(
                  title: Text(stateLabelText(l, p.label)),
                  subtitle: Text(
                    '${format.format(p.start)} – ${p.end == null ? l.periodOngoing : format.format(p.end!)}',
                  ),
                  trailing: const Icon(Icons.edit),
                  onTap: () => _edit(p),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _PeriodForm extends StatefulWidget {
  const _PeriodForm({required this.store, this.period});
  final PeriodStore store;
  final StatePeriod? period;
  @override
  State<_PeriodForm> createState() => _PeriodFormState();
}

class _PeriodFormState extends State<_PeriodForm> {
  late DateTime start;
  late DateTime? end;
  late StateLabel label;
  bool pending = false;
  bool invalid = false;
  bool failed = false;
  bool conflict = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    start = widget.period?.start ?? DateTime(now.year, now.month, now.day);
    end = widget.period == null ? start : widget.period!.end;
    label = widget.period?.label ?? StateLabel.values.first;
  }

  Future<void> _pick(bool isStart) async {
    final initial = (isStart ? start : end) ?? start;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(math.min(1900, initial.year)),
      lastDate: DateTime(math.max(2100, initial.year), 12, 31),
    );
    if (picked != null && mounted) {
      setState(() {
        if (isStart) {
          start = picked;
        } else {
          end = picked;
        }
        invalid = false;
      });
    }
  }

  Future<void> _save() async {
    if (end != null && start.isAfter(end!)) {
      setState(() => invalid = true);
      return;
    }
    setState(() {
      pending = true;
      failed = false;
      conflict = false;
    });
    try {
      if (widget.period == null) {
        await widget.store.createPeriod(start, end!, label);
      } else {
        if (end == null) {
          if (!DateUtils.isSameDay(start, widget.period!.start)) {
            throw const PeriodConflict();
          }
          await widget.store.switchPeriod(widget.period!.id, start, label);
        } else {
          await widget.store.updatePeriod(
            widget.period!.id,
            start,
            end!,
            label,
          );
        }
      }
      if (mounted) Navigator.of(context).pop();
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

  Future<void> _delete() async {
    final l = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.periodDeleteTitle),
        content: Text(l.periodDeleteMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.periodDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      pending = true;
      failed = false;
    });
    try {
      await widget.store.deletePeriod(widget.period!.id);
      if (mounted) Navigator.of(context).pop();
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
    final format = DateFormat.yMd(l.localeName);
    return PopScope(
      canPop: !pending,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.period == null ? l.periodAdd : l.periodEdit),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ListTile(
              title: Text(l.periodStart),
              subtitle: Text(format.format(start)),
              trailing: const Icon(Icons.calendar_today),
              onTap: pending ? null : () => _pick(true),
            ),
            ListTile(
              title: Text(l.periodEnd),
              subtitle: Text(
                end == null ? l.periodOngoing : format.format(end!),
              ),
              trailing: const Icon(Icons.calendar_today),
              onTap: pending ? null : () => _pick(false),
            ),
            if (invalid)
              Text(
                l.periodInvalid,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            DropdownButtonFormField<StateLabel>(
              initialValue: label,
              decoration: InputDecoration(labelText: l.periodLabel),
              items: [
                for (final value in StateLabel.values)
                  DropdownMenuItem(
                    value: value,
                    child: Text(stateLabelText(l, value)),
                  ),
              ],
              onChanged: pending
                  ? null
                  : (value) {
                      if (value != null) setState(() => label = value);
                    },
            ),
            if (failed)
              Text(
                l.periodWriteError,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (conflict)
              Text(
                l.periodConflict,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: pending ? null : _save,
              child: Text(l.saveChanges),
            ),
            if (widget.period != null)
              TextButton(
                onPressed: pending ? null : _delete,
                child: Text(l.periodDelete),
              ),
            if (pending) const Center(child: CircularProgressIndicator()),
          ],
        ),
      ),
    );
  }
}
