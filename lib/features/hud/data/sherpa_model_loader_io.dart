import 'dart:io';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'sherpa_model_loader.dart';

Future<SherpaModelPaths> extractSherpaModelsToDisk() async {
  final appDocDir = await getApplicationDocumentsDirectory();
  final modelsDir = Directory(p.join(appDocDir.path, 'sherpa_models'));
  if (!modelsDir.existsSync()) {
    await modelsDir.create(recursive: true);
  }

  const requiredFiles = [
    SherpaModelLoader.encoderFileName,
    SherpaModelLoader.decoderFileName,
    SherpaModelLoader.joinerFileName,
    SherpaModelLoader.tokensFileName,
  ];

  for (final fileName in requiredFiles) {
    final assetKey = '${SherpaModelLoader.assetDirectory}/$fileName';
    final byteData = await rootBundle.load(assetKey);
    final int bundledLength = byteData.lengthInBytes;

    final targetFile = File(p.join(modelsDir.path, fileName));
    final bool exists = targetFile.existsSync();
    final int existingLength = exists ? targetFile.lengthSync() : 0;

    if (SherpaModelLoader.shouldOverwriteCachedModel(
      fileExists: exists,
      existingByteLength: existingLength,
      bundledAssetByteLength: bundledLength,
    )) {
      final bytes = byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        bundledLength,
      );
      await targetFile.writeAsBytes(bytes, flush: true);
    }
  }

  return SherpaModelPaths(
    encoderPath: p.join(modelsDir.path, SherpaModelLoader.encoderFileName),
    decoderPath: p.join(modelsDir.path, SherpaModelLoader.decoderFileName),
    joinerPath: p.join(modelsDir.path, SherpaModelLoader.joinerFileName),
    tokensPath: p.join(modelsDir.path, SherpaModelLoader.tokensFileName),
  );
}
