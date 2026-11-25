import 'package:flutter/foundation.dart';
import 'sherpa_model_loader_stub.dart'
    if (dart.library.io) 'sherpa_model_loader_io.dart';

@immutable
class SherpaModelPaths {
  final String encoderPath;
  final String decoderPath;
  final String joinerPath;
  final String tokensPath;

  const SherpaModelPaths({
    required this.encoderPath,
    required this.decoderPath,
    required this.joinerPath,
    required this.tokensPath,
  });
}

class SherpaModelLoader {
  SherpaModelLoader._();

  static final SherpaModelLoader instance = SherpaModelLoader._();

  static const String assetDirectory = 'assets/models';
  static const String encoderFileName = 'encoder.onnx';
  static const String decoderFileName = 'decoder.onnx';
  static const String joinerFileName = 'joiner.onnx';
  static const String tokensFileName = 'tokens.txt';

  SherpaModelPaths? _cachedPaths;

  static bool shouldOverwriteCachedModel({
    required bool fileExists,
    required int existingByteLength,
    required int bundledAssetByteLength,
  }) {
    if (!fileExists || existingByteLength <= 0) return true;
    return existingByteLength != bundledAssetByteLength;
  }

  void invalidateCache() {
    _cachedPaths = null;
  }

  Future<SherpaModelPaths> ensureModelsExtracted() async {
    if (_cachedPaths != null) {
      return _cachedPaths!;
    }
    final extracted = await extractSherpaModelsToDisk();
    _cachedPaths = extracted;
    return extracted;
  }
}
