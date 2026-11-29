// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'activity.dart';

String activityGroupDisplayName(AppLocalizations l, ActivityGroup group) =>
    group.name ??
    switch (group.nameKey) {
      'movement' => l.activityGroupMovement,
      'social' => l.activityGroupSocial,
      'tasks' => l.activityGroupTasks,
      'rest' => l.activityGroupRest,
      _ => throw StateError('Invalid activity group name key'),
    };

String activityDisplayName(AppLocalizations l, Activity activity) =>
    activity.name ?? activityBuiltinDisplayName(l, activity.nameKey!);

String activityBuiltinDisplayName(AppLocalizations l, String key) =>
    switch (key) {
      'walk' => l.activityWalk,
      'gym' => l.activityGym,
      'bike' => l.activityBike,
      'family' => l.activityFamily,
      'friends' => l.activityFriends,
      'meet' => l.activityMeet,
      'work' => l.activityWork,
      'study' => l.activityStudy,
      'home' => l.activityHome,
      'read' => l.activityRead,
      'movie' => l.activityMovie,
      'games' => l.activityGames,
      _ => throw StateError('Invalid activity name key'),
    };

const _builtinGlyphs = <String, IconData>{
  'walk': Icons.directions_walk_outlined,
  'gym': Icons.fitness_center_outlined,
  'bike': Icons.directions_bike_outlined,
  'family': Icons.family_restroom_outlined,
  'friends': Icons.people_outline,
  'meet': Icons.handshake_outlined,
  'work': Icons.work_outline,
  'study': Icons.school_outlined,
  'home': Icons.home_outlined,
  'read': Icons.menu_book_outlined,
  'movie': Icons.movie_outlined,
  'games': Icons.sports_esports_outlined,
};

/// Outlined marker for an activity that is kept in an entry from the archive.
class ActivityArchivedBadge extends StatelessWidget {
  const ActivityArchivedBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outline),
        borderRadius: BorderRadius.circular(10),
        color: theme.colorScheme.surfaceContainerLowest,
      ),
      child: Text(
        AppLocalizations.of(context)!.activityArchivedBadge,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          height: 1.3,
        ),
      ),
    );
  }
}

/// Decorative glyph; callers supply the accessible name for its activity.
class ActivityGlyph extends StatelessWidget {
  const ActivityGlyph({required this.icon, this.size = 20, super.key});

  final ActivityIcon icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (icon.kind == activityEmojiIconKind) {
      return ExcludeSemantics(
        child: Text(
          icon.value,
          softWrap: false,
          textScaler: TextScaler.noScaling,
          style: TextStyle(fontSize: size, height: 1.1),
        ),
      );
    }
    return Icon(_builtinGlyphs[icon.value]!, size: size);
  }
}
