import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:whisper_ggml/whisper_ggml.dart';

Future<void> runWhisperQuickTest() async {
  final controller = WhisperController();
  final recorder = AudioRecorder();

  // check mic permissions
  if (!await recorder.hasPermission()) {
    debugPrint('Microphone permission denied.');
    return;
  }

  // download the tiny.en model (~75 MB) once (skips if exists locally)
  debugPrint('Preparing Whiper model...');
  await controller.downloadModel(WhisperModel.tinyEn);

  // build a writable file path inside app's temp directory
  final tempDir = await getTemporaryDirectory();
  final audioFilePath = '${tempDir.path}/sample_speech.wav';

  // record
  debugPrint('Recording for 3 seconds - speak now...');
  await recorder.start(
    const RecordConfig(
      encoder: AudioEncoder.wav,
      sampleRate: 16000,
      numChannels: 1
    ),
    path: audioFilePath,
  );

  await Future.delayed(const Duration(seconds: 3));
  await recorder.stop();

  // verify the file exists before passing it to Whisper
  if (!File(audioFilePath).existsSync()) {
    debugPrint('Recording failed: file not found at $audioFilePath');
    return;
  }

  // transcribe
  debugPrint('Transcribing...');
  final result = await controller.transcribe(
    model: WhisperModel.tinyEn,
    audioPath: audioFilePath,
    lang: 'en'
  ); 

  debugPrint('Result: ${result?.transcription.text}');
  await recorder.dispose();
}