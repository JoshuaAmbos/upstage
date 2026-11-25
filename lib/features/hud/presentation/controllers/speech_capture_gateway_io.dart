import 'dart:async';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import '../../data/sherpa_model_loader.dart';
import '../../data/sherpa_worker_isolate.dart';
import 'speech_capture_gateway.dart';

SpeechCaptureGateway createPlatformSpeechCaptureGateway() =>
    DeviceSpeechCaptureGateway();

class DeviceSpeechCaptureGateway implements SpeechCaptureGateway {
  AudioRecorder? _recorder;
  SherpaWorkerIsolate? _worker;
  StreamSubscription<SherpaDecodeOutcome>? _workerOutcomeSub;
  final StreamController<SherpaDecodeOutcome> _outcomeController =
      StreamController<SherpaDecodeOutcome>.broadcast();

  @override
  Stream<SherpaDecodeOutcome> get decodeOutcomes => _outcomeController.stream;

  Future<void> _disposeWorker() async {
    await _workerOutcomeSub?.cancel();
    _workerOutcomeSub = null;

    final worker = _worker;
    _worker = null;
    if (worker != null) {
      await worker.dispose();
    }
  }

  @override
  Future<MicrophoneAccessResult> requestMicrophoneAccess() async {
    try {
      final status = await Permission.microphone.request();
      if (status.isGranted || status.isLimited) {
        return MicrophoneAccessResult.granted;
      }
      return MicrophoneAccessResult.denied;
    } on MissingPluginException {
      return MicrophoneAccessResult.unavailableInEnvironment;
    } on UnsupportedError {
      return MicrophoneAccessResult.unavailableInEnvironment;
    } catch (_) {
      try {
        _recorder ??= AudioRecorder();
        final allowed = await _recorder!.hasPermission();
        return allowed
            ? MicrophoneAccessResult.granted
            : MicrophoneAccessResult.denied;
      } on MissingPluginException {
        return MicrophoneAccessResult.unavailableInEnvironment;
      } catch (_) {
        return MicrophoneAccessResult.unavailableInEnvironment;
      }
    }
  }

  @override
  Future<void> initializeStreamingRecognizer() async {
    await _disposeWorker();

    try {
      final modelPaths =
          await SherpaModelLoader.instance.ensureModelsExtracted();
      final worker = SherpaWorkerIsolate();
      _worker = worker;
      _workerOutcomeSub = worker.outcomes.listen((outcome) {
        if (!_outcomeController.isClosed) {
          _outcomeController.add(outcome);
        }
      });
      await worker.start(modelPaths);
    } catch (_) {
      SherpaModelLoader.instance.invalidateCache();
      await _disposeWorker();
      rethrow;
    }
  }

  @override
  Future<Stream<Uint8List>> startPcmStream() async {
    _recorder ??= AudioRecorder();
    return _recorder!.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
        androidConfig: AndroidRecordConfig(
          audioSource: AndroidAudioSource.voiceRecognition,
        ),
      ),
    );
  }

  @override
  void feedPcmChunk(Uint8List pcmBytes) {
    _worker?.sendPcmChunk(pcmBytes);
  }

  @override
  Future<void> stopRecording() async {
    final recorder = _recorder;
    if (recorder == null) return;
    try {
      await recorder.stop();
    } catch (_) {}
  }

  @override
  Future<void> releaseResources() async {
    final recorder = _recorder;
    _recorder = null;
    if (recorder != null) {
      try {
        await recorder.dispose();
      } catch (_) {}
    }
    await _disposeWorker();
  }

  @override
  Future<void> openSystemSettings() async {
    try {
      await openAppSettings();
    } catch (_) {}
  }
}
