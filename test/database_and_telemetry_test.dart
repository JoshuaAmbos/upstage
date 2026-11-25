import 'dart:typed_data';
import 'package:cce106_upstage/core/database/db_helper.dart';
import 'package:cce106_upstage/core/models/target_profile.dart';
import 'package:cce106_upstage/features/hud/data/sherpa_model_loader.dart';
import 'package:cce106_upstage/features/hud/domain/telemetry_calculator.dart';
import 'package:cce106_upstage/features/profiles/domain/speech_profile.dart';
import 'package:cce106_upstage/features/profiles/presentation/providers/profile_providers.dart';
import 'package:cce106_upstage/features/sessions/domain/rehearsal_session.dart';
import 'package:cce106_upstage/features/sessions/domain/telemetry_point.dart';
import 'package:cce106_upstage/features/sessions/presentation/providers/session_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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
    test('Seeds default Capstone Defense profile and enforces foreign key cascade',
        () async {
      final rawDb = await _createInMemorySqlite();
      final db = DbHelper.withDatabase(rawDb);
      addTearDown(() => db.close());

      final fkRows = await rawDb.rawQuery('PRAGMA foreign_keys;');
      expect((fkRows.first.values.first as num).toInt(), 1);

      final active = await db.getActiveProfile();
      expect(active.title, 'Capstone Defense');
      expect(active.minWpm, 130);
      expect(active.maxWpm, 155);
      expect(active.rushThreshold, 170);
      expect(active.targetDurationSeconds, 600);
      expect(active.isActive, isTrue);

      final session = RehearsalSession(
        id: 'sess_1',
        profileId: active.id,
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

      expect((await db.getSessionsForProfile(active.id)).length, 1);
      expect((await db.getTelemetryForSession('sess_1')).length, 2);

      await db.deleteSession('sess_1');
      expect(await db.getSessionsForProfile(active.id), isEmpty);
      expect(await db.getTelemetryForSession('sess_1'), isEmpty);

      final secondProfile = await db.saveProfile(
        SpeechProfile.fromTargetProfile(
          TargetProfile.presets[1],
          id: 'pitch_profile',
          isActive: true,
        ),
        setActive: true,
      );
      await db.saveSessionWithTelemetry(
        session: RehearsalSession(
          id: 'sess_pitch',
          profileId: secondProfile.id,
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

      await db.deleteProfile('pitch_profile');
      expect(await db.getSessionsForProfile('pitch_profile'), isEmpty);
      expect(await db.getTelemetryForSession('sess_pitch'), isEmpty);
    });

    test('Riverpod activeProfileSessionsProvider reacts to profile switches',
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

      final capstone = await container.read(activeProfileProvider.future);
      await container.read(sessionRepositoryProvider).saveSession(
            session: RehearsalSession(
              id: 'cap_run_1',
              profileId: capstone.id,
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
          await container.read(activeProfileSessionsProvider.future);
      expect(capSessions.length, 1);
      expect(capSessions.first.id, 'cap_run_1');

      final pitch = await container
          .read(activeProfileProvider.notifier)
          .createProfile(TargetProfile.presets[1], setActive: true);
      expect(pitch.title, '5-Minute Pitch');

      final pitchSessions =
          await container.read(activeProfileSessionsProvider.future);
      expect(pitchSessions, isEmpty);

      await container
          .read(activeProfileProvider.notifier)
          .setActiveProfile(capstone.id);
      final switchedBack =
          await container.read(activeProfileSessionsProvider.future);
      expect(switchedBack.length, 1);
      expect(switchedBack.first.id, 'cap_run_1');
    });
  });

  group('Sherpa Streaming TelemetryCalculator', () {
    test('SherpaModelLoader invalidates stale cached files on byte-length mismatch',
        () {
      expect(
        SherpaModelLoader.shouldOverwriteCachedModel(
          fileExists: false,
          existingByteLength: 0,
          bundledAssetByteLength: 42845182,
        ),
        isTrue,
      );
      expect(
        SherpaModelLoader.shouldOverwriteCachedModel(
          fileExists: true,
          existingByteLength: 19400128,
          bundledAssetByteLength: 42845182,
        ),
        isTrue,
      );
      expect(
        SherpaModelLoader.shouldOverwriteCachedModel(
          fileExists: true,
          existingByteLength: 42845182,
          bundledAssetByteLength: 42845182,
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
      );
      expect(conv2.samples.length, 2);
      expect(conv2.samples[0], closeTo(0.5, 1e-4));
      expect(conv2.samples[1], closeTo(-1.0, 1e-4));
      expect(conv2.trailingOddByte, isNull);
    });

    test('Formats BPE uppercase segments, combines utterances, and counts contractions',
        () {
      expect(
        TelemetryCalculator.countSpokenWords("WE'RE READY DON'T WORRY IT'S LIVE"),
        9,
      );

      final committed = TelemetryCalculator.combineLiveTranscript(
        committedTranscript: '',
        partialText: "GOOD MORNING EVERYONE I'M THRILLED",
      );
      expect(committed, "Good morning everyone I'm thrilled");

      final combined = TelemetryCalculator.combineLiveTranscript(
        committedTranscript: committed,
        partialText: "WE'RE SHARING OUR RESEARCH TODAY",
      );
      expect(
        combined,
        "Good morning everyone I'm thrilled we're sharing our research today",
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
  });
}
