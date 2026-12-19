import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../entries/entry_schema.dart';
import '../l10n/app_localizations.dart';
import '../scales/diary_scale.dart';
import 'insight_matching.dart';
import 'insight_repository.dart';
import 'insight_ui.dart';
import 'match_widgets.dart';

/// Horizontal feed carousel with exact matches for the latest actual entry.
///
/// The widget never persists anything by itself: hiding, matching reloads and
/// the actual first-card rotation write are delegated through callbacks.
class InsightCarousel extends StatefulWidget {
  const InsightCarousel({
    super.key,
    required this.matches,
    required this.onOpenInsight,
    required this.onOpenMatches,
    required this.onHideCard,
    required this.onHideBlock,
    required this.onFirstShown,
    this.scales = const [],
    this.store,
    this.onChanged,
    this.helpedBuilder,
  });

  final InsightMatches matches;
  final void Function(SavedInsight insight) onOpenInsight;
  final VoidCallback onOpenMatches;
  final void Function(SavedInsight insight) onHideCard;
  final VoidCallback onHideBlock;
  final void Function(SavedInsight insight) onFirstShown;
  final List<DiaryScale> scales;
  final InsightStore? store;
  final Future<void> Function()? onChanged;
  final Widget Function(BuildContext context, SavedInsight insight)?
  helpedBuilder;

  @override
  State<InsightCarousel> createState() => _InsightCarouselState();
}

class _InsightCarouselState extends State<InsightCarousel>
    with WidgetsBindingObserver {
  final _scrollController = ScrollController();
  int _activeIndex = 0;
  double _cardStep = 1;
  ScrollableState? _scrollable;
  ScrollPosition? _position;
  bool _visibleInTree = true;
  bool _routeCurrent = true;
  bool _tickerEnabled = true;
  Size _screenSize = Size.zero;
  String? _recordedFirstKey;
  bool _exposureScheduled = false;
  int _exposureToken = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scrollController.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visibleInTree = Visibility.of(context);
    _routeCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _screenSize = MediaQuery.sizeOf(context);
    final scrollable = Scrollable.maybeOf(context);
    final position = scrollable?.position;
    if (!identical(position, _position)) {
      _position?.removeListener(_onScrollMetrics);
      _scrollable = scrollable;
      _position = position;
      _position?.addListener(_onScrollMetrics);
    }
    _scheduleExposureCheck();
  }

  @override
  void didUpdateWidget(covariant InsightCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.matches.localDay != widget.matches.localDay ||
        oldWidget.matches.pinnedFirstId != widget.matches.pinnedFirstId ||
        oldWidget.matches.firstRecordedId != widget.matches.firstRecordedId) {
      if (_scrollController.hasClients) _scrollController.jumpTo(0);
      _activeIndex = 0;
    }
    _scheduleExposureCheck();
  }

  @override
  void deactivate() {
    _invalidateExposure();
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    _scheduleExposureCheck();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _invalidateExposure();
    _position?.removeListener(_onScrollMetrics);
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _scheduleExposureCheck();
    } else {
      _invalidateExposure();
    }
  }

  void _onScroll() {
    if (!_scrollController.hasClients || _cardStep <= 0) return;
    final count = widget.matches.visibleExact.length;
    if (count == 0) return;
    final index = (_scrollController.offset / _cardStep).round().clamp(
      0,
      count - 1,
    );
    if (index != _activeIndex) setState(() => _activeIndex = index);
  }

  void _onScrollMetrics() {
    _scheduleExposureCheck();
  }

  void _invalidateExposure() {
    _exposureToken++;
    _exposureScheduled = false;
  }

  String _firstShownKey(InsightMatches matches) {
    final first = matches.visibleExact.first.insight;
    return '${EntrySchema.formatDay(matches.localDay)}:${first.id}';
  }

  /// Records the first card only when the carousel is genuinely exposed:
  /// selected tab, current route, resumed app, and inside the viewport.
  void _scheduleExposureCheck() {
    if (!mounted) return;
    final matches = widget.matches;
    if (!matches.shouldRecordFirstShown) return;
    final key = _firstShownKey(matches);
    if (_recordedFirstKey == key) return;
    if (_exposureScheduled) return;
    _exposureScheduled = true;
    final token = ++_exposureToken;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || token != _exposureToken) return;
      _exposureScheduled = false;
      _maybeRecordFirstShown();
    });
  }

  void _maybeRecordFirstShown() {
    final matches = widget.matches;
    if (!matches.shouldRecordFirstShown) return;
    final visible = matches.visibleExact;
    if (visible.isEmpty) return;
    final key = _firstShownKey(matches);
    if (_recordedFirstKey == key) return;
    if (!_isExposed()) return;
    _recordedFirstKey = key;
    widget.onFirstShown(visible.first.insight);
  }

  bool _isExposed() {
    if (!mounted || !_visibleInTree || !_routeCurrent || !_tickerEnabled) {
      return false;
    }
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
      return false;
    }
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox ||
        !renderObject.attached ||
        !renderObject.hasSize) {
      return false;
    }
    final rect = renderObject.localToGlobal(Offset.zero) & renderObject.size;
    if (rect.isEmpty) return false;
    var visible = rect;
    final viewport = _scrollable?.context.findRenderObject();
    if (viewport is RenderBox && viewport.attached && viewport.hasSize) {
      visible = visible.intersect(
        viewport.localToGlobal(Offset.zero) & viewport.size,
      );
    }
    if (_screenSize.width > 0 && _screenSize.height > 0) {
      visible = visible.intersect(Offset.zero & _screenSize);
    }
    final minimumHeight = math.min(rect.height, 48.0);
    return visible.width > 0 && visible.height >= minimumHeight;
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.matches.carouselAvailable) return const SizedBox.shrink();
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final matches = widget.matches;
    final items = matches.visibleExact;
    final basis = matches.basis!;
    final when = formatMatchEventWhen(context, basis.eventAt, matches.now);
    final active = _activeIndex.clamp(0, items.length - 1);
    return Padding(
      key: const ValueKey('insight-carousel'),
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.carouselTitle,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  l.carouselBasis(when),
                  key: const ValueKey('insight-carousel-basis'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final cardWidth = (constraints.maxWidth - 36).clamp(220.0, 420.0);
              _cardStep = cardWidth + 12;
              return Semantics(
                label: l.carouselSemantics,
                container: true,
                child: SizedBox(
                  height: 198,
                  child: ListView.separated(
                    controller: _scrollController,
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (context, index) {
                      final match = items[index];
                      return SizedBox(
                        width: cardWidth,
                        child: _CarouselCard(
                          key: ValueKey(
                            'insight-carousel-card-${match.insight.id}',
                          ),
                          match: match,
                          scales: widget.scales,
                          store: widget.store,
                          helpedBuilder: widget.helpedBuilder,
                          onChanged: widget.onChanged,
                          onOpen: () => widget.onOpenInsight(match.insight),
                          onHide: () => widget.onHideCard(match.insight),
                        ),
                      );
                    },
                  ),
                ),
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 8, 0),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 2,
              spacing: 8,
              children: [
                Wrap(
                  key: const ValueKey('insight-carousel-dots'),
                  spacing: 5,
                  runSpacing: 4,
                  children: [
                    for (var index = 0; index < items.length; index++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        width: index == active ? 18 : 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: index == active
                              ? colors.primary
                              : colors.outlineVariant,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                  ],
                ),
                TextButton(
                  key: const ValueKey('insight-carousel-all'),
                  onPressed: widget.onOpenMatches,
                  style: _compactButton(context),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(l.carouselAllMatches),
                      const SizedBox(width: 2),
                      const Icon(Icons.chevron_right, size: 16),
                    ],
                  ),
                ),
                TextButton.icon(
                  key: const ValueKey('insight-carousel-hide-block'),
                  onPressed: widget.onHideBlock,
                  style: _compactButton(context, muted: true),
                  icon: const Icon(Icons.visibility_off_outlined, size: 16),
                  label: Text(l.carouselHideBlock),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  ButtonStyle _compactButton(BuildContext context, {bool muted = false}) {
    final theme = Theme.of(context);
    return TextButton.styleFrom(
      visualDensity: VisualDensity.compact,
      minimumSize: const Size(44, 40),
      tapTargetSize: MaterialTapTargetSize.padded,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      foregroundColor: muted
          ? theme.colorScheme.onSurfaceVariant
          : theme.colorScheme.primary,
      textStyle: theme.textTheme.labelMedium?.copyWith(
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

Widget _readMoreAction(
  AppLocalizations l,
  ThemeData theme,
  ColorScheme colors,
) => Padding(
  padding: const EdgeInsets.only(right: 6),
  child: Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        l.carouselReadMore,
        style: theme.textTheme.labelMedium?.copyWith(
          color: colors.primary,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(width: 2),
      Icon(Icons.chevron_right, size: 16, color: colors.primary),
    ],
  ),
);

class _CarouselCard extends StatelessWidget {
  const _CarouselCard({
    super.key,
    required this.match,
    required this.scales,
    required this.store,
    required this.helpedBuilder,
    required this.onChanged,
    required this.onOpen,
    required this.onHide,
  });

  final InsightMatch match;
  final List<DiaryScale> scales;
  final InsightStore? store;
  final Widget Function(BuildContext context, SavedInsight insight)?
  helpedBuilder;
  final Future<void> Function()? onChanged;
  final VoidCallback onOpen;
  final VoidCallback onHide;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final insight = match.insight;
    final reason = matchReason(l, scales, match.conditions);
    final helped = helpedBuilder != null
        ? helpedBuilder!(context, insight)
        : store != null
        ? InsightHelpedButton(
            store: store!,
            insightId: insight.id,
            count: insight.helpedEvents.length,
            buttonKey: ValueKey('insight-carousel-helped-${insight.id}'),
            onChanged: () async {
              final callback = onChanged;
              if (callback != null) await callback();
            },
          )
        : null;
    return Material(
      color: matchCardSurface(theme),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Semantics(
          label: l.matchOpenInsight,
          button: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          reason,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colors.primary,
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      key: ValueKey('insight-carousel-hide-${insight.id}'),
                      tooltip: l.carouselHideCard,
                      onPressed: onHide,
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints.tightFor(
                        width: 38,
                        height: 38,
                      ),
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.close, size: 18),
                      color: colors.onSurfaceVariant,
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Expanded(
                  child: Text(
                    insightEffectiveText(insight),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      height: 1.48,
                      fontSize: 15,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Divider(height: 1, color: colors.outlineVariant),
                const SizedBox(height: 6),
                if (helped == null)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [_readMoreAction(l, theme, colors)],
                  )
                else
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 2,
                    children: [helped, _readMoreAction(l, theme, colors)],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
