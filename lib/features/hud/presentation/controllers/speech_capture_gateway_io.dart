import 'dart:io';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:whisper_ggml/whisper_ggml.dart';
import 'speech_capture_gateway.dart';

SpeechCaptureGateway createPlatformSpeechCaptureGateway() =>
    DeviceSpeechCaptureGateway();

class DeviceSpeechCaptureGateway implements SpeechCaptureGateway {
  final WhisperController _whisperController = WhisperController();
  AudioRecorder? _recorder;
  String? _cachedTempDirPath;
  bool _hasLoadedNativeModel = false;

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
  Future<void> prepareWhisperModel() async {
    await _whisperController.downloadModel(WhisperModel.tinyEn);
  }

  @override
  Future<Stream<Uint8List>> startPcmStream() async {
    _recorder ??= AudioRecorder();
    return _recorder!.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
      ),
    );
  }

  @override
  Future<String> writeWavChunk(
    Uint8List wavBytes, {
    required int slotIndex,
  }) async {
    _cachedTempDirPath ??= (await getTemporaryDirectory()).path;
    final fileName = (slotIndex % 2 == 0) ? 'chunk_a.wav' : 'chunk_b.wav';
    final wavPath = '$_cachedTempDirPath/$fileName';
    final wavFile = File(wavPath);
    await wavFile.writeAsBytes(wavBytes, flush: true);
    return wavPath;
  }

  @override
  Future<String?> transcribeWavFile(String wavPath) async {
    _hasLoadedNativeModel = true;
    final result = await _whisperController.transcribe(
      model: WhisperModel.tinyEn,
      audioPath: wavPath,
      lang: 'en',
      suppressNonSpeechTokens: true,
      noContext: true,
      maxContext: 0,
      keepModelLoaded: true,
    );
    return result?.transcription.text;
  }

  @override
  Future<void> stopRecording() async {
    if (_recorder == null) return;
    try {
      await _recorder!.stop();
    } catch (_) {}
  }

  @override
  Future<void> releaseResources() async {
    if (_recorder != null) {
      try {
        await _recorder!.dispose();
      } catch (_) {}
      _recorder = null;
    }
    if (_hasLoadedNativeModel) {
      _hasLoadedNativeModel = false;
      try {
        await _whisperController.releaseModel();
      } catch (_) {}
    }
  }

  @override
  Future<void> openSystemSettings() async {
    try {
      await openAppSettings();
    } catch (_) {}
  }
}
