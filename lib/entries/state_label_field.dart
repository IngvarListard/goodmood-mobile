// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'entry.dart';

String stateLabelText(AppLocalizations l, StateLabel? value) => switch (value) {
  null => l.stateNone,
  StateLabel.mixed => l.stateMixed,
  StateLabel.anxiety => l.stateAnxiety,
  StateLabel.uplift => l.stateUplift,
  StateLabel.low => l.stateLow,
  StateLabel.neutral => l.stateNeutral,
  StateLabel.steady => l.stateSteady,
};

class StateLabelField extends StatelessWidget {
  const StateLabelField({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
  });
  final StateLabel? value;
  final ValueChanged<StateLabel?> onChanged;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return DropdownButtonFormField<StateLabel?>(
      initialValue: value,
      decoration: InputDecoration(labelText: label ?? l.stateLabel),
      isExpanded: true,
      items: [
        for (final label in <StateLabel?>[null, ...StateLabel.values])
          DropdownMenuItem(value: label, child: Text(stateLabelText(l, label))),
      ],
      onChanged: onChanged,
    );
  }
}
