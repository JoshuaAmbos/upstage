import 'package:flutter/foundation.dart';
import 'package:record/record.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa_onnx;
import 'hud/data/sherpa_model_loader.dart';
import 'hud/domain/telemetry_calculator.dart';

Future<void> runSherpaQuickCheck() async {
  final recorder = AudioRecorder();
  if (!await recorder.hasPermission()) {
    debugPrint('Microphone permission denied.');
    return;
  }

  final paths = await SherpaModelLoader.instance.ensureModelsExtracted();
  sherpa_onnx.initBindings();

  final recognizer = sherpa_onnx.OnlineRecognizer(
    sherpa_onnx.OnlineRecognizerConfig(
      feat: const sherpa_onnx.FeatureConfig(sampleRate: 16000, featureDim: 80),
      model: sherpa_onnx.OnlineModelConfig(
        transducer: sherpa_onnx.OnlineTransducerModelConfig(
          encoder: paths.encoderPath,
          decoder: paths.decoderPath,
          joiner: paths.joinerPath,
        ),
        tokens: paths.tokensPath,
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
    ),
  );
  final stream = recognizer.createStream();

  final pcmStream = await recorder.startStream(
    const RecordConfig(
      encoder: AudioEncoder.pcm16bits,
      sampleRate: 16000,
      numChannels: 1,
    ),
  );

  int? carry;
  final sub = pcmStream.listen((bytes) {
    final conv = TelemetryCalculator.convertPcm16ToFloat32(
      bytes,
      carryByte: carry,
    );
    carry = conv.trailingOddByte;
    if (conv.samples.isEmpty) return;
    stream.acceptWaveform(samples: conv.samples, sampleRate: 16000);
    while (recognizer.isReady(stream)) {
      recognizer.decode(stream);
    }
    debugPrint('Partial: ${recognizer.getResult(stream).text}');
  });

  await Future<void>.delayed(const Duration(seconds: 3));
  await sub.cancel();
  await recorder.stop();
  await recorder.dispose();
  stream.free();
  recognizer.free();
}
