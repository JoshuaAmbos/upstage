import 'package:flutter/foundation.dart';
import 'package:record/record.dart';
import 'hud/data/sherpa_model_loader.dart';
import 'hud/data/sherpa_worker_isolate.dart';

Future<void> runSherpaQuickCheck() async {
  final recorder = AudioRecorder();
  if (!await recorder.hasPermission()) {
    debugPrint('Microphone permission denied.');
    return;
  }

  final paths = await SherpaModelLoader.instance.ensureModelsExtracted();
  final worker = SherpaWorkerIsolate();
  await worker.start(paths);

  final outcomeSub = worker.outcomes.listen((outcome) {
    debugPrint('Partial: ${outcome.partialText}');
  });

  final pcmStream = await recorder.startStream(
    const RecordConfig(
      encoder: AudioEncoder.pcm16bits,
      sampleRate: 16000,
      numChannels: 1,
      androidConfig: AndroidRecordConfig(
        audioSource: AndroidAudioSource.voiceRecognition,
      ),
    ),
  );

  final pcmSub = pcmStream.listen(worker.sendPcmChunk);

  await Future<void>.delayed(const Duration(seconds: 3));
  await pcmSub.cancel();
  await outcomeSub.cancel();
  await recorder.stop();
  await recorder.dispose();
  await worker.dispose();
}
