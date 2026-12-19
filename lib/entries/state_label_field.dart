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
