import 'dart:convert';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/activities/activity_schema.dart';
import 'package:goodmood_mobile/scales/diary_scale_schema.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/l10n/app_localizations.dart';
import 'package:goodmood_mobile/portability/portability_screen.dart';
import 'package:goodmood_mobile/portability/mobile_backup.dart';
import 'package:goodmood_mobile/scales/diary_scale.dart';
import 'package:goodmood_mobile/scales/diary_scale_catalog.dart';

const _customScaleId = 'custom-123456789abcdef0123456789abcdef0';

class _ScaleCatalog implements DiaryScaleCatalog {
  @override
  Future<List<DiaryScale>> readAll() async => const [
    DiaryScale(
      id: 'mood',
      name: null,
      isRequired: true,
      color: 0xff123456,
      marker: ScaleMarker.circle,
      contribution: ScaleContribution.direct,
      isEnabled: true,
      position: 0,
    ),
    DiaryScale(
      id: _customScaleId,
      name: 'Synthetic scale',
      isRequired: false,
      color: 0xff123456,
      marker: ScaleMarker.diamond,
      contribution: ScaleContribution.none,
      isEnabled: false,
      position: 1,
    ),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Repository implements EntryRepository {
  int archiveReads = 0;
  final items = <LegacyArchiveItem>[];
  final contents = <String, Map<String, Object?>>{};
  SavedEntry? entry;
  String? entryKey;
  int restores = 0;
  bool hasUserData = true;
  @override
  final DiaryScaleCatalog scaleCatalog = _ScaleCatalog();
  @override
  Future<MobileRestorePreview> previewMobileRestore(
    MobileBackup backup,
  ) async => MobileRestorePreview(hasUserData: hasUserData);
  @override
  Future<MobileBackup> createMobileBackup({
    required Future<Uint8List> Function(Uint8List, LegacyIdentity) openArchive,
  }) async => backup();
  @override
  Future<bool> restoreMobileBackup(
    MobileBackup backup, {
    MobileBackup? safetyCopy,
    required Future<Uint8List> Function(Uint8List, LegacyIdentity) sealArchive,
  }) async {
    restores++;
    return true;
  }

  MobileBackup backup() => MobileBackup(
    tables: {
      for (final name in MobileBackup.tableColumns.keys) name: [],
      'preferences': [
        {'id': 1, 'language': 'system', 'theme': 'system'},
      ],
      'reminder_settings': [
        for (var i = 0; i < 4; i++) {'slot': i, 'minute': null, 'enabled': 0},
      ],
      'activity_groups': ActivitySchema.starterGroupRows,
      'activities': ActivitySchema.starterActivityRows,
      // Снимок обязан содержать ровно одну закреплённую строку «Состояния».
      'diary_scales': DiaryScaleSchema.starterRows,
    },
    archive: [],
  );
  @override
  Future<List<LegacyArchiveItem>> listLegacyArchive({
    String? table,
    int limit = 50,
    int offset = 0,
    LegacyIdentity? parent,
  }) async {
    archiveReads++;
    return items
        .where(
          (item) =>
              (table == null || item.identity.table == table) &&
              (parent == null ||
                  (item.identity.sourceId == parent.sourceId &&
                      item.identity.ownerId == parent.ownerId &&
                      item.groupKey == parent.key)),
        )
        .skip(offset)
        .take(limit)
        .toList();
  }

  @override
  Future<Uint8List?> readLegacyArchive(LegacyIdentity id) async =>
      Uint8List.fromList(
        utf8.encode(jsonEncode(contents['${id.table}:${id.key}'])),
      );
  @override
  Future<LegacyImportStatus> lookupLegacyEntry(LegacyIdentity id) async =>
      LegacyImportStatus(
        id,
        entry == null || id.table != 'entries' || id.key != entryKey
            ? LegacyDisposition.deleted
            : LegacyDisposition.unchanged,
        entry?.id,
      );
  @override
  Future<SavedEntry?> readById(int id) async => entry?.id == id ? entry : null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dev.goodmood.app/portability');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late _Repository repository;
  setUp(() {
    repository = _Repository();
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<void> showScreen(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    Brightness brightness = Brightness.light,
  }) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: ThemeData(brightness: brightness, useMaterial3: true),
        home: PortabilityScreen(repository: repository),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openCategory(WidgetTester tester, String category) async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'authorizeArchive') return true;
      if (call.method == 'openArchive') return call.arguments['bytes'];
      return null;
    });
    await showScreen(tester);
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unlock archive'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(category));
    await tester.pumpAndSettle();
    await tester.tap(find.text(category));
    await tester.pumpAndSettle();
  }

  Map<String, Object?> document(
    Map<String, Object?> values, [
    Map<String, Object?> links = const {},
  ]) => {'version': 1, 'values': values, 'links': links};

  for (final locale in [const Locale('en'), const Locale('ru')]) {
    for (final brightness in Brightness.values) {
      testWidgets('360dp $locale $brightness renders data and archive', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        messenger.setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'authorizeArchive') return true;
          return null;
        });
        await showScreen(tester, locale: locale, brightness: brightness);
        final ru = locale.languageCode == 'ru';
        expect(find.text(ru ? 'Данные' : 'Data'), findsOneWidget);
        await tester.tap(find.text(ru ? 'Архив' : 'Archive'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(ru ? 'Открыть архив' : 'Unlock archive'));
        await tester.pumpAndSettle();
        await tester.drag(find.byType(ListView), const Offset(0, -300));
        await tester.pumpAndSettle();
        expect(
          find.text(ru ? 'Периоды состояния' : 'State periods'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('denied authentication keeps the archive locked', (tester) async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'authorizeArchive') {
        throw PlatformException(code: 'auth_cancelled');
      }
      return null;
    });
    await showScreen(tester);
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unlock archive'));
    await tester.pumpAndSettle();
    expect(
      find.text('Archive is locked. Authenticate with your device to open it.'),
      findsOneWidget,
    );
    expect(repository.archiveReads, 0);
  });

  testWidgets('file picker cancellation never asks for a password', (
    tester,
  ) async {
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => call.method == 'chooseTransfer' ? false : null,
    );
    await showScreen(tester);
    await tester.tap(find.text('Import legacy file'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose encrypted file'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
  });

  for (final code in ['backup_version', 'backup_invalid', 'backup_size']) {
    testWidgets('$code backup never restores', (tester) async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'chooseBackup') return true;
        if (call.method == 'readBackup') {
          expect(call.arguments, isNull);
          throw PlatformException(code: code);
        }
        return null;
      });
      await showScreen(tester);
      await tester.tap(find.text('Restore backup'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.text('Choose and check backup file'));
      await tester.pumpAndSettle();
      expect(
        find.text(switch (code) {
          'backup_size' =>
            'The backup exceeds the supported size. No data was changed.',
          'backup_version' =>
            'This backup format version is not supported. No data was changed.',
          _ => 'The backup is invalid. No data was changed.',
        }),
        findsOneWidget,
      );
      expect(repository.restores, 0);
    });
  }

  testWidgets('cancelled backup selection does not read or restore', (
    tester,
  ) async {
    var reads = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'chooseBackup') return false;
      if (call.method == 'readBackup') reads++;
      return null;
    });
    await showScreen(tester);
    await tester.tap(find.text('Restore backup'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose and check backup file'));
    await tester.pumpAndSettle();
    expect(reads, 0);
    expect(find.byType(TextField), findsNothing);
    expect(repository.restores, 0);
  });

  testWidgets(
    'unsupported inner backup version never reaches restore preview',
    (tester) async {
      final raw = jsonDecode(
        utf8.decode(repository.backup().encode()),
      ) as Map<String, dynamic>;
      raw['version'] = MobileBackup.formatVersion + 1;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'chooseBackup') return true;
        if (call.method == 'readBackup') {
          return Uint8List.fromList(utf8.encode(jsonEncode(raw)));
        }
        return null;
      });
      await showScreen(tester);
      await tester.tap(find.text('Restore backup'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose and check backup file'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'This backup format version is not supported. No data was changed.',
        ),
        findsOneWidget,
      );
      expect(find.text('Backup contents'), findsNothing);
      expect(repository.restores, 0);
    },
  );

  testWidgets(
    'ordinary backup warns before picker and writes without password',
    (tester) async {
      var writes = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'createBackup') {
          expect(
            find.textContaining('not encrypted or password-protected'),
            findsOneWidget,
          );
          return true;
        }
        if (call.method == 'writeBackup') {
          expect((call.arguments as Map).keys, ['bytes']);
          expect(call.arguments['bytes'], isA<Uint8List>());
          writes++;
        }
        return null;
      });
      await showScreen(tester);
      await tester.tap(find.text('Create backup'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining(
          'Anyone with the file can read your notes and archive, '
          'personal group, activity and scale names, activity choices, and scale ratings.',
        ),
        findsOneWidget,
      );
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.text('Save backup'));
      await tester.pumpAndSettle();
      expect(writes, 1);
      expect(find.text('Backup saved.'), findsOneWidget);
    },
  );

  testWidgets('cancelled safety copy cannot proceed to replacement', (
    tester,
  ) async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'chooseBackup') return true;
      if (call.method == 'readBackup') return repository.backup().encode();
      if (call.method == 'createBackup') return false;
      return null;
    });
    await showScreen(tester);
    await tester.tap(find.text('Restore backup'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose and check backup file'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining(
        'Anyone with the file can read your notes and archive, '
        'personal group, activity and scale names, activity choices, and scale ratings.',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('do not overwrite the backup to restore'),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('Save and verify safety copy'));
    await tester.tap(find.text('Save and verify safety copy'));
    await tester.pumpAndSettle();
    expect(find.text('Safety copy saved and verified.'), findsNothing);
    expect(find.text('Replace all current data?'), findsNothing);
    expect(repository.restores, 0);
  });

  for (final matches in [false, true]) {
    testWidgets(
      'safety copy ${matches ? 'verifies' : 'rejects different readback'}',
      (tester) async {
        Uint8List? written;
        var reads = 0;
        messenger.setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'chooseBackup') return true;
          if (call.method == 'createBackup') {
            expect(call.arguments, {'safety': true});
            expect(
              find.textContaining('not encrypted or password-protected'),
              findsOneWidget,
            );
            return true;
          }
          if (call.method == 'writeBackup') {
            expect((call.arguments as Map).keys, ['bytes']);
            written = call.arguments['bytes'] as Uint8List;
          }
          if (call.method == 'readBackup') {
            expect(call.arguments, isNull);
            reads++;
            if (reads == 1) return repository.backup().encode();
            return matches ? written : Uint8List.fromList([0]);
          }
          return null;
        });
        await showScreen(tester);
        await tester.tap(find.text('Restore backup'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Choose and check backup file'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Save and verify safety copy'));
        await tester.tap(find.text('Save and verify safety copy'));
        await tester.pumpAndSettle();
        expect(reads, 2);
        expect(
          find.text('Safety copy saved and verified.'),
          matches ? findsOneWidget : findsNothing,
        );
        if (!matches) {
          expect(
            find.text(
              'The safety copy could not be verified. No data was changed.',
            ),
            findsOneWidget,
          );
          expect(repository.restores, 0);
        }
      },
    );
  }

  testWidgets('committed restore returns changed when closing Data', (
    tester,
  ) async {
    repository.hasUserData = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'chooseBackup') return true;
      if (call.method == 'readBackup') return repository.backup().encode();
      return null;
    });
    bool? result;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await Navigator.push<bool>(
                context,
                MaterialPageRoute(
                  builder: (_) => PortabilityScreen(repository: repository),
                ),
              );
            },
            child: const Text('Open data'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open data'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore backup'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose and check backup file'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.widgetWithText(FilledButton, 'Restore backup'),
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Restore backup'));
    await tester.pumpAndSettle();
    expect(find.text('Replace all current data?'), findsOneWidget);
    await tester.tap(find.text('Replace data'));
    await tester.pumpAndSettle();
    expect(find.text('Backup restored.'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('chat sessions stay separated by source and owner', (
    tester,
  ) async {
    repository.items.addAll([
      const LegacyArchiveItem(
        LegacyIdentity('source-a', 1, 'ai_chat_messages', '1'),
        null,
        null,
        'session',
      ),
      const LegacyArchiveItem(
        LegacyIdentity('source-b', 1, 'ai_chat_messages', '2'),
        null,
        null,
        'session',
      ),
      const LegacyArchiveItem(
        LegacyIdentity('source-a', 1, 'ai_chat_messages', '3'),
        null,
        null,
        'session',
      ),
      const LegacyArchiveItem(
        LegacyIdentity('source-a', 2, 'ai_chat_messages', '4'),
        null,
        null,
        'session',
      ),
    ]);
    await openCategory(tester, 'Historical messages');
    expect(
      find.text('Session ID: session · Source ID: source-a · Owner ID: 1'),
      findsOneWidget,
    );
    expect(
      find.text('Session ID: session · Source ID: source-b · Owner ID: 1'),
      findsOneWidget,
    );
    expect(
      find.text('Session ID: session · Source ID: source-a · Owner ID: 2'),
      findsOneWidget,
    );
    expect(
      tester.getTopLeft(find.text('Historical messages · 1')).dy,
      lessThan(tester.getTopLeft(find.text('Historical messages · 3')).dy),
    );
  });

  testWidgets('medication snapshot distinguishes missing and recorded logs', (
    tester,
  ) async {
    repository.items.addAll([
      const LegacyArchiveItem(
        LegacyIdentity('source', 1, 'medications', '1'),
        null,
        null,
      ),
      const LegacyArchiveItem(
        LegacyIdentity('source', 1, 'medication_logs', '2'),
        null,
        null,
        '1',
      ),
    ]);
    repository.contents['medications:1'] = document({
      'schedule': '["08:00","20:00"]',
    });
    repository.contents['medication_logs:2'] = document({
      'log_date': '2020-01-02',
      'scheduled_time': '08:00',
      'status': 'skipped',
    });
    await openCategory(tester, 'Medications');
    await tester.tap(find.text('Medications · 1'));
    await tester.pumpAndSettle();
    expect(find.text('08:00: Recorded; see dated logs'), findsOneWidget);
    expect(find.text('20:00: Unknown'), findsOneWidget);
    await tester.ensureVisible(find.text('Medication logs'));
    await tester.tap(find.text('Medication logs'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Medication logs · 2'));
    await tester.pumpAndSettle();
    expect(find.text('skipped'), findsOneWidget);
    expect(find.text('2020-01-02'), findsOneWidget);
  });

  testWidgets('invalid schedule stays raw without invented slots', (
    tester,
  ) async {
    repository.items.add(
      const LegacyArchiveItem(
        LegacyIdentity('source', 1, 'medications', '1'),
        null,
        null,
      ),
    );
    repository.contents['medications:1'] = document({'schedule': '["25:00"]'});
    await openCategory(tester, 'Medications');
    await tester.tap(find.text('Medications · 1'));
    await tester.pumpAndSettle();
    expect(find.text('["25:00"]'), findsOneWidget);
    expect(find.text('Current schedule snapshot'), findsNothing);
  });

  testWidgets('linked diary detail stays protected and read only', (
    tester,
  ) async {
    repository.items.add(
      const LegacyArchiveItem(
        LegacyIdentity('source', 1, 'insights', '1'),
        null,
        '2',
      ),
    );
    repository.contents['insights:1'] = document({}, {
      'entry_id': {'id': 2, 'resolved': true},
    });
    repository.entry = SavedEntry(
      id: 42,
      createdAt: null,
      entry: Entry(
        date: DateTime(2020, 1, 2),
        ratings: {'mood': 5, _customScaleId: 0},
        note: 'synthetic diary note',
      ),
    );
    repository.entryKey = '2';
    await openCategory(tester, 'Insights');
    await tester.tap(find.text('Insights · 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show linked diary entry'));
    await tester.pumpAndSettle();
    expect(find.text('Synthetic scale: 0'), findsOneWidget);
    expect(find.text('Note: synthetic diary note'), findsOneWidget);
    for (final state in ['inactive', 'hidden', 'paused']) {
      await messenger.handlePlatformMessage(
        'flutter/lifecycle',
        const StringCodec().encodeMessage('AppLifecycleState.$state'),
        (_) {},
      );
    }
    await tester.pump();
    expect(find.text('Note: synthetic diary note'), findsNothing);
    expect(find.text('Synthetic scale: 0'), findsNothing);
    expect(
      find.text('Archive is locked. Authenticate with your device to open it.'),
      findsOneWidget,
    );
    for (final state in ['hidden', 'inactive', 'resumed']) {
      await messenger.handlePlatformMessage(
        'flutter/lifecycle',
        const StringCodec().encodeMessage('AppLifecycleState.$state'),
        (_) {},
      );
    }
  });

  testWidgets('historical insight keeps its text, label and entry link', (
    tester,
  ) async {
    repository.items.add(
      const LegacyArchiveItem(
        LegacyIdentity('source', 1, 'insights', '1'),
        null,
        '2',
      ),
    );
    repository.contents['insights:1'] = document(
      {
        'id': 1,
        'user_id': 1,
        'context': 'synthetic context',
        'category': 'pattern',
        'advice_to_self': 'synthetic advice',
        'identity': 'synthetic identity',
        'state_label': 'low',
        'entry_id': 2,
        'created_at': '2020-01-02',
      },
      {
        'entry_id': {'id': 2, 'resolved': true},
      },
    );
    repository.entry = SavedEntry(
      id: 2,
      createdAt: null,
      entry: Entry(
        date: DateTime(2020, 1, 2),
        ratings: {'mood': 5},
        note: 'synthetic diary note',
      ),
    );
    repository.entryKey = '2';
    await openCategory(tester, 'Insights');
    await tester.tap(find.text('Insights · 1'));
    await tester.pumpAndSettle();
    expect(find.text('synthetic context'), findsOneWidget);
    expect(find.text('synthetic advice'), findsOneWidget);
    expect(find.text('low'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(find.text('Show linked diary entry'), findsOneWidget);
  });

  testWidgets('archived state period keeps its dates and open end', (
    tester,
  ) async {
    repository.items.add(
      const LegacyArchiveItem(
        LegacyIdentity('source', 1, 'state_periods', '10'),
        null,
        null,
      ),
    );
    repository.contents['state_periods:10'] = document({
      'id': 10,
      'user_id': 1,
      'label': 'low',
      'started_at': '2020-01-02',
      'ended_at': null,
      'notes': 'synthetic period note',
      'created_at': '2020-01-02T10:00:00+02:00',
    });
    await openCategory(tester, 'State periods');
    await tester.tap(find.text('State periods · 10'));
    await tester.pumpAndSettle();
    expect(find.text('2020-01-02'), findsOneWidget);
    expect(find.text('Not provided'), findsOneWidget);
    expect(find.text('synthetic period note'), findsOneWidget);
  });

  testWidgets(
    'archived notification snapshot is shown with its recorded state',
    (tester) async {
      repository.items.add(
        const LegacyArchiveItem(
          LegacyIdentity('source', 1, 'user_notification_settings', 'morning'),
          null,
          null,
        ),
      );
      repository.contents['user_notification_settings:morning'] = document({
        'user_id': 1,
        'slot': 'morning',
        'enabled': 1,
        'time': '08:00',
        'last_summary_date': null,
        'last_slot_shown': '2020-01-02',
      });
      await openCategory(tester, 'Notification preferences');
      await tester.tap(find.text('Notification preferences · morning'));
      await tester.pumpAndSettle();
      expect(find.text('Yes'), findsOneWidget);
      expect(find.text('08:00'), findsOneWidget);
      expect(find.text('2020-01-02'), findsOneWidget);
      expect(find.text('Not provided'), findsOneWidget);
    },
  );
}
