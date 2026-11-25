import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa_onnx;
import '../../data/sherpa_model_loader.dart';
import 'speech_capture_gateway.dart';

SpeechCaptureGateway createPlatformSpeechCaptureGateway() =>
    DeviceSpeechCaptureGateway();

class DeviceSpeechCaptureGateway implements SpeechCaptureGateway {
  static bool _bindingsInitialized = false;

  AudioRecorder? _recorder;
  sherpa_onnx.OnlineRecognizer? _recognizer;
  sherpa_onnx.OnlineStream? _onlineStream;

  bool get _hasActiveNativeSession {
    final recognizer = _recognizer;
    final stream = _onlineStream;
    return _bindingsInitialized &&
        recognizer != null &&
        stream != null &&
        recognizer.ptr.address != 0 &&
        stream.ptr.address != 0;
  }

  void _freeNativeRecognizerAndStream() {
    final stream = _onlineStream;
    _onlineStream = null;
    if (_bindingsInitialized && stream != null && stream.ptr.address != 0) {
      try {
        stream.free();
      } catch (_) {}
    }

    final recognizer = _recognizer;
    _recognizer = null;
    if (_bindingsInitialized &&
        recognizer != null &&
        recognizer.ptr.address != 0) {
      try {
        recognizer.free();
      } catch (_) {}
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
    final modelPaths = await SherpaModelLoader.instance.ensureModelsExtracted();

    if (!_bindingsInitialized) {
      sherpa_onnx.initBindings();
      _bindingsInitialized = true;
    }

    _freeNativeRecognizerAndStream();

    final config = sherpa_onnx.OnlineRecognizerConfig(
      feat: const sherpa_onnx.FeatureConfig(
        sampleRate: 16000,
        featureDim: 80,
      ),
      model: sherpa_onnx.OnlineModelConfig(
        transducer: sherpa_onnx.OnlineTransducerModelConfig(
          encoder: modelPaths.encoderPath,
          decoder: modelPaths.decoderPath,
          joiner: modelPaths.joinerPath,
        ),
        tokens: modelPaths.tokensPath,
        numThreads: 2,
        provider: 'cpu',
        debug: false,
        modelType: '',
      ),
      decodingMethod: 'greedy_search',
      enableEndpoint: true,
      rule1MinTrailingSilence: 2.4,
      rule2MinTrailingSilence: 1.2,
      rule3MinUtteranceLength: 20,
    );

    try {
      final recognizer = sherpa_onnx.OnlineRecognizer(config);
      final stream = recognizer.createStream();
      _recognizer = recognizer;
      _onlineStream = stream;
    } catch (e) {
      SherpaModelLoader.instance.invalidateCache();
      _freeNativeRecognizerAndStream();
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
      ),
    );
  }

  @override
  SherpaDecodeOutcome acceptAndDecodeWaveform(Float32List samples) {
    if (samples.isEmpty || !_hasActiveNativeSession) {
      return const SherpaDecodeOutcome(partialText: '', isEndpoint: false);
    }

    final recognizer = _recognizer!;
    final stream = _onlineStream!;

    stream.acceptWaveform(samples: samples, sampleRate: 16000);
    while (_hasActiveNativeSession && recognizer.isReady(stream)) {
      recognizer.decode(stream);
    }

    if (!_hasActiveNativeSession) {
      return const SherpaDecodeOutcome(partialText: '', isEndpoint: false);
    }

    final partialText = recognizer.getResult(stream).text.trim();
    final endpointReached = recognizer.isEndpoint(stream);
    if (endpointReached) {
      recognizer.reset(stream);
    }

    return SherpaDecodeOutcome(
      partialText: partialText,
      isEndpoint: endpointReached,
    );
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
    _freeNativeRecognizerAndStream();
  }

  @override
  Future<void> openSystemSettings() async {
    try {
      await openAppSettings();
    } catch (_) {}
  }
}
