import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../entries/entry.dart';
import '../entries/entry_repository.dart';
import '../entries/state_label_field.dart';
import '../l10n/app_localizations.dart';
import '../scales/diary_scale.dart';
import '../scales/diary_scale_presentation.dart';
import 'legacy_payload.dart';
import 'mobile_backup_screen.dart';

const _channel = MethodChannel('dev.goodmood.app/portability');

Uint8List _context(LegacyIdentity id) => Uint8List.fromList(
  utf8.encode(jsonEncode([id.sourceId, id.ownerId, id.table, id.key])),
);

Future<Uint8List> _crypt(
  String method,
  Uint8List bytes,
  LegacyIdentity id, {
  bool allowCreate = false,
}) async {
  final result = await _channel.invokeMethod<Uint8List>(method, {
    'bytes': bytes,
    'context': _context(id),
    'allowCreate': allowCreate,
  });
  if (result == null) throw StateError('channel');
  return result;
}

class PortabilityScreen extends StatefulWidget {
  const PortabilityScreen({
    super.key,
    required this.repository,
    this.backupEnabled = true,
  });
  final EntryRepository repository;
  final bool backupEnabled;
  @override
  State<PortabilityScreen> createState() => _PortabilityScreenState();
}

class _PortabilityScreenState extends State<PortabilityScreen>
    with WidgetsBindingObserver {
  final password = TextEditingController();
  bool busy = false,
      selected = false,
      consent = false,
      changed = false,
      unlocked = false;
  bool conflict = false, error = false, done = false;
  int generation = 0;
  bool authenticating = false;
  Timer? lockTimer;
  Completer<void>? resumed;
  String? failure;
  int importedCount = 0, skippedCount = 0;
  bool preparing = false;
  String page = 'home';
  LegacyPayload? payload;
  List<LegacyImportRow>? prepared;
  List<LegacyImportStatus>? statuses;
  String? category;
  final items = <LegacyArchiveItem>[];
  Map<String, dynamic>? detail;
  LegacyArchiveItem? detailItem;
  String? linkState;
  ({SavedEntry saved, List<DiaryScale> scales})? linkedEntry;
  bool showEntry = false;
  List<String>? scheduleSlots;
  final recordedSlots = <String>{};
  LegacyArchiveItem? medicationItem;
  Map<String, dynamic>? medicationDetail;
  String? relatedTable;
  final relatedItems = <LegacyArchiveItem>[];
  bool relatedMore = false;
  bool more = false;
  AppLocalizations get l => AppLocalizations.of(context)!;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    password.dispose();
    lockTimer?.cancel();
    _channel.invokeMethod<void>('forgetTransfer').ignore();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && resumed?.isCompleted == false) {
      resumed!.complete();
    }
    if (state != AppLifecycleState.resumed && !authenticating) password.clear();
    if (state != AppLifecycleState.resumed &&
        !authenticating &&
        (unlocked || payload != null || (busy && page == 'import'))) {
      generation++;
      lockTimer?.cancel();
      setState(() {
        unlocked = false;
        detail = null;
        detailItem = null;
        linkedEntry = null;
        medicationDetail = null;
        medicationItem = null;
        scheduleSlots = null;
        recordedSlots.clear();
        items.clear();
        relatedItems.clear();
        category = null;
        payload = null;
        prepared = null;
        statuses = null;
        consent = false;
        if (page != 'import') page = 'archive';
      });
    }
  }

  void close() {
    if (!busy) Navigator.of(context).pop(changed);
  }

  void resetError() {
    error = false;
    conflict = false;
    done = false;
    failure = null;
  }

  Future<void> openBackup({required bool restore}) async {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            MobileBackupScreen(repository: widget.repository, restore: restore),
      ),
    );
    if (mounted && result == true) setState(() => changed = true);
  }

  Future<bool> authorize() async {
    authenticating = true;
    resumed = Completer<void>();
    try {
      final ok = await _channel.invokeMethod<bool>('authorizeArchive') ?? false;
      if (!ok) return false;
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        try {
          await resumed!.future.timeout(const Duration(seconds: 5));
        } on TimeoutException {
          return false;
        }
      }
      return mounted &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    } finally {
      resumed = null;
      authenticating = false;
    }
  }

  Future<void> choose() async {
    setState(() {
      busy = true;
      resetError();
      selected = false;
      payload = null;
      prepared = null;
      statuses = null;
      consent = false;
    });
    password.clear();
    try {
      await _channel.invokeMethod<void>('forgetTransfer');
      final result =
          await _channel.invokeMethod<bool>('chooseTransfer') ?? false;
      if (mounted) setState(() => selected = result);
    } catch (_) {
      if (mounted) setState(() => error = true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> readFile() async {
    setState(() {
      busy = true;
      resetError();
    });
    preparing = true;
    final token = generation;
    try {
      final secret = password.text;
      password.clear();
      if (!await authorize() || token != generation) return;
      final bytes = await _channel.invokeMethod<Uint8List>('readTransfer', {
        'password': secret,
      });
      if (bytes == null) throw StateError('channel');
      final parsed = LegacyPayload.parse(bytes);
      final existing = await widget.repository.listLegacyArchive(limit: 1);
      if (existing.isNotEmpty) {
        final id = existing.single.identity;
        final sealed = await widget.repository.readLegacyArchive(id);
        if (sealed == null) throw StateError('archive');
        await _crypt('openArchive', sealed, id);
      }
      final rows = <LegacyImportRow>[];
      for (final table in parsed.tables.entries) {
        for (final row in table.value) {
          if (token != generation) return;
          final v = row.values;
          final key = table.key == 'user_ai_settings'
              ? '${parsed.ownerId}'
              : table.key == 'user_notification_settings'
              ? v['slot'] as String
              : '${v['id']}';
          final id = LegacyIdentity(
            parsed.sourceId,
            parsed.ownerId,
            table.key,
            key,
          );
          if (table.key == 'entries') {
            final current = await widget.repository.lookupLegacyEntry(id);
            if (current.disposition == LegacyDisposition.deleted) {
              throw const LegacyImportException('deleted');
            }
          }
          final sorted = Map.fromEntries(
            v.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
          );
          final hash = sha256
              .convert(utf8.encode(jsonEncode(sorted)))
              .toString();
          final previous = await widget.repository.readLegacyArchive(id);
          Uint8List? sealed;
          if (previous != null) {
            final old = jsonDecode(
              utf8.decode(await _crypt('openArchive', previous, id)),
            );
            if (old is! Map || old['version'] != 1 || old['hash'] != hash) {
              throw const LegacyImportException('conflict');
            }
          } else {
            final values = Map<String, Object?>.from(v);
            if (table.key == 'entries') {
              for (final field in [
                'date',
                'mood_score',
                'energy',
                'anxiety',
                'focus',
                'aggression',
                'sleep_hours',
                'note',
                'created_at',
              ]) {
                values.remove(field);
              }
              if (row.sleep?.originalHours != null) {
                values['sleep_hours'] = row.sleep!.originalHours;
              }
              if (row.createdAtUtc != null) {
                values['created_at'] = v['created_at'];
              }
            }
            final links = row.links.map(
              (k, value) => MapEntry(k, {
                'table': value.table,
                'id': value.sourceId,
                'resolved': value.resolved,
              }),
            );
            sealed = await _crypt(
              'sealArchive',
              Uint8List.fromList(
                utf8.encode(
                  jsonEncode({
                    'version': 1,
                    'hash': hash,
                    'values': values,
                    'links': links,
                  }),
                ),
              ),
              id,
              allowCreate: existing.isEmpty,
            );
          }
          final entry = table.key == 'entries' ? row.toEntry() : null;
          rows.add(
            LegacyImportRow(
              identity: id,
              expectedCiphertext: previous,
              ciphertext: sealed,
              entry: entry,
              createdAt: row.createdAtUtc,
              historicalCreatedAt:
                  table.key == 'entries' && row.createdAtUtc == null
                  ? v['created_at'] as String
                  : null,
              relatedEntryKey: row.links['entry_id']?.sourceId.toString(),
              groupKey: table.key == 'ai_chat_messages'
                  ? v['session_id']?.toString()
                  : const {
                      'medication_logs',
                      'medication_dose_changes',
                    }.contains(table.key)
                  ? v['medication_id']?.toString()
                  : null,
            ),
          );
        }
      }
      if (token != generation) return;
      final result = await widget.repository.previewLegacyImport(rows);
      if (token != generation) return;
      if (result.any((s) => s.disposition == LegacyDisposition.deleted)) {
        throw const LegacyImportException('deleted');
      }
      if (result.any((s) => s.disposition == LegacyDisposition.conflict)) {
        throw const LegacyImportException('conflict');
      }
      if (mounted) {
        setState(() {
          payload = parsed;
          prepared = rows;
          statuses = result;
        });
      }
    } on LegacyImportException catch (e) {
      if (mounted) {
        setState(() {
          failure = {'conflict', 'deleted'}.contains(e.code) ? e.code : 'error';
        });
      }
    } on LegacyPayloadException catch (e) {
      if (mounted) {
        setState(() {
          failure = e.code == 'size'
              ? 'size'
              : e.code == 'version'
              ? 'version'
              : 'invalid';
        });
      }
    } on PlatformException catch (e) {
      if (mounted) {
        setState(
          () => failure = switch (e.code) {
            'auth_required' ||
            'auth_cancelled' ||
            'screen_lock_required' => 'auth',
            'transfer_too_large' => 'size',
            'transfer_version' => 'version',
            'transfer_auth_failed' => 'password',
            'invalid_transfer' => 'invalid',
            _ => 'error',
          },
        );
      }
    } catch (_) {
      if (mounted) setState(() => error = true);
    } finally {
      preparing = false;
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> importFile() async {
    final rows = prepared;
    if (rows == null || !consent) return;
    setState(() {
      busy = true;
      resetError();
    });
    try {
      final result = await widget.repository.importLegacyBatch(rows);
      if (mounted) {
        setState(() {
          changed = true;
          done = true;
          importedCount = result
              .where((s) => s.disposition == LegacyDisposition.newItem)
              .length;
          skippedCount = result
              .where((s) => s.disposition == LegacyDisposition.unchanged)
              .length;
          payload = null;
          prepared = null;
          statuses = null;
          selected = false;
        });
      }
      _channel.invokeMethod<void>('forgetTransfer').ignore();
    } on LegacyImportException catch (e) {
      if (mounted) {
        setState(() {
          failure = {'conflict', 'deleted'}.contains(e.code) ? e.code : 'error';
        });
      }
    } catch (_) {
      if (mounted) setState(() => error = true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> unlock() async {
    setState(() {
      busy = true;
      resetError();
    });
    try {
      final ok = await authorize();
      if (mounted && ok) {
        setState(() {
          unlocked = true;
          page = 'archive';
        });
        lockTimer?.cancel();
        lockTimer = Timer(const Duration(seconds: 55), () {
          if (!mounted) return;
          generation++;
          setState(() {
            unlocked = false;
            detail = null;
            detailItem = null;
            linkedEntry = null;
            medicationDetail = null;
            medicationItem = null;
            scheduleSlots = null;
            recordedSlots.clear();
            items.clear();
            relatedItems.clear();
            category = null;
            page = 'archive';
          });
        });
      }
    } on PlatformException catch (e) {
      if (mounted) {
        setState(
          () => failure =
              {
                'auth_required',
                'auth_cancelled',
                'screen_lock_required',
              }.contains(e.code)
              ? 'auth'
              : 'error',
        );
      }
    } catch (_) {
      if (mounted) setState(() => error = true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> loadCategory(String name, {bool append = false}) async {
    final token = generation;
    setState(() {
      busy = true;
      resetError();
      if (!append) {
        category = name;
        items.clear();
      }
    });
    try {
      final result = await widget.repository.listLegacyArchive(
        table: name,
        offset: append ? items.length : 0,
      );
      if (mounted && unlocked && token == generation) {
        setState(() {
          items.addAll(result);
          more = result.length == 50;
          page = 'list';
        });
      }
    } catch (_) {
      if (mounted && unlocked && token == generation) {
        setState(() {
          unlocked = false;
          items.clear();
          relatedItems.clear();
          detail = null;
          detailItem = null;
          linkedEntry = null;
          medicationDetail = null;
          medicationItem = null;
          scheduleSlots = null;
          recordedSlots.clear();
          category = null;
          page = 'archive';
          error = true;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> loadRelated(String table, {bool append = false}) async {
    final token = generation;
    final parent = detailItem!.identity;
    setState(() {
      busy = true;
      if (!append) {
        medicationItem = detailItem;
        medicationDetail = detail;
        relatedTable = table;
        relatedItems.clear();
      }
    });
    try {
      final result = await widget.repository.listLegacyArchive(
        table: table,
        parent: parent,
        offset: append ? relatedItems.length : 0,
      );
      if (mounted && unlocked && token == generation) {
        setState(() {
          relatedItems.addAll(result);
          relatedMore = result.length == 50;
          page = 'related';
        });
      }
    } catch (_) {
      if (mounted && unlocked && token == generation) {
        setState(() {
          unlocked = false;
          detail = null;
          detailItem = null;
          medicationDetail = null;
          medicationItem = null;
          linkedEntry = null;
          scheduleSlots = null;
          recordedSlots.clear();
          items.clear();
          relatedItems.clear();
          page = 'archive';
          error = true;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> openItem(LegacyArchiveItem item) async {
    final token = generation;
    final fromRelated = page == 'related';
    setState(() {
      busy = true;
      resetError();
    });
    try {
      final bytes = await widget.repository.readLegacyArchive(item.identity);
      if (bytes == null) throw StateError('missing');
      final decoded = jsonDecode(
        utf8.decode(await _crypt('openArchive', bytes, item.identity)),
      );
      if (decoded is! Map<String, dynamic> ||
          decoded['version'] != 1 ||
          decoded['values'] is! Map ||
          decoded['links'] is! Map) {
        throw StateError('archive');
      }
      String? state;
      SavedEntry? entry;
      final links = decoded['links'] as Map;
      final link = links['entry_id'];
      final target = item.identity.table == 'entries'
          ? item.identity
          : link is Map
          ? LegacyIdentity(
              item.identity.sourceId,
              item.identity.ownerId,
              'entries',
              '${link['id']}',
            )
          : null;
      if (target != null) {
        final status = await widget.repository.lookupLegacyEntry(target);
        if (status.disposition == LegacyDisposition.deleted) {
          state = 'deleted';
        } else if (status.localId != null) {
          entry = await widget.repository.readById(status.localId!);
          if (entry == null) state = 'unresolved';
        } else {
          state = 'unresolved';
        }
      }
      final saved = entry;
      final linked = saved == null
          ? null
          : (
              saved: saved,
              scales: (await widget.repository.scaleCatalog.readAll())
                  .where((scale) => saved.entry.ratings.containsKey(scale.id))
                  .toList(),
            );
      List<String>? slots;
      final recorded = <String>{};
      if (item.identity.table == 'medications') {
        final raw = (decoded['values'] as Map)['schedule'];
        if (raw is String) {
          try {
            final parsed = jsonDecode(raw);
            if (parsed is List &&
                parsed.every(
                  (v) =>
                      v is String &&
                      RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(v),
                )) {
              slots = parsed.cast<String>();
            }
          } on FormatException {
            slots = null;
          }
        }
        if (slots != null && slots.isNotEmpty) {
          var offset = 0;
          while (true) {
            final logs = await widget.repository.listLegacyArchive(
              table: 'medication_logs',
              parent: item.identity,
              offset: offset,
            );
            for (final log in logs) {
              if (token != generation) return;
              final sealed = await widget.repository.readLegacyArchive(
                log.identity,
              );
              if (sealed == null) throw StateError('missing');
              final opened = jsonDecode(
                utf8.decode(await _crypt('openArchive', sealed, log.identity)),
              );
              if (opened is! Map ||
                  opened['version'] != 1 ||
                  opened['values'] is! Map) {
                throw StateError('archive');
              }
              final values = opened['values'] as Map;
              if (values['log_date'] != null &&
                  values['scheduled_time'] is String) {
                recorded.add(values['scheduled_time'] as String);
              }
            }
            if (token != generation) return;
            if (logs.length < 50) break;
            offset += logs.length;
          }
        }
      }
      if (mounted && unlocked && generation == token) {
        setState(() {
          detail = decoded;
          detailItem = item;
          linkState = state;
          linkedEntry = linked;
          showEntry = false;
          if (item.identity.table == 'medications') {
            scheduleSlots = slots;
            recordedSlots
              ..clear()
              ..addAll(recorded);
          }
          page = fromRelated ? 'relatedDetail' : 'detail';
        });
      }
    } catch (e) {
      if (mounted && unlocked && generation == token) {
        setState(() {
          unlocked = false;
          items.clear();
          relatedItems.clear();
          detail = null;
          detailItem = null;
          linkedEntry = null;
          medicationDetail = null;
          medicationItem = null;
          scheduleSlots = null;
          recordedSlots.clear();
          category = null;
          page = 'archive';
          failure = e is PlatformException && e.code == 'auth_required'
              ? 'auth'
              : 'error';
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void back() {
    if (busy) return;
    setState(() {
      resetError();
      if (page == 'relatedDetail') {
        detail = medicationDetail;
        detailItem = medicationItem;
        linkedEntry = null;
        linkState = null;
        page = 'related';
      } else if (page == 'related') {
        detail = medicationDetail;
        detailItem = medicationItem;
        relatedItems.clear();
        page = 'detail';
      } else if (page == 'detail') {
        detail = null;
        detailItem = null;
        linkedEntry = null;
        medicationDetail = null;
        medicationItem = null;
        scheduleSlots = null;
        recordedSlots.clear();
        page = 'list';
      } else if (page == 'list') {
        items.clear();
        category = null;
        page = 'archive';
      } else {
        lockTimer?.cancel();
        unlocked = false;
        items.clear();
        relatedItems.clear();
        detail = null;
        linkedEntry = null;
        medicationDetail = null;
        medicationItem = null;
        scheduleSlots = null;
        recordedSlots.clear();
        payload = null;
        prepared = null;
        statuses = null;
        selected = false;
        password.clear();
        page = 'home';
        _channel.invokeMethod<void>('forgetTransfer').ignore();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final title = page == 'home'
        ? l.portabilityData
        : page == 'import'
        ? l.portabilityImport
        : l.portabilityArchive;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !busy) {
          if (page == 'home') {
            Navigator.of(context).pop(changed);
          } else {
            back();
          }
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onPressed: busy
                ? null
                : page == 'home'
                ? close
                : back,
          ),
          title: Text(title),
          actions: [
            TextButton(
              onPressed: busy ? null : close,
              child: Text(l.portabilityClose),
            ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (busy) const LinearProgressIndicator(),
              if (busy && preparing)
                TextButton(
                  onPressed: () {
                    generation++;
                    password.clear();
                  },
                  child: Text(l.cancel),
                ),
              if (error || failure == 'error') Text(l.portabilityError),
              if (conflict || failure == 'conflict')
                Text(l.portabilityConflict),
              if (failure == 'deleted') Text(l.portabilityDeletedConflict),
              if (failure == 'size') Text(l.portabilityTooLarge),
              if (failure == 'auth') Text(l.portabilityAuthError),
              if (failure == 'version') Text(l.portabilityTransferVersion),
              if (failure == 'password') Text(l.portabilityTransferAuth),
              if (failure == 'invalid') Text(l.portabilityInvalidData),
              if (done) ...[
                Text(l.portabilityDone),
                Text('${l.portabilityRows}: $importedCount'),
                Text('${l.portabilitySkipped}: $skippedCount'),
              ],
              if (page == 'home') ...[
                if (widget.backupEnabled) ...[
                  ListTile(
                    title: Text(l.backupCreate),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: busy ? null : () => openBackup(restore: false),
                  ),
                  ListTile(
                    title: Text(l.backupRestore),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: busy ? null : () => openBackup(restore: true),
                  ),
                ],
                ListTile(
                  title: Text(l.portabilityImport),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: busy
                      ? null
                      : () => setState(() {
                          resetError();
                          page = 'import';
                        }),
                ),
                ListTile(
                  title: Text(l.portabilityArchive),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: busy
                      ? null
                      : () => setState(() {
                          resetError();
                          page = 'archive';
                        }),
                ),
              ],
              if (page == 'import') ...[
                if (payload == null) ...[
                  OutlinedButton(
                    onPressed: busy ? null : choose,
                    child: Text(l.portabilityChoose),
                  ),
                  if (selected) ...[
                    TextField(
                      controller: password,
                      obscureText: true,
                      enableSuggestions: false,
                      autocorrect: false,
                      enableInteractiveSelection: false,
                      decoration: InputDecoration(
                        labelText: l.portabilityPassword,
                      ),
                    ),
                    FilledButton(
                      onPressed: busy ? null : readFile,
                      child: Text(l.portabilityOpen),
                    ),
                  ],
                ] else ...[
                  for (final table in payload!.tables.entries)
                    Text(
                      '${_label(context, table.key)}: ${table.value.length}',
                    ),
                  Text('${l.portabilityExcluded}: ${payload!.excludedUnowned}'),
                  Text(
                    '${l.portabilityNegative}: ${payload!.negativeSleepCount}',
                  ),
                  Text(
                    '${l.portabilityRows}: ${statuses!.where((s) => s.disposition == LegacyDisposition.newItem).length} / ${statuses!.length}',
                  ),
                  const SizedBox(height: 16),
                  Text(l.portabilityWarning),
                  CheckboxListTile(
                    value: consent,
                    onChanged: busy
                        ? null
                        : (value) => setState(() => consent = value ?? false),
                    title: Text(l.portabilityConsent),
                  ),
                  FilledButton(
                    onPressed: busy || !consent ? null : importFile,
                    child: Text(l.portabilityConfirm),
                  ),
                ],
              ],
              if (page == 'archive' && !unlocked) ...[
                Text(l.portabilityLocked),
                FilledButton(
                  onPressed: busy ? null : unlock,
                  child: Text(l.portabilityUnlock),
                ),
              ],
              if (page == 'archive' && unlocked)
                for (final name in _tables)
                  ListTile(
                    title: Text(_label(context, name)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: busy ? null : () => loadCategory(name),
                  ),
              if (page == 'list' && unlocked) ...[
                Text(
                  _label(context, category!),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (items.isEmpty && !busy && !error) Text(l.portabilityEmpty),
                if (category == 'ai_chat_messages')
                  for (final group in _chatGroups(items).entries) ...[
                    Text(
                      '${_label(context, 'session_id')}: ${group.key.$3 ?? l.portabilityNull} · ${_label(context, 'id')}: ${group.key.$1} · ${_label(context, 'user_id')}: ${group.key.$2}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    for (final item in group.value)
                      ListTile(
                        title: Text(
                          '${_label(context, item.identity.table)} · ${item.identity.key}',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: busy ? null : () => openItem(item),
                      ),
                  ]
                else
                  for (final item in items)
                    ListTile(
                      title: Text(
                        '${_label(context, item.identity.table)} · ${item.identity.key}',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: busy ? null : () => openItem(item),
                    ),
                if (more)
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => loadCategory(category!, append: true),
                    child: Text(l.portabilityMore),
                  ),
              ],
              if (page == 'related' && unlocked) ...[
                Text(
                  _label(context, relatedTable!),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (relatedItems.isEmpty && !busy) Text(l.portabilityEmpty),
                for (final item in relatedItems)
                  ListTile(
                    title: Text(
                      '${_label(context, item.identity.table)} · ${item.identity.key}',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: busy ? null : () => openItem(item),
                  ),
                if (relatedMore)
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => loadRelated(relatedTable!, append: true),
                    child: Text(l.portabilityMore),
                  ),
              ],
              if ((page == 'detail' || page == 'relatedDetail') &&
                  unlocked &&
                  detail != null) ...[
                Text(
                  '${_label(context, detailItem!.identity.table)} · ${detailItem!.identity.key}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                for (final field in (detail!['values'] as Map).entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _label(context, '${field.key}'),
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                        SelectableText(
                          _value(context, '${field.key}', field.value),
                        ),
                      ],
                    ),
                  ),
                if (detailItem!.identity.table == 'medications') ...[
                  if (scheduleSlots != null) ...[
                    Text(
                      _label(context, 'schedule_snapshot'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    for (final slot in scheduleSlots!)
                      Text(
                        '$slot: ${_label(context, recordedSlots.contains(slot) ? 'recorded' : 'unknown')}',
                      ),
                  ],
                  for (final table in [
                    'medication_logs',
                    'medication_dose_changes',
                  ])
                    ListTile(
                      title: Text(_label(context, table)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: busy ? null : () => loadRelated(table),
                    ),
                ],
                if (linkedEntry != null) ...[
                  TextButton(
                    onPressed: () => setState(() => showEntry = !showEntry),
                    child: Text(_label(context, 'open_diary')),
                  ),
                  if (showEntry) ...[
                    Text(
                      '${l.date}: ${linkedEntry!.saved.entry.date.toIso8601String().substring(0, 10)}',
                    ),
                    for (final scale in linkedEntry!.scales)
                      Text(
                        '${diaryScaleName(l, scale)}: ${linkedEntry!.saved.entry.ratings[scale.id]}',
                      ),
                    Text(
                      '${l.sleep} (${_label(context, 'minutes')}): ${linkedEntry!.saved.entry.sleepMinutes ?? l.portabilityNull}',
                    ),
                    Text(
                      '${l.stateLabel}: ${stateLabelText(l, linkedEntry!.saved.entry.stateLabel)}',
                    ),
                    SelectableText(
                      '${l.note}: ${linkedEntry!.saved.entry.note ?? l.portabilityNull}',
                    ),
                  ],
                ],
                for (final link in (detail!['links'] as Map).entries)
                  if (link.key != 'entry_id' &&
                      link.value is Map &&
                      (link.value as Map)['resolved'] != true)
                    Text(
                      '${_label(context, '${link.key}')}: ${l.portabilityUnresolved}',
                    ),
                if (linkState != null)
                  Text(
                    linkState == 'deleted'
                        ? l.portabilityDeleted
                        : l.portabilityUnresolved,
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

const _tables = [
  'entries',
  'medications',
  'medication_logs',
  'medication_dose_changes',
  'insights',
  'user_notification_settings',
  'ai_findings',
  'user_ai_settings',
  'state_periods',
  'ai_chat_messages',
  'episode_warnings',
];
const _labels = <String, List<String>>{
  'minutes': ['minutes', 'минуты'],
  'schedule_snapshot': [
    'Current schedule snapshot',
    'Текущий снимок расписания',
  ],
  'recorded': ['Recorded; see dated logs', 'Есть запись; см. журнал по датам'],
  'unknown': ['Unknown', 'Неизвестно'],
  'open_diary': [
    'Show linked diary entry',
    'Показать связанную запись дневника',
  ],
  'entries': ['Entry history', 'История записей'],
  'medications': ['Medications', 'Медикаменты'],
  'medication_logs': ['Medication logs', 'Журнал приёма'],
  'medication_dose_changes': ['Dose changes', 'Изменения дозы'],
  'insights': ['Insights', 'Инсайты'],
  'user_notification_settings': [
    'Notification preferences',
    'Настройки уведомлений',
  ],
  'ai_findings': ['Historical findings', 'Исторические находки'],
  'user_ai_settings': [
    'Historical AI preferences',
    'Исторические настройки ИИ',
  ],
  'state_periods': ['State periods', 'Периоды состояния'],
  'ai_chat_messages': ['Historical messages', 'Исторические сообщения'],
  'episode_warnings': ['Historical warnings', 'Исторические предупреждения'],
  'id': ['Source ID', 'Исходный ID'],
  'user_id': ['Owner ID', 'ID владельца'],
  'activity': ['Activity', 'Активность'],
  'effect': ['Effect', 'Эффект'],
  'template': ['Template', 'Шаблон'],
  'state_label': ['State label', 'Метка состояния'],
  'state_period_id': ['State period ID', 'ID периода состояния'],
  'sleep_hours': ['Original sleep (hours)', 'Исходный сон (часы)'],
  'name': ['Name', 'Название'],
  'dose': ['Dose', 'Доза'],
  'dose_unit': ['Dose unit', 'Единица дозы'],
  'schedule': ['Schedule', 'Расписание'],
  'active': ['Active', 'Активен'],
  'sensitive': ['Sensitive', 'Конфиденциально'],
  'notes': ['Notes', 'Примечания'],
  'created_at': ['Created at', 'Создано'],
  'updated_at': ['Updated at', 'Обновлено'],
  'medication_id': ['Medication ID', 'ID медикамента'],
  'log_date': ['Date', 'Дата'],
  'scheduled_time': ['Scheduled time', 'Время по расписанию'],
  'status': ['Status', 'Статус'],
  'taken_at': ['Taken at', 'Время приёма'],
  'actual_dose': ['Actual dose', 'Фактическая доза'],
  'previous_dose': ['Previous dose', 'Предыдущая доза'],
  'new_dose': ['New dose', 'Новая доза'],
  'changed_at': ['Changed at', 'Время изменения'],
  'reason': ['Reason', 'Причина'],
  'context': ['Context', 'Контекст'],
  'category': ['Category', 'Категория'],
  'advice_to_self': ['Advice to self', 'Совет себе'],
  'identity': ['Identity', 'Идентичность'],
  'entry_id': ['Entry ID', 'ID записи'],
  'slot': ['Slot', 'Слот'],
  'enabled': ['Enabled', 'Включено'],
  'time': ['Time', 'Время'],
  'last_summary_date': ['Last summary date', 'Дата последней сводки'],
  'last_slot_shown': ['Last slot shown', 'Последний показанный слот'],
  'type': ['Type', 'Тип'],
  'content': ['Content', 'Содержание'],
  'confidence': ['Confidence', 'Уверенность'],
  'source_refs': ['Source references', 'Ссылки на источники'],
  'feedback': ['Feedback', 'Обратная связь'],
  'hidden': ['Hidden', 'Скрыто'],
  'master_enabled': ['Enabled', 'Включено'],
  'correlations_enabled': ['Correlations enabled', 'Корреляции включены'],
  'labels_enabled': ['Labels enabled', 'Метки включены'],
  'advice_enabled': ['Advice enabled', 'Советы включены'],
  'allow_novel_advice': ['Novel advice enabled', 'Новые советы включены'],
  'episode_warning_enabled': ['Warnings enabled', 'Предупреждения включены'],
  'label': ['Label', 'Метка'],
  'started_at': ['Started at', 'Начало'],
  'ended_at': ['Ended at', 'Окончание'],
  'role': ['Role', 'Роль'],
  'session_id': ['Session ID', 'ID сессии'],
  'pattern_description': ['Pattern description', 'Описание паттерна'],
  'dismissed': ['Dismissed', 'Скрыто'],
};
String _label(BuildContext context, String key) =>
    _labels[key]?[Localizations.localeOf(context).languageCode == 'ru'
        ? 1
        : 0] ??
    key;
Map<(String, int, String?), List<LegacyArchiveItem>> _chatGroups(
  List<LegacyArchiveItem> items,
) {
  final groups = <(String, int, String?), List<LegacyArchiveItem>>{};
  for (final item in items) {
    (groups[(item.identity.sourceId, item.identity.ownerId, item.groupKey)] ??=
            [])
        .add(item);
  }
  return groups;
}

String _value(BuildContext context, String key, Object? value) {
  final l = AppLocalizations.of(context)!;
  if (value == null) return l.portabilityNull;
  if (const {
        'active',
        'sensitive',
        'enabled',
        'hidden',
        'master_enabled',
        'correlations_enabled',
        'labels_enabled',
        'advice_enabled',
        'allow_novel_advice',
        'episode_warning_enabled',
        'dismissed',
      }.contains(key) &&
      (value == 0 || value == 1)) {
    return value == 1 ? l.portabilityYes : l.portabilityNo;
  }
  return '$value';
}
