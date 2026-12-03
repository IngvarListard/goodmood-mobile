import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../entries/entry_repository.dart';
import '../l10n/app_localizations.dart';
import 'mobile_backup.dart';

const _channel = MethodChannel('dev.goodmood.app/portability');

class MobileBackupScreen extends StatefulWidget {
  const MobileBackupScreen({
    super.key,
    required this.repository,
    required this.restore,
  });
  final EntryRepository repository;
  final bool restore;

  @override
  State<MobileBackupScreen> createState() => _MobileBackupScreenState();
}

class _MobileBackupScreenState extends State<MobileBackupScreen>
    with WidgetsBindingObserver {
  bool busy = false, external = false, changed = false;
  bool saved = false,
      restored = false,
      reconcileWarning = false,
      obscured = false;
  int generation = 0;
  String? failure;
  MobileBackup? incoming, safety;
  MobileRestorePreview? preview;
  Completer<void>? resumed;
  AppLocalizations get l => AppLocalizations.of(context)!;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  void clear() {
    generation++;
    incoming = null;
    safety = null;
    preview = null;
    _channel.invokeMethod<void>('forgetTransfer').ignore();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    clear();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && resumed?.isCompleted == false) {
      resumed!.complete();
    }
    if ((state == AppLifecycleState.paused ||
            state == AppLifecycleState.hidden) &&
        !external &&
        !restored) {
      clear();
    }
    if (mounted) setState(() => obscured = state != AppLifecycleState.resumed);
  }

  Future<T?> native<T>(String method, [Object? arguments]) async {
    external = true;
    resumed = Completer<void>();
    try {
      final result = await _channel.invokeMethod<T>(method, arguments);
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        await resumed!.future.timeout(const Duration(seconds: 5));
      }
      if (result == false) clear();
      return result;
    } catch (_) {
      clear();
      rethrow;
    } finally {
      resumed = null;
      external = false;
    }
  }

  Future<Uint8List> crypt(
    String method,
    Uint8List bytes,
    LegacyIdentity id, {
    bool allowCreate = false,
  }) async {
    final result = await _channel.invokeMethod<Uint8List>(method, {
      'bytes': bytes,
      'context': Uint8List.fromList(
        utf8.encode(jsonEncode([id.sourceId, id.ownerId, id.table, id.key])),
      ),
      'allowCreate': allowCreate,
    });
    if (result == null) throw StateError('channel');
    return result;
  }

  Future<bool> authorize() async =>
      await native<bool>('authorizeArchive') ?? false;

  Future<MobileBackup> snapshot(int token) async {
    var authorized = false;
    return widget.repository.createMobileBackup(
      openArchive: (bytes, id) async {
        if (!authorized) {
          if (!await authorize()) throw const MobileBackupException('auth');
          authorized = true;
        }
        if (token != generation) throw const MobileBackupException('cancelled');
        return crypt('openArchive', bytes, id);
      },
    );
  }

  void report(Object e) {
    if (!mounted) return;
    final code = e is MobileBackupException
        ? e.code
        : e is PlatformException
        ? e.code
        : 'error';
    setState(
      () => failure = switch (code) {
        'cancelled' => null,
        'auth' ||
        'auth_required' ||
        'auth_cancelled' ||
        'screen_lock_required' => 'auth',
        'backup_size' || 'size' => 'size',
        'backup_destination_exists' => 'destination',
        'backup_io' || 'no_transfer' || 'unavailable' => 'io',
        'archive_error' || 'archive_key_missing' => 'archive',
        'backup_version' || 'version' => 'version',
        'invalid_backup' || 'backup_invalid' || 'invalid' => 'invalid',
        'deleted' => 'deleted',
        'changed' => 'changed',
        'verify' => 'verify',
        _ => 'error',
      },
    );
  }

  Future<void> choose() async {
    setState(() {
      busy = true;
      failure = null;
    });
    try {
      await _channel.invokeMethod<void>('forgetTransfer');
      if (!(await native<bool>('chooseBackup') ?? false)) return;
      final token = generation;
      final bytes = await _channel.invokeMethod<Uint8List>('readBackup');
      if (bytes == null) throw StateError('channel');
      final backup = MobileBackup.parse(bytes);
      final result = await widget.repository.previewMobileRestore(backup);
      if (token != generation) return;
      if (mounted) {
        setState(() {
          incoming = backup;
          preview = result;
        });
      }
    } catch (e) {
      report(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> create() async {
    setState(() {
      busy = true;
      failure = null;
    });
    final token = generation;
    try {
      final backup = await snapshot(token);
      if (token != generation) return;
      final bytes = backup.encode();
      if (!(await native<bool>('createBackup') ?? false) ||
          token != generation) {
        return;
      }
      await _channel.invokeMethod<void>('writeBackup', {'bytes': bytes});
      if (token != generation) return;
      clear();
      if (mounted) setState(() => saved = true);
    } catch (e) {
      report(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> saveSafety() async {
    setState(() {
      busy = true;
      failure = null;
      safety = null;
    });
    final token = generation;
    try {
      final backup = await snapshot(token);
      final bytes = backup.encode();
      if (token != generation ||
          !(await native<bool>('createBackup', {'safety': true}) ?? false) ||
          token != generation) {
        return;
      }
      await _channel.invokeMethod<void>('writeBackup', {'bytes': bytes});
      final readback = await _channel.invokeMethod<Uint8List>('readBackup');
      if (readback == null || !listEquals(bytes, readback)) {
        throw const MobileBackupException('verify');
      }
      if (token != generation) return;
      if (mounted) setState(() => safety = backup);
    } catch (e) {
      report(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> confirm() async {
    final backup = incoming;
    if (backup == null ||
        preview == null ||
        (preview!.hasUserData && safety == null)) {
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.backupConfirmTitle),
        content: Text(l.backupConfirmMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.backupReplace),
          ),
        ],
      ),
    );
    if (ok != true || !mounted || incoming != backup) return;
    setState(() {
      busy = true;
      failure = null;
    });
    final token = generation;
    try {
      var authorized = false;
      final existing = backup.archive.isEmpty
          ? false
          : (await widget.repository.listLegacyArchive(limit: 1)).isNotEmpty;
      if (token != generation) return;
      final reconciled = await widget.repository.restoreMobileBackup(
        backup,
        safetyCopy: safety,
        sealArchive: (bytes, id) async {
          if (!authorized) {
            if (!await authorize()) throw const MobileBackupException('auth');
            authorized = true;
          }
          if (token != generation) {
            throw const MobileBackupException('cancelled');
          }
          return crypt('sealArchive', bytes, id, allowCreate: !existing);
        },
      );
      changed = true;
      clear();
      if (mounted) {
        setState(() {
          restored = true;
          reconcileWarning = !reconciled;
        });
      }
    } catch (e) {
      if (e is MobileBackupException && e.code == 'changed') {
        clear();
      }
      report(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final message = switch (failure) {
      'invalid' => l.backupInvalid,
      'size' => l.backupSize,
      'deleted' => l.backupDeleted,
      'version' => l.backupVersion,
      'changed' => l.backupChanged,
      'auth' => l.backupAuth,
      'verify' => l.backupVerifyFailed,
      'error' => l.backupFailure,
      'destination' => l.backupDestination,
      'io' => l.backupIo,
      'archive' => l.backupArchiveError,
      _ => null,
    };
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !busy) Navigator.pop(context, changed);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.restore ? l.backupRestore : l.backupCreate),
          leading: BackButton(
            onPressed: busy ? null : () => Navigator.pop(context, changed),
          ),
        ),
        body: obscured
            ? const SizedBox.shrink()
            : SafeArea(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (busy) const LinearProgressIndicator(),
                    if (message != null) Text(message),
                    if (saved) Text(l.backupSaved),
                    if (restored) ...[
                      Text(l.backupRestored),
                      if (reconcileWarning) Text(l.backupReconcileWarning),
                    ],
                    if (!restored && !saved && !widget.restore) ...[
                      Text(l.backupCleartextWarning),
                      FilledButton(
                        onPressed: busy ? null : create,
                        child: Text(l.backupSave),
                      ),
                    ],
                    if (!restored && widget.restore && incoming == null) ...[
                      OutlinedButton(
                        onPressed: busy ? null : choose,
                        child: Text(l.backupChoose),
                      ),
                    ],
                    if (!restored && incoming != null) ...[
                      Text(
                        l.backupSummary,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text('${l.backupEntries}: ${incoming!.entryCount}'),
                      Text('${l.backupTrash}: ${incoming!.trashCount}'),
                      Text(
                        '${l.backupInsights}: ${incoming!.tables['insights']!.length}',
                      ),
                      Text(
                        '${l.backupPeriods}: ${incoming!.tables['state_periods']!.length}',
                      ),
                      Text('${l.backupArchive}: ${incoming!.archive.length}'),
                      if (preview!.hasUserData) ...[
                        Text(l.backupSafety),
                        if (safety == null) Text(l.backupCleartextWarning),
                        if (safety == null)
                          FilledButton(
                            onPressed: busy ? null : saveSafety,
                            child: Text(l.backupSafetySave),
                          )
                        else
                          Text(l.backupSafetyReady),
                      ],
                      FilledButton(
                        onPressed:
                            busy || (preview!.hasUserData && safety == null)
                            ? null
                            : confirm,
                        child: Text(l.backupRestore),
                      ),
                    ],
                  ],
                ),
              ),
      ),
    );
  }
}
