import 'dart:convert';
import 'dart:typed_data';
import 'package:cce106_upstage/core/database/db_helper.dart';
import 'package:cce106_upstage/core/models/target_profile.dart';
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

Uint8List _generatePcm16Samples(List<int> samples) {
  final byteData = ByteData(samples.length * 2);
  for (int i = 0; i < samples.length; i++) {
    byteData.setInt16(i * 2, samples[i], Endian.little);
  }
  return byteData.buffer.asUint8List();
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

  group('TelemetryCalculator VAD, Adaptive Window & EMA', () {
    test('Builds valid 44-byte RIFF WAVE PCM16 header', () {
      final pcm = Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]);
      final wav = TelemetryCalculator.wrapPcm16AsWav(pcm);

      expect(wav.length, 44 + pcm.length);
      expect(ascii.decode(wav.sublist(0, 4)), 'RIFF');
      expect(ascii.decode(wav.sublist(8, 12)), 'WAVE');
      expect(ascii.decode(wav.sublist(12, 16)), 'fmt ');
      expect(ascii.decode(wav.sublist(36, 40)), 'data');

      final bd = ByteData.sublistView(wav);
      expect(bd.getUint32(4, Endian.little), 36 + pcm.length);
      expect(bd.getUint32(24, Endian.little), 16000);
      expect(bd.getUint32(28, Endian.little), 32000);
      expect(bd.getUint16(34, Endian.little), 16);
      expect(bd.getUint32(40, Endian.little), pcm.length);
    });

    test('Computes PCM16 RMS and skips silent audio chunks via VAD gate', () {
      final silentPcm = _generatePcm16Samples(List<int>.filled(3200, 18));
      final silentMetrics =
          TelemetryCalculator.analyzeChunkVoiceActivity(silentPcm);
      expect(silentMetrics.hasSpeech, isFalse);

      final halfVoicedSamples = <int>[
        ...List<int>.filled(1600, 3500),
        ...List<int>.filled(1600, 10),
      ];
      final voicedPcm = _generatePcm16Samples(halfVoicedSamples);
      final voicedMetrics =
          TelemetryCalculator.analyzeChunkVoiceActivity(voicedPcm);
      expect(voicedMetrics.hasSpeech, isTrue);
      expect(voicedMetrics.firstVoicedFraction, 0.0);
      expect(voicedMetrics.lastVoicedFraction, closeTo(0.5, 0.05));
    });

    test(
        'Fixes cold-start denominator, applies EMA smoothing, and tracks live pauses',
        () {
      final words = TelemetryCalculator.extractSpokenWords(
        '[BLANK_AUDIO] Good evening panel (clears throat) welcome today ... [Music]',
      );
      expect(words, ['Good', 'evening', 'panel', 'welcome', 'today']);

      expect(
        TelemetryCalculator.extractSpokenWords(
          'Thank you.',
          chunkPeakRms: 0.013,
        ),
        isEmpty,
      );

      final chunkStart = DateTime(2026, 11, 25, 10, 0, 0);
      final chunkEnd = chunkStart.add(const Duration(milliseconds: 2200));
      final timestamps = TelemetryCalculator.distributeWordTimestamps(
        wordCount: 6,
        chunkStart: chunkStart,
        chunkEnd: chunkEnd,
      );
      expect(timestamps.length, 6);

      final earlyRawWpm = TelemetryCalculator.computeAdaptiveRawWpm(
        wordTimestamps: List<DateTime>.from(timestamps),
        now: chunkStart.add(const Duration(milliseconds: 2500)),
        firstSpeechTimestamp: chunkStart,
      );
      expect(earlyRawWpm, closeTo(144.0, 0.01));

      double smoothed = 0.0;
      for (int i = 0; i < 8; i++) {
        smoothed = TelemetryCalculator.applyEmaSmoothing(
          currentSmoothedWpm: smoothed,
          targetRawWpm: earlyRawWpm,
        );
      }
      expect(smoothed, greaterThan(125.0));
      expect(
        TelemetryCalculator.applyEmaSmoothing(
          currentSmoothedWpm: 0.8,
          targetRawWpm: 0.0,
        ),
        0.0,
      );

      final pauseFirst = TelemetryCalculator.evaluateVoicePause(
        now: chunkEnd.add(const Duration(milliseconds: 2400)),
        lastVoiceActivityTime: chunkEnd,
        hasDetectedSpeech: true,
        pauseAlreadyCountedForSilence: false,
      );
      expect(pauseFirst.isIntentionalPause, isTrue);
      expect(pauseFirst.didIncrementPause, isTrue);

      final pauseDebounced = TelemetryCalculator.evaluateVoicePause(
        now: chunkEnd.add(const Duration(milliseconds: 3100)),
        lastVoiceActivityTime: chunkEnd,
        hasDetectedSpeech: true,
        pauseAlreadyCountedForSilence: true,
      );
      expect(pauseDebounced.isIntentionalPause, isTrue);
      expect(pauseDebounced.didIncrementPause, isFalse);
    });
  });
}
