import 'dart:typed_data';
import 'package:cce106_upstage/core/database/db_helper.dart';
import 'package:cce106_upstage/core/database/tables.dart';
import 'package:cce106_upstage/core/models/target_preset.dart';
import 'package:cce106_upstage/features/hud/data/sherpa_model_loader.dart';
import 'package:cce106_upstage/features/hud/data/sherpa_worker_isolate.dart';
import 'package:cce106_upstage/features/hud/domain/telemetry_calculator.dart';
import 'package:cce106_upstage/features/hud/presentation/controllers/speech_capture_gateway.dart';
import 'package:cce106_upstage/features/presets/domain/speech_preset.dart';
import 'package:cce106_upstage/features/presets/presentation/providers/preset_providers.dart';
import 'package:cce106_upstage/features/sessions/domain/rehearsal_session.dart';
import 'package:cce106_upstage/features/sessions/domain/telemetry_point.dart';
import 'package:cce106_upstage/features/sessions/presentation/providers/session_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _MockIsolateSherpaSession implements SherpaWorkerSession {
  int acceptedChunks = 0;
  int totalSamples = 0;
  bool decoded = false;

  @override
  void acceptWaveform(Float32List samples) {
    acceptedChunks += 1;
    totalSamples += samples.length;
    decoded = false;
  }

  @override
  bool isReady() => !decoded;

  @override
  void decode() {
    decoded = true;
  }

  @override
  String currentText() {
    if (acceptedChunks == 1) {
      return '  GOOD   MORNING  ';
    }
    return 'GOOD MORNING EVERYONE';
  }

  @override
  bool isEndpoint() => acceptedChunks >= 2;

  @override
  void reset() {}

  @override
  void dispose() {}
}

SherpaWorkerSession _createMockIsolateSherpaSession(SherpaModelPaths _) {
  return _MockIsolateSherpaSession();
}

Future<Database> _createInMemorySqlite() async {
  sqfliteFfiInit();
  return databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: 1,
      onConfigure: DbHelper.configureDatabase,
      onCreate: DbHelper.createSchema,
    ),
  );
}

void main() {
  group('SQLite DbHelper & Riverpod Providers', () {
    test('Seeds default Capstone Defense preset and enforces foreign key cascade',
        () async {
      final rawDb = await _createInMemorySqlite();
      final db = DbHelper.withDatabase(rawDb);
      addTearDown(() => db.close());

      final fkRows = await rawDb.rawQuery('PRAGMA foreign_keys;');
      expect((fkRows.first.values.first as num).toInt(), 1);

      final active = await db.getActivePreset();
      expect(active.title, 'Capstone Defense');
      expect(active.minWpm, 130);
      expect(active.maxWpm, 155);
      expect(active.rushThreshold, 170);
      expect(active.targetDurationSeconds, 600);
      expect(active.isActive, isTrue);

      final session = RehearsalSession(
        id: 'sess_1',
        presetId: active.id,
        startTimestamp: 1700000000000,
        actualDurationSeconds: 12,
        totalWords: 28,
        averageWpm: 140.0,
        pauseCount: 2,
        paceConsistencyScore: 83.3,
      );
      await db.saveSessionWithTelemetry(
        session: session,
        telemetryPoints: const [
          TelemetryPoint(secondOffset: 1, instantWpm: 138.0),
          TelemetryPoint(secondOffset: 2, instantWpm: 0.0, isPauseEvent: true),
        ],
      );

      expect((await db.getSessionsForPreset(active.id)).length, 1);
      expect((await db.getTelemetryForSession('sess_1')).length, 2);

      await db.deleteSession('sess_1');
      expect(await db.getSessionsForPreset(active.id), isEmpty);
      expect(await db.getTelemetryForSession('sess_1'), isEmpty);

      final secondPreset = await db.savePreset(
        SpeechPreset.fromTargetPreset(
          TargetPreset.presets[1],
          id: 'pitch_preset',
          isActive: true,
        ),
        setActive: true,
      );
      await db.saveSessionWithTelemetry(
        session: RehearsalSession(
          id: 'sess_pitch',
          presetId: secondPreset.id,
          startTimestamp: 1700000010000,
          actualDurationSeconds: 20,
          totalWords: 50,
          averageWpm: 150.0,
          pauseCount: 1,
          paceConsistencyScore: 90.0,
        ),
        telemetryPoints: const [
          TelemetryPoint(secondOffset: 1, instantWpm: 150.0),
        ],
      );

      await db.deletePreset('pitch_preset');
      expect(await db.getSessionsForPreset('pitch_preset'), isEmpty);
      expect(await db.getTelemetryForSession('sess_pitch'), isEmpty);
    });

    test('Riverpod activePresetSessionsProvider reacts to preset switches',
        () async {
      final rawDb = await _createInMemorySqlite();
      final db = DbHelper.withDatabase(rawDb);
      addTearDown(() => db.close());

      final container = ProviderContainer(
        overrides: [
          dbHelperProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);

      final capstone = await container.read(activePresetProvider.future);
      await container.read(sessionRepositoryProvider).saveSession(
            session: RehearsalSession(
              id: 'cap_run_1',
              presetId: capstone.id,
              startTimestamp: 1700000001000,
              actualDurationSeconds: 60,
              totalWords: 145,
              averageWpm: 145.0,
              pauseCount: 3,
              paceConsistencyScore: 92.0,
            ),
            telemetryPoints: const [],
          );

      final capSessions =
          await container.read(activePresetSessionsProvider.future);
      expect(capSessions.length, 1);
      expect(capSessions.first.id, 'cap_run_1');

      final pitch = await container
          .read(activePresetProvider.notifier)
          .createPreset(TargetPreset.presets[1], setActive: true);
      expect(pitch.title, '5-Minute Pitch');

      final pitchSessions =
          await container.read(activePresetSessionsProvider.future);
      expect(pitchSessions, isEmpty);

      await container
          .read(activePresetProvider.notifier)
          .setActivePreset(capstone.id);
      final switchedBack =
          await container.read(activePresetSessionsProvider.future);
      expect(switchedBack.length, 1);
      expect(switchedBack.first.id, 'cap_run_1');
    });

    test(
        'upsertSyncedSessionsAndTelemetry skips orphaned sessions and upsertSyncedPresets preserves child sessions',
        () async {
      final rawDb = await _createInMemorySqlite();
      final db = DbHelper.withDatabase(rawDb);
      addTearDown(() => db.close());

      final active = await db.getActivePreset();
      await db.markPresetsSynced([active.id]);

      await db.saveSessionWithTelemetry(
        session: RehearsalSession(
          id: 'local_sess_1',
          presetId: active.id,
          startTimestamp: 1700000001000,
          actualDurationSeconds: 45,
          totalWords: 100,
          averageWpm: 133.0,
          pauseCount: 1,
          paceConsistencyScore: 90.0,
        ),
        telemetryPoints: const [
          TelemetryPoint(secondOffset: 1, instantWpm: 135.0),
        ],
      );

      // Syncing an update for an existing preset must not cascade-delete its sessions.
      await db.upsertSyncedPresets([
        active.copyWith(title: 'Capstone Updated'),
      ]);
      final preserved = await db.getSessionsForPreset(active.id);
      expect(preserved.length, 1);
      expect(preserved.first.id, 'local_sess_1');
      expect((await db.getTelemetryForSession('local_sess_1')).length, 1);

      // Syncing sessions whose preset_id is missing locally must not throw FK 787.
      await db.upsertSyncedSessionsAndTelemetry(
        sessions: [
          RehearsalSession(
            id: 'orphaned_remote_sess',
            presetId: 'deleted_remote_preset_id',
            startTimestamp: 1700000002000,
            actualDurationSeconds: 30,
            totalWords: 70,
            averageWpm: 140.0,
            pauseCount: 0,
            paceConsistencyScore: 88.0,
          ),
          RehearsalSession(
            id: 'valid_remote_sess',
            presetId: active.id,
            startTimestamp: 1700000003000,
            actualDurationSeconds: 40,
            totalWords: 95,
            averageWpm: 142.0,
            pauseCount: 1,
            paceConsistencyScore: 91.0,
          ),
        ],
        telemetryBySession: {
          'orphaned_remote_sess': const [
            TelemetryPoint(
              sessionId: 'orphaned_remote_sess',
              secondOffset: 1,
              instantWpm: 140.0,
            ),
          ],
          'valid_remote_sess': const [
            TelemetryPoint(
              sessionId: 'valid_remote_sess',
              secondOffset: 1,
              instantWpm: 142.0,
            ),
          ],
        },
      );

      final allAfterSync = await db.getSessionsForPreset(active.id);
      expect(
        allAfterSync.map((s) => s.id),
        containsAll(['local_sess_1', 'valid_remote_sess']),
      );
      expect(
        await db.getSessionsForPreset('deleted_remote_preset_id'),
        isEmpty,
      );
      expect(
        (await db.getTelemetryForSession('valid_remote_sess')).length,
        1,
      );
    });

    test('upgradeSchema v4 -> v5 migrates speech_profiles and profile_id to speech_presets and preset_id',
        () async {
      sqfliteFfiInit();
      final rawDb = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 4,
          onConfigure: DbHelper.configureDatabase,
          onCreate: (db, _) async {
            await db.execute('''
              CREATE TABLE speech_profiles (
                id TEXT PRIMARY KEY,
                title TEXT NOT NULL,
                min_wpm INTEGER NOT NULL,
                max_wpm INTEGER NOT NULL,
                rush_threshold INTEGER NOT NULL,
                target_duration_seconds INTEGER NOT NULL,
                is_active INTEGER NOT NULL DEFAULT 0,
                created_at INTEGER NOT NULL,
                avatar_ref TEXT,
                local_image_path TEXT,
                updated_at INTEGER NOT NULL DEFAULT 0,
                sync_status TEXT NOT NULL DEFAULT 'pending'
              )
            ''');
            await db.execute('''
              CREATE TABLE rehearsal_sessions (
                id TEXT PRIMARY KEY,
                profile_id TEXT NOT NULL REFERENCES speech_profiles(id) ON DELETE CASCADE,
                start_timestamp INTEGER NOT NULL,
                actual_duration_seconds INTEGER NOT NULL,
                total_words INTEGER NOT NULL,
                average_wpm REAL NOT NULL,
                pause_count INTEGER NOT NULL,
                pace_consistency_score REAL NOT NULL,
                reflection_notes TEXT,
                transcript TEXT,
                updated_at INTEGER NOT NULL DEFAULT 0,
                sync_status TEXT NOT NULL DEFAULT 'pending'
              )
            ''');
            await db.execute(DbTables.createTelemetryPoints);
            await db.execute(DbTables.createPendingDeletes);
            await db.execute(
              'CREATE INDEX idx_rehearsal_sessions_profile_time ON rehearsal_sessions(profile_id, start_timestamp DESC)',
            );
            await db.insert('speech_profiles', {
              'id': 'legacy_p1',
              'title': 'Legacy Speech',
              'min_wpm': 130,
              'max_wpm': 155,
              'rush_threshold': 170,
              'target_duration_seconds': 600,
              'is_active': 1,
              'created_at': 1000,
              'updated_at': 1000,
              'sync_status': 'synced',
            });
            await db.insert('rehearsal_sessions', {
              'id': 'legacy_s1',
              'profile_id': 'legacy_p1',
              'start_timestamp': 2000,
              'actual_duration_seconds': 60,
              'total_words': 140,
              'average_wpm': 140.0,
              'pause_count': 1,
              'pace_consistency_score': 90.0,
              'updated_at': 2000,
              'sync_status': 'synced',
            });
            await db.insert('pending_deletes', {
              'table_name': 'speech_profiles',
              'record_id': 'deleted_p0',
              'deleted_at': 3000,
            });
          },
        ),
      );
      await DbHelper.upgradeSchema(rawDb, 4, DbTables.databaseVersion);
      final db = DbHelper.withDatabase(rawDb);
      addTearDown(db.close);

      final presets = await db.getAllPresets();
      expect(presets.length, 1);
      expect(presets.first.id, 'legacy_p1');
      expect(presets.first.title, 'Legacy Speech');

      final sessions = await db.getSessionsForPreset('legacy_p1');
      expect(sessions.length, 1);
      expect(sessions.first.id, 'legacy_s1');
      expect(sessions.first.presetId, 'legacy_p1');

      final deletes = await db.getPendingDeletes();
      expect(deletes.first['table_name'], DbTables.speechPresets);
    });
  });

  group('Sherpa Streaming TelemetryCalculator', () {
    test('SherpaModelLoader invalidates stale int8 cached files when upgraded to fp32',
        () {
      expect(
        SherpaModelLoader.shouldOverwriteCachedModel(
          fileExists: false,
          existingByteLength: 0,
          bundledAssetByteLength: 260642850,
        ),
        isTrue,
      );
      expect(
        SherpaModelLoader.shouldOverwriteCachedModel(
          fileExists: true,
          existingByteLength: 70108816,
          bundledAssetByteLength: 260642850,
        ),
        isTrue,
      );
      expect(
        SherpaModelLoader.shouldOverwriteCachedModel(
          fileExists: true,
          existingByteLength: 260642850,
          bundledAssetByteLength: 260642850,
        ),
        isFalse,
      );
    });

    test('Converts PCM16 little-endian bytes to normalized Float32List with odd-byte carry',
        () {
      final bd = ByteData(6);
      bd.setInt16(0, 0, Endian.little);
      bd.setInt16(2, 16384, Endian.little);
      bd.setInt16(4, -32768, Endian.little);
      final raw = bd.buffer.asUint8List();

      final firstChunk = Uint8List.sublistView(raw, 0, 3);
      final secondChunk = Uint8List.sublistView(raw, 3, 6);

      final conv1 = TelemetryCalculator.convertPcm16ToFloat32(firstChunk);
      expect(conv1.samples.length, 1);
      expect(conv1.samples[0], closeTo(0.0, 1e-6));
      expect(conv1.trailingOddByte, isNotNull);

      final conv2 = TelemetryCalculator.convertPcm16ToFloat32(
        secondChunk,
        carryByte: conv1.trailingOddByte,
        previousSample: conv1.trailingSample,
      );
      expect(conv2.samples.length, 2);
      expect(conv2.samples[0], closeTo(0.5, 1e-4));
      expect(conv2.samples[1], closeTo(-1.0, 1e-4));
      expect(conv2.trailingOddByte, isNull);
    });

    test('Applies desk-distance AGC (capped at 4.5x) and first-order pre-emphasis across chunks',
        () {
      final silenceBytes = ByteData(4)
        ..setInt16(0, 200, Endian.little)
        ..setInt16(2, -200, Endian.little);
      final silenceConv = TelemetryCalculator.convertPcm16ToFloat32(
        silenceBytes.buffer.asUint8List(),
      );
      expect(silenceConv.appliedGain, 1.0);

      final quietSpeechBytes = ByteData(4)
        ..setInt16(0, 3000, Endian.little)
        ..setInt16(2, -3000, Endian.little);
      final quietConv = TelemetryCalculator.convertPcm16ToFloat32(
        quietSpeechBytes.buffer.asUint8List(),
      );
      expect(quietConv.appliedGain, 4.5);
      final double boostedX = (3000 / 32768.0) * 4.5;
      expect(quietConv.samples[0], closeTo(boostedX, 1e-4));
      expect(
        quietConv.samples[1],
        closeTo((-boostedX - 0.95 * boostedX).clamp(-1.0, 1.0), 1e-4),
      );
      expect(quietConv.trailingSample, closeTo(-boostedX, 1e-4));

      final nextChunkBytes = ByteData(2)..setInt16(0, 3000, Endian.little);
      final nextConv = TelemetryCalculator.convertPcm16ToFloat32(
        nextChunkBytes.buffer.asUint8List(),
        previousSample: quietConv.trailingSample,
        previousAgcGain: quietConv.appliedGain,
      );
      expect(
        nextConv.samples[0],
        closeTo((boostedX - 0.95 * quietConv.trailingSample).clamp(-1.0, 1.0), 1e-4),
      );
    });

    test('Counts whole whitespace-delimited words strictly and capitalizes each utterance',
        () {
      expect(
        TelemetryCalculator.countSpokenWords("WE'RE READY DON'T WORRY IT'S LIVE"),
        6,
      );
      expect(
        TelemetryCalculator.countSpokenWords(
          'PRESENTATION ARCHITECTURE MICROSERVICES',
        ),
        3,
      );

      final committed = TelemetryCalculator.combineLiveTranscript(
        committedTranscript: '',
        partialText: "  GOOD   MORNING   EVERYONE I'M THRILLED  ",
      );
      expect(committed, "Good morning everyone I'm thrilled");

      final combined = TelemetryCalculator.combineLiveTranscript(
        committedTranscript: committed,
        partialText: "  WE'RE   SHARING OUR RESEARCH TODAY ",
      );
      expect(
        combined,
        "Good morning everyone I'm thrilled We're sharing our research today",
      );
    });

    test('Computes 7.0s adaptive sliding-window WPM and debounces 2.0s-3.5s pauses',
        () {
      final t0 = DateTime(2026, 11, 26, 10, 0, 0);
      final timestamps = List<DateTime>.generate(
        5,
        (i) => t0.add(Duration(milliseconds: i * 400)),
      );

      final earlyWpm = TelemetryCalculator.computeWindowedWpm(
        wordTimestamps: List<DateTime>.from(timestamps),
        now: t0.add(const Duration(seconds: 2)),
        firstSpeechTimestamp: t0,
      );
      expect(earlyWpm, closeTo(150.0, 0.01));

      final pauseFirst = TelemetryCalculator.evaluateWordSilencePause(
        now: t0.add(const Duration(milliseconds: 4200)),
        lastWordTime: t0.add(const Duration(milliseconds: 1600)),
        pauseAlreadyCountedForSilence: false,
      );
      expect(pauseFirst.isIntentionalPause, isTrue);
      expect(pauseFirst.didIncrementPause, isTrue);

      final pauseDebounced = TelemetryCalculator.evaluateWordSilencePause(
        now: t0.add(const Duration(milliseconds: 4800)),
        lastWordTime: t0.add(const Duration(milliseconds: 1600)),
        pauseAlreadyCountedForSilence: true,
      );
      expect(pauseDebounced.isIntentionalPause, isTrue);
      expect(pauseDebounced.didIncrementPause, isFalse);

      final expiredWpm = TelemetryCalculator.computeWindowedWpm(
        wordTimestamps: List<DateTime>.from(timestamps),
        now: t0.add(const Duration(seconds: 10)),
        firstSpeechTimestamp: t0,
      );
      expect(expiredWpm, 0.0);
    });

    test(
        'SherpaWorkerIsolate transfers PCM via TransferableTypedData, decodes off-main-thread, and disposes cleanly',
        () async {
      final worker = SherpaWorkerIsolate(
        sessionFactory: _createMockIsolateSherpaSession,
      );
      addTearDown(worker.dispose);

      await worker.start(
        const SherpaModelPaths(
          encoderPath: '/tmp/encoder.onnx',
          decoderPath: '/tmp/decoder.onnx',
          joinerPath: '/tmp/joiner.onnx',
          tokensPath: '/tmp/tokens.txt',
        ),
      );
      expect(worker.isReady, isTrue);

      final received = <SherpaDecodeOutcome>[];
      final sub = worker.outcomes.listen(received.add);
      addTearDown(sub.cancel);

      final chunk1 = ByteData(5)
        ..setInt16(0, 3500, Endian.little)
        ..setInt16(2, -3500, Endian.little);
      worker.sendPcmChunk(chunk1.buffer.asUint8List());

      final chunk2 = ByteData(5)
        ..setInt16(1, 3500, Endian.little)
        ..setInt16(3, -3500, Endian.little);
      worker.sendPcmChunk(chunk2.buffer.asUint8List());

      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(received.length, 2);
      expect(received[0].partialText, 'GOOD MORNING');
      expect(received[0].committedSegment, isEmpty);
      expect(received[0].isEndpoint, isFalse);
      expect(received[0].rms, greaterThan(0.0));

      expect(received[1].partialText, 'GOOD MORNING EVERYONE');
      expect(received[1].committedSegment, 'Good morning everyone');
      expect(received[1].isEndpoint, isTrue);

      await worker.dispose();
      expect(worker.isReady, isFalse);
    });
  });
}
