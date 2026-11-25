import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa_onnx;
import '../domain/telemetry_calculator.dart';
import '../presentation/controllers/speech_capture_gateway.dart';
import 'sherpa_model_loader.dart';

abstract class SherpaWorkerSession {
  void acceptWaveform(Float32List samples);
  bool isReady();
  void decode();
  String currentText();
  bool isEndpoint();
  void reset();
  void dispose();
}

typedef SherpaWorkerSessionFactory = SherpaWorkerSession Function(
  SherpaModelPaths modelPaths,
);

class _NativeSherpaWorkerSession implements SherpaWorkerSession {
  sherpa_onnx.OnlineRecognizer? _recognizer;
  sherpa_onnx.OnlineStream? _stream;

  _NativeSherpaWorkerSession(SherpaModelPaths modelPaths) {
    sherpa_onnx.initBindings();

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
      decodingMethod: 'modified_beam_search',
      maxActivePaths: 4,
      blankPenalty: 1.0,
      enableEndpoint: true,
      rule1MinTrailingSilence: 2.8,
      rule2MinTrailingSilence: 1.4,
      rule3MinUtteranceLength: 25,
    );

    try {
      final recognizer = sherpa_onnx.OnlineRecognizer(config);
      final stream = recognizer.createStream();
      _recognizer = recognizer;
      _stream = stream;
    } catch (_) {
      dispose();
      rethrow;
    }
  }

  bool get _hasActivePointers {
    final recognizer = _recognizer;
    final stream = _stream;
    return recognizer != null &&
        stream != null &&
        recognizer.ptr.address != 0 &&
        stream.ptr.address != 0;
  }

  @override
  void acceptWaveform(Float32List samples) {
    if (!_hasActivePointers || samples.isEmpty) return;
    _stream!.acceptWaveform(samples: samples, sampleRate: 16000);
  }

  @override
  bool isReady() {
    if (!_hasActivePointers) return false;
    return _recognizer!.isReady(_stream!);
  }

  @override
  void decode() {
    if (!_hasActivePointers) return;
    _recognizer!.decode(_stream!);
  }

  @override
  String currentText() {
    if (!_hasActivePointers) return '';
    return _recognizer!.getResult(_stream!).text;
  }

  @override
  bool isEndpoint() {
    if (!_hasActivePointers) return false;
    return _recognizer!.isEndpoint(_stream!);
  }

  @override
  void reset() {
    if (!_hasActivePointers) return;
    _recognizer!.reset(_stream!);
  }

  @override
  void dispose() {
    final stream = _stream;
    _stream = null;
    if (stream != null && stream.ptr.address != 0) {
      try {
        stream.free();
      } catch (_) {}
    }

    final recognizer = _recognizer;
    _recognizer = null;
    if (recognizer != null && recognizer.ptr.address != 0) {
      try {
        recognizer.free();
      } catch (_) {}
    }
  }
}

SherpaWorkerSession _createNativeSherpaSession(SherpaModelPaths modelPaths) {
  return _NativeSherpaWorkerSession(modelPaths);
}

class SherpaWorkerIsolate {
  final SherpaWorkerSessionFactory sessionFactory;

  Isolate? _isolate;
  ReceivePort? _mainReceivePort;
  ReceivePort? _errorPort;
  ReceivePort? _exitPort;
  StreamSubscription<dynamic>? _mainPortSub;
  StreamSubscription<dynamic>? _errorPortSub;
  StreamSubscription<dynamic>? _exitPortSub;
  SendPort? _workerSendPort;
  Completer<void>? _disposedCompleter;

  final StreamController<SherpaDecodeOutcome> _outcomeController =
      StreamController<SherpaDecodeOutcome>.broadcast();

  bool _isReady = false;
  bool _isDisposed = false;

  SherpaWorkerIsolate({
    this.sessionFactory = _createNativeSherpaSession,
  });

  Stream<SherpaDecodeOutcome> get outcomes => _outcomeController.stream;

  bool get isReady => _isReady && !_isDisposed && _workerSendPort != null;

  Future<void> start(SherpaModelPaths modelPaths) async {
    if (_isDisposed) {
      throw StateError('Cannot start a disposed SherpaWorkerIsolate.');
    }
    if (_isReady) return;

    final mainReceivePort = ReceivePort();
    final errorPort = ReceivePort();
    final exitPort = ReceivePort();
    final readyCompleter = Completer<void>();
    final disposedCompleter = Completer<void>();

    _mainReceivePort = mainReceivePort;
    _errorPort = errorPort;
    _exitPort = exitPort;
    _disposedCompleter = disposedCompleter;

    _mainPortSub = mainReceivePort.listen((dynamic message) {
      if (message is! Map) return;
      final String? type = message['type'] as String?;

      if (type == 'ready') {
        _workerSendPort = message['sendPort'] as SendPort?;
        _isReady = _workerSendPort != null;
        if (!readyCompleter.isCompleted) {
          if (_isReady) {
            readyCompleter.complete();
          } else {
            readyCompleter.completeError(
              StateError('Sherpa worker isolate missing SendPort.'),
            );
          }
        }
        return;
      }

      if (type == 'result') {
        if (_isDisposed || _outcomeController.isClosed) return;
        _outcomeController.add(
          SherpaDecodeOutcome(
            partialText: (message['partialText'] as String?) ?? '',
            committedSegment: (message['committedSegment'] as String?) ?? '',
            isEndpoint: (message['isEndpoint'] as bool?) ?? false,
            rms: (message['rms'] as num?)?.toDouble() ?? 0.0,
          ),
        );
        return;
      }

      if (type == 'error') {
        final errText =
            (message['message'] as String?) ?? 'Unknown Sherpa worker error';
        if (!readyCompleter.isCompleted) {
          readyCompleter.completeError(StateError(errText));
        }
        return;
      }

      if (type == 'disposed') {
        if (!disposedCompleter.isCompleted) {
          disposedCompleter.complete();
        }
        return;
      }
    });

    _errorPortSub = errorPort.listen((dynamic errorData) {
      if (!readyCompleter.isCompleted) {
        readyCompleter.completeError(
          StateError('Sherpa worker isolate crashed: $errorData'),
        );
      }
    });

    _exitPortSub = exitPort.listen((dynamic _) {
      if (!readyCompleter.isCompleted) {
        readyCompleter.completeError(
          StateError('Sherpa worker isolate exited before initialization.'),
        );
      }
      if (!disposedCompleter.isCompleted) {
        disposedCompleter.complete();
      }
    });

    try {
      _isolate = await Isolate.spawn<Map<String, Object>>(
        _sherpaWorkerEntryPoint,
        <String, Object>{
          'mainSendPort': mainReceivePort.sendPort,
          'encoderPath': modelPaths.encoderPath,
          'decoderPath': modelPaths.decoderPath,
          'joinerPath': modelPaths.joinerPath,
          'tokensPath': modelPaths.tokensPath,
          'sessionFactory': sessionFactory,
        },
        onError: errorPort.sendPort,
        onExit: exitPort.sendPort,
        debugName: 'SherpaOnnxWorkerIsolate',
      );

      await readyCompleter.future;
    } catch (_) {
      await dispose();
      rethrow;
    }
  }

  void sendPcmChunk(Uint8List pcmBytes) {
    final sendPort = _workerSendPort;
    if (!isReady || sendPort == null || pcmBytes.isEmpty) return;

    sendPort.send(<String, Object>{
      'type': 'pcm',
      'audio': TransferableTypedData.fromList(<Uint8List>[pcmBytes]),
    });
  }

  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    _isReady = false;

    final sendPort = _workerSendPort;
    _workerSendPort = null;

    final disposedCompleter = _disposedCompleter;
    if (sendPort != null &&
        disposedCompleter != null &&
        !disposedCompleter.isCompleted) {
      try {
        sendPort.send(const <String, Object>{'type': 'dispose'});
        await disposedCompleter.future.timeout(
          const Duration(milliseconds: 1500),
        );
      } catch (_) {}
    }

    await _mainPortSub?.cancel();
    _mainPortSub = null;
    await _errorPortSub?.cancel();
    _errorPortSub = null;
    await _exitPortSub?.cancel();
    _exitPortSub = null;

    _mainReceivePort?.close();
    _mainReceivePort = null;
    _errorPort?.close();
    _errorPort = null;
    _exitPort?.close();
    _exitPort = null;

    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;

    if (!_outcomeController.isClosed) {
      await _outcomeController.close();
    }
  }
}

void _sherpaWorkerEntryPoint(Map<String, Object> initMessage) {
  final mainSendPort = initMessage['mainSendPort'] as SendPort;
  final modelPaths = SherpaModelPaths(
    encoderPath: initMessage['encoderPath'] as String,
    decoderPath: initMessage['decoderPath'] as String,
    joinerPath: initMessage['joinerPath'] as String,
    tokensPath: initMessage['tokensPath'] as String,
  );
  final sessionFactory =
      initMessage['sessionFactory'] as SherpaWorkerSessionFactory;

  final workerReceivePort = ReceivePort();
  final whitespacePattern = RegExp(r'\s+');

  SherpaWorkerSession? session;
  int? carryOddByte;
  double preEmphasisSample = 0.0;
  double? agcGain;
  String lastPartialText = '';
  bool isDisposed = false;

  void cleanupSession() {
    isDisposed = true;
    final active = session;
    session = null;
    active?.dispose();
  }

  try {
    session = sessionFactory(modelPaths);
  } catch (e) {
    cleanupSession();
    mainSendPort.send(<String, Object>{
      'type': 'error',
      'message': e.toString(),
    });
    workerReceivePort.close();
    return;
  }

  workerReceivePort.listen((dynamic message) {
    if (message is! Map) return;
    final String? type = message['type'] as String?;

    if (type == 'dispose') {
      cleanupSession();
      mainSendPort.send(const <String, Object>{'type': 'disposed'});
      workerReceivePort.close();
      return;
    }

    if (type == 'pcm') {
      if (isDisposed || session == null) return;
      final transferable = message['audio'] as TransferableTypedData?;
      if (transferable == null) return;

      final Uint8List rawBytes = transferable.materialize().asUint8List();
      if (rawBytes.isEmpty) return;

      final conversion = TelemetryCalculator.convertPcm16ToFloat32(
        rawBytes,
        carryByte: carryOddByte,
        previousSample: preEmphasisSample,
        previousAgcGain: agcGain,
      );
      carryOddByte = conversion.trailingOddByte;
      preEmphasisSample = conversion.trailingSample;
      agcGain = conversion.appliedGain;

      if (conversion.samples.isEmpty || isDisposed || session == null) return;

      final activeSession = session!;
      activeSession.acceptWaveform(conversion.samples);
      while (!isDisposed && activeSession.isReady()) {
        activeSession.decode();
      }

      if (isDisposed || session == null) return;

      final String partialText = activeSession
          .currentText()
          .replaceAll(whitespacePattern, ' ')
          .trim();

      if (partialText.isNotEmpty) {
        lastPartialText = partialText;
      }

      final bool isEndpoint = activeSession.isEndpoint();
      String committedSegment = '';
      if (isEndpoint) {
        final String segmentSource =
            partialText.isNotEmpty ? partialText : lastPartialText;
        if (segmentSource.isNotEmpty) {
          committedSegment = TelemetryCalculator.normalizeRecognizedSegment(
            segmentSource,
            capitalizeFirstLetter: true,
          );
        }
        lastPartialText = '';
        activeSession.reset();
      }

      mainSendPort.send(<String, Object>{
        'type': 'result',
        'partialText': partialText,
        'committedSegment': committedSegment,
        'isEndpoint': isEndpoint,
        'rms': conversion.rms,
      });
    }
  });

  mainSendPort.send(<String, Object>{
    'type': 'ready',
    'sendPort': workerReceivePort.sendPort,
  });
}
