import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:whisper_ggml/whisper_ggml.dart';

void main() {
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      home: const WhisperQuickTestScreen(),
    ),
  );
}

class WhisperQuickTestScreen extends StatefulWidget {
  const WhisperQuickTestScreen({super.key});

  @override
  State<WhisperQuickTestScreen> createState() => _WhisperQuickTestScreenState();
}

class _WhisperQuickTestScreenState extends State<WhisperQuickTestScreen> {
  final WhisperController _controller = WhisperController();
  final AudioRecorder _recorder = AudioRecorder();

  String _status = 'Tap the button below and speak for 3 seconds.';
  String _transcript = '';
  bool _isBusy = false;

  Future<void> _runWhisperQuickTest() async {
    if (_isBusy) return;

    setState(() {
      _isBusy = true;
      _transcript = '';
      _status = 'Checking microphone permission...';
    });

    try {
      if (!await _recorder.hasPermission()) {
        setState(() => _status = 'Microphone permission denied.');
        return;
      }

      setState(() => _status = 'Preparing Whisper tiny.en model (~75 MB)...');
      await _controller.downloadModel(WhisperModel.tinyEn);

      final tempDir = await getTemporaryDirectory();
      final audioFilePath = '${tempDir.path}/sample_speech.wav';

      setState(() => _status = 'Recording for 3 seconds — speak now!');
      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.wav,
          sampleRate: 16000,
          numChannels: 1,
        ),
        path: audioFilePath,
      );

      await Future.delayed(const Duration(seconds: 3));
      await _recorder.stop();

      if (!File(audioFilePath).existsSync()) {
        setState(() => _status = 'Error: Audio file was not created.');
        return;
      }

      setState(() => _status = 'Transcribing locally...');
      final stopwatch = Stopwatch()..start();

      final result = await _controller.transcribe(
        model: WhisperModel.tinyEn,
        audioPath: audioFilePath,
        lang: 'en',
      );

      stopwatch.stop();
      final text = result?.transcription.text.trim() ?? '';

      setState(() {
        _status = 'Done in ${stopwatch.elapsedMilliseconds} ms';
        _transcript = text.isEmpty ? '(No speech detected)' : text;
      });
    } catch (e) {
      setState(() => _status = 'Error: $e');
    } finally {
      setState(() => _isBusy = false);
    }
  }

  @override
  void dispose() {
    _recorder.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Upstage — Whisper Spike'),
        backgroundColor: Colors.black,
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _status,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, color: Colors.white70),
            ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF161B26),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                _transcript.isEmpty ? '...' : _transcript,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 36),
            SizedBox(
              height: 54,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF6366F1),
                  foregroundColor: Colors.white,
                ),
                onPressed: _isBusy ? null : _runWhisperQuickTest,
                icon: const Icon(Icons.mic_rounded),
                label: Text(_isBusy ? 'Running...' : 'Record & Transcribe (3s)'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}