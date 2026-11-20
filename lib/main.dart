// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;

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
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      localeResolutionCallback: (locale, supported) =>
          locale?.languageCode == 'ru'
          ? const Locale('ru')
          : const Locale('en'),
      theme: _diaryTheme(Brightness.light),
      darkTheme: _diaryTheme(Brightness.dark),
      home: HistoryScreen(openStore: openStore ?? EntryRepository.open),
    );
  }
}

ThemeData _diaryTheme(Brightness brightness) {
  final seed = ColorScheme.fromSeed(
    seedColor: const Color(0xff345836),
    brightness: brightness,
  );
  final colors = brightness == Brightness.light
      ? seed.copyWith(
          primary: const Color(0xff345836),
          onPrimary: Colors.white,
          surface: const Color(0xfffdf6f0),
          onSurface: const Color(0xff242423),
          onSurfaceVariant: const Color(0xff535351),
          primaryContainer: const Color(0xffe6e7d3),
          onPrimaryContainer: const Color(0xff203d23),
          surfaceContainerLow: const Color(0xfff6efe3),
          surfaceContainer: const Color(0xfff7efe9),
          outline: const Color(0xff827c74),
          outlineVariant: const Color(0xffe5ddd4),
        )
      : seed;
  final theme = ThemeData(colorScheme: colors);
  return theme.copyWith(
    appBarTheme: AppBarTheme(
      backgroundColor: colors.surface,
      scrolledUnderElevation: 0,
      titleSpacing: 8,
      titleTextStyle: theme.textTheme.titleLarge!.copyWith(
        color: colors.onSurface,
        fontSize: 19,
        fontWeight: FontWeight.w700,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: theme.textTheme.labelLarge!.copyWith(
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

String _sleepDuration(AppLocalizations l, int minutes) =>
    l.sleepDuration(minutes ~/ 60, minutes % 60);

String _entryDay(BuildContext context, DateTime date) {
  final l = AppLocalizations.of(context)!;
  final today = DateUtils.dateOnly(DateTime.now());
  final yesterday = DateTime(today.year, today.month, today.day - 1);
  final relative = date == today
      ? l.today
      : date == yesterday
      ? l.yesterday
      : null;
  if (relative == null) {
    return MaterialLocalizations.of(context).formatFullDate(date);
  }
  final monthDay = DateFormat.MMMMd(l.localeName).format(date);
  return '$relative, $monthDay';
}

enum _ScoreTone {
  mood(0xffe2e6c6, 0xff213a20, 0xff647a3e, 0xff37472d, 0xffdbe9bd, 0xffafc580),
  energy(
    0xfffddfc2,
    0xff432b16,
    0xffbe7631,
    0xff503820,
    0xffffdfbd,
    0xffe7ad72,
  ),
  focus(0xffebe2f2, 0xff3e2e4e, 0xff8c719e, 0xff493d54, 0xfff0def8, 0xffc8a9d9),
  aggression(
    0xfff2ded6,
    0xff502f27,
    0xffa86d5b,
    0xff543c35,
    0xffffdbcf,
    0xffdba590,
  ),
  sleep(0xffdde7ed, 0xff283d49, 0xff6b8797, 0xff394b55, 0xffd5e8f2, 0xffa4bfce),
  anxiety(
    0xffe2e4d2,
    0xff2c3f2d,
    0xff6d7d66,
    0xff3b4838,
    0xffdee8d5,
    0xffb0c3a6,
  );

  const _ScoreTone(
    this.lightFill,
    this.lightInk,
    this.lightTrack,
    this.darkFill,
    this.darkInk,
    this.darkTrack,
  );

  final int lightFill, lightInk, lightTrack, darkFill, darkInk, darkTrack;

  ({Color fill, Color ink, Color track}) colors(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return (
      fill: Color(dark ? darkFill : lightFill),
      ink: Color(dark ? darkInk : lightInk),
      track: Color(dark ? darkTrack : lightTrack),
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

  Future<void> _newEntry() async {
    final saved = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => EntryForm(store: store!)));
    if (saved == true && mounted) await _open();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: widget.readOnly ? AppBar(title: Text(l.checkHistory)) : null,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(19, 17, 19, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.appTitle,
                      style: theme.textTheme.titleMedium!.copyWith(
                        color: colors.primary,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Semantics(
                      header: true,
                      child: Text(
                        l.history,
                        style: theme.textTheme.headlineLarge!.copyWith(
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          height: 1.1,
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      l.historySubtitle,
                      style: theme.textTheme.bodyLarge!.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    if (!widget.readOnly && !error && store != null) ...[
                      const SizedBox(height: 9),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(198, 38),
                        ),
                        onPressed: _newEntry,
                        icon: const Icon(Icons.add, size: 23),
                        label: Text(l.newEntry),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (entries.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: loading
                      ? const CircularProgressIndicator()
                      : error
                      ? Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(l.historyError),
                              FilledButton(
                                onPressed: _open,
                                child: Text(l.retry),
                              ),
                            ],
                          ),
                        )
                      : Text(l.empty),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                sliver: SliverList.builder(
                  itemCount: entries.length + 1,
                  itemBuilder: (context, index) {
                    if (index == entries.length) {
                      if (error) {
                        return Column(
                          children: [
                            Text(l.historyError),
                            TextButton(
                              onPressed: _loadMore,
                              child: Text(l.retry),
                            ),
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
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (first)
                          Padding(
                            padding: EdgeInsets.only(
                              top: index == 0 ? 0 : 10,
                              bottom: 8,
                            ),
                            child: Semantics(
                              header: true,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: colors.primaryContainer,
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 5,
                                  ),
                                  child: Text(
                                    _entryDay(context, date),
                                    style: theme.textTheme.titleMedium!
                                        .copyWith(
                                          color: colors.onPrimaryContainer,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        _HistoryCard(saved: saved),
                        const SizedBox(height: 8),
                      ],
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.saved});

  final SavedEntry saved;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final material = MaterialLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final entry = saved.entry;
    final created = saved.createdAt.toLocal();
    final time = material.formatTimeOfDay(
      TimeOfDay.fromDateTime(created),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    final creationDate = DateUtils.isSameDay(created, entry.date)
        ? time
        : '${material.formatShortDate(created)} $time';
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: colors.outlineVariant),
    );
    return Material(
      color: colors.surface,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => EntryDetail(saved: saved))),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 7, 12, 13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${l.added}: $creationDate',
                style: theme.textTheme.titleSmall!.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 5),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final (label, value, tone) in [
                    (l.mood, entry.mood.toString(), _ScoreTone.mood),
                    (l.energy, entry.energy.toString(), _ScoreTone.energy),
                    (l.anxiety, entry.anxiety.toString(), _ScoreTone.anxiety),
                    if (entry.focus != null)
                      (l.focus, entry.focus.toString(), _ScoreTone.focus),
                    if (entry.aggression != null)
                      (
                        l.aggression,
                        entry.aggression.toString(),
                        _ScoreTone.aggression,
                      ),
                    if (entry.sleepMinutes != null)
                      (
                        l.sleep,
                        _sleepDuration(l, entry.sleepMinutes!),
                        _ScoreTone.sleep,
                      ),
                  ])
                    _ScorePill(label: label, value: value, tone: tone),
                ],
              ),
              if (entry.note != null) ...[
                const SizedBox(height: 5),
                Text(
                  entry.note!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium!.copyWith(
                    fontStyle: FontStyle.italic,
                    height: 1.2,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ScorePill extends StatelessWidget {
  const _ScorePill({required this.label, required this.tone, this.value});

  final String label;
  final _ScoreTone tone;
  final String? value;

  @override
  Widget build(BuildContext context) {
    final colors = tone.colors(context);
    final textTheme = Theme.of(context).textTheme;
    final style = value == null
        ? textTheme.titleMedium!.copyWith(height: 1.15)
        : textTheme.bodySmall!;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.fill,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: value == null ? 11 : 9,
          vertical: 3,
        ),
        child: Text.rich(
          TextSpan(
            text: label,
            children: [
              if (value != null)
                TextSpan(
                  text: '  $value',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
            ],
          ),
          semanticsLabel: value == null ? label : '$label: $value',
          style: style.copyWith(color: colors.ink, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class _FormScoreTrackShape extends RectangularSliderTrackShape {
  const _FormScoreTrackShape();

  // Поднимаем шкалу внутри неизменной области касания высотой 48 dp.
  static const lift = 16.0;

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) => super.getPreferredRect(
    parentBox: parentBox,
    offset: offset - const Offset(0, lift),
    sliderTheme: sliderTheme,
    isEnabled: isEnabled,
    isDiscrete: isDiscrete,
  );
}

class _FormScoreTickMarkShape extends SliderTickMarkShape {
  const _FormScoreTickMarkShape(this.color);

  final Color color;
  static const _size = Size(1.25, 12);

  @override
  Size getPreferredSize({
    required SliderThemeData sliderTheme,
    required bool isEnabled,
  }) => _size;

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required Offset thumbCenter,
    required bool isEnabled,
    required TextDirection textDirection,
  }) {
    context.canvas.drawRect(
      Rect.fromCenter(center: center, width: _size.width, height: _size.height),
      Paint()..color = color,
    );
  }
}

class _FormScoreThumbShape extends RoundSliderThumbShape {
  const _FormScoreThumbShape(this.outline)
    : super(enabledThumbRadius: 8, elevation: 0, pressedElevation: 0);

  final Color outline;

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    if (sliderTheme.thumbColor != Colors.transparent) {
      context.canvas.drawCircle(
        center,
        enabledThumbRadius + 2,
        Paint()..color = outline,
      );
    }
    super.paint(
      context,
      center,
      activationAnimation: activationAnimation,
      enableAnimation: enableAnimation,
      isDiscrete: isDiscrete,
      labelPainter: labelPainter,
      parentBox: parentBox,
      sliderTheme: sliderTheme,
      textDirection: textDirection,
      value: value,
      textScaleFactor: textScaleFactor,
      sizeWithOverflow: sizeWithOverflow,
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
  final scorePointers = <int, TextEditingController>{};
  final startingScores = <TextEditingController>{};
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
    if (saving || saveUnknown) return;
    if (!formKey.currentState!.validate()) return;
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
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final material = MaterialLocalizations.of(context);
    Widget score(
      String label,
      TextEditingController controller,
      _ScoreTone tone, {
      bool required = false,
    }) {
      final shades = tone.colors(context);
      final number = int.tryParse(controller.text);
      final selected = number != null && number >= 0 && number <= 10;
      final fieldLabel = '$label (0–10)';
      final inactiveTrack = colors.onSurfaceVariant.withValues(alpha: 0.33);
      return FormField<String>(
        validator: (_) {
          if (controller.text.isEmpty) return required ? l.requiredScore : null;
          final score = int.tryParse(controller.text);
          if (score != null && score >= 0 && score <= 10) return null;
          return required ? l.requiredScore : l.optionalScore;
        },
        builder: (field) {
          void select(double value) {
            final text = value.round().toString();
            if (controller.text == text) return;
            setState(() {
              controller.text = text;
              dirty = true;
            });
            field.didChange(controller.text);
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _ScorePill(label: label, tone: tone),
                    ),
                  ),
                  if (!required && controller.text.isNotEmpty)
                    IconButton(
                      tooltip: material.clearButtonTooltip,
                      onPressed: saving
                          ? null
                          : () {
                              setState(() {
                                controller.clear();
                                dirty = true;
                              });
                              field.didChange('');
                            },
                      icon: const Icon(Icons.clear),
                    ),
                  Semantics(
                    label: fieldLabel,
                    child: SizedBox(
                      width: 48,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: shades.fill,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: const SizedBox(width: 39, height: 28),
                          ),
                          TextFormField(
                            key: ValueKey(fieldLabel),
                            controller: controller,
                            enabled: !saving,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: shades.ink,
                              fontSize: 21,
                              fontWeight: FontWeight.w800,
                            ),
                            decoration: InputDecoration(
                              hintText: '—',
                              hintStyle: TextStyle(color: shades.ink),
                              isDense: true,
                              constraints: const BoxConstraints(minHeight: 48),
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 8,
                              ),
                              border: InputBorder.none,
                              focusedBorder: OutlineInputBorder(
                                borderSide: BorderSide(color: colors.primary),
                                borderRadius: BorderRadius.circular(9),
                              ),
                            ),
                            onChanged: (value) {
                              setState(() => dirty = true);
                              field.didChange(value);
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(
                height: 48,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    SliderTheme(
                      data: SliderThemeData(
                        trackHeight: 3,
                        trackShape: const _FormScoreTrackShape(),
                        tickMarkShape: _FormScoreTickMarkShape(colors.outline),
                        thumbShape: _FormScoreThumbShape(
                          theme.brightness == Brightness.light
                              ? colors.onPrimary
                              : colors.surface,
                        ),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 12,
                        ),
                        activeTrackColor: selected
                            ? shades.track
                            : inactiveTrack,
                        inactiveTrackColor: inactiveTrack,
                        thumbColor: selected
                            ? shades.track
                            : Colors.transparent,
                      ),
                      child: Listener(
                        onPointerDown: (event) {
                          scorePointers[event.pointer] = controller;
                        },
                        onPointerUp: (event) {
                          scorePointers.remove(event.pointer);
                        },
                        onPointerCancel: (event) {
                          // При отмене держим указатель до вызова Slider.
                          Future.microtask(
                            () => scorePointers.remove(event.pointer),
                          );
                        },
                        child: Slider(
                          padding: const EdgeInsets.symmetric(horizontal: 15),
                          value: selected ? number.toDouble() : 5,
                          min: 0,
                          max: 10,
                          divisions: 10,
                          label: label,
                          showValueIndicator: ShowValueIndicator.never,
                          semanticFormatterCallback: (value) =>
                              !selected && value == 5
                              ? l.scoreUnset
                              : value.round().toString(),
                          onChangeStart: saving
                              ? null
                              : (_) {
                                  if (!scorePointers.containsValue(
                                    controller,
                                  )) {
                                    return;
                                  }
                                  // Первый onChanged может прийти до победы жеста.
                                  startingScores.add(controller);
                                  Future.microtask(
                                    () => startingScores.remove(controller),
                                  );
                                },
                          onChanged: saving
                              ? null
                              : (value) {
                                  if (!startingScores.contains(controller)) {
                                    select(value);
                                  }
                                },
                          onChangeEnd: saving
                              ? null
                              : (value) {
                                  // Slider завершает и отменённый жест до отпускания.
                                  if (!scorePointers.containsValue(
                                    controller,
                                  )) {
                                    select(value);
                                  }
                                },
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: IgnorePointer(
                        child: ExcludeSemantics(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(
                              4,
                              0,
                              4,
                              _FormScoreTrackShape.lift,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                for (var i = 0; i <= 10; i++)
                                  SizedBox(
                                    width: 22,
                                    child: Text(
                                      '$i',
                                      textAlign: TextAlign.center,
                                      textScaler: MediaQuery.textScalerOf(
                                        context,
                                      ).clamp(maxScaleFactor: 1.3),
                                      style: TextStyle(
                                        color: colors.onSurfaceVariant,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (field.hasError)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      field.errorText!,
                      style: theme.textTheme.bodySmall!.copyWith(
                        color: colors.error,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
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
        body: SafeArea(
          top: false,
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: colors.onPrimaryContainer,
                        backgroundColor: colors.primaryContainer,
                        minimumSize: const Size(48, 28),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                        textStyle: theme.textTheme.labelLarge!.copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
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
                      icon: const Icon(Icons.calendar_today, size: 17),
                      label: Text(
                        _entryDay(context, date),
                        semanticsLabel:
                            '${l.date}: ${_entryDay(context, date)}',
                      ),
                    ),
                  ),
                  const SizedBox(height: 1),
                  Semantics(
                    header: true,
                    child: Text(
                      l.formTitle,
                      style: theme.textTheme.headlineMedium!.copyWith(
                        fontSize: 32,
                        fontWeight: FontWeight.w800,
                        height: 1.1,
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    l.formSubtitle,
                    style: theme.textTheme.bodyLarge!.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  score(l.mood, mood, _ScoreTone.mood, required: true),
                  score(l.energy, energy, _ScoreTone.energy, required: true),
                  score(l.anxiety, anxiety, _ScoreTone.anxiety, required: true),
                  const SizedBox(height: 5),
                  score(l.focus, focus, _ScoreTone.focus),
                  score(l.aggression, aggression, _ScoreTone.aggression),
                  const SizedBox(height: 10),
                  Text(l.sleep, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: hours,
                          enabled: !saving,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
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
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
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
                  const SizedBox(height: 9),
                  Text(
                    l.note,
                    style: theme.textTheme.titleSmall!.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Semantics(
                    label: l.note,
                    child: TextFormField(
                      key: ValueKey(l.note),
                      controller: note,
                      enabled: !saving,
                      minLines: 2,
                      maxLines: null,
                      style: theme.textTheme.bodyLarge!.copyWith(height: 1.1),
                      keyboardType: TextInputType.multiline,
                      onChanged: (_) => dirty = true,
                      decoration: InputDecoration(
                        hintText: l.noteHint,
                        hintStyle: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontStyle: FontStyle.italic,
                        ),
                        filled: true,
                        fillColor: colors.surfaceContainer,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(11),
                          borderSide: BorderSide(color: colors.outlineVariant),
                        ),
                      ),
                    ),
                  ),
                  if (saveError)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Text(
                        l.saveError,
                        style: TextStyle(color: colors.error),
                      ),
                    ),
                  if (saveUnknown) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Text(
                        l.saveUnknown,
                        style: TextStyle(color: colors.error),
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
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: saving || saveUnknown ? null : _save,
                    child: Text(l.save),
                  ),
                ],
              ),
            ),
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
                : _sleepDuration(l, entry.sleepMinutes!),
          ),
          Text(l.note, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(entry.note ?? '—', softWrap: true),
        ],
      ),
    );
  }
}
