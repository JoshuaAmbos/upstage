import 'dart:io';
import 'dart:isolate';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'sherpa_model_loader.dart';

Future<SherpaModelPaths> extractSherpaModelsToDisk() async {
  final appDocDir = await getApplicationDocumentsDirectory();
  final modelsDir = Directory(p.join(appDocDir.path, 'sherpa_models'));
  if (!await modelsDir.exists()) {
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

    final String targetPath = p.join(modelsDir.path, fileName);
    final targetFile = File(targetPath);
    final bool exists = await targetFile.exists();
    final int existingLength = exists ? await targetFile.length() : 0;

    if (SherpaModelLoader.shouldOverwriteCachedModel(
      fileExists: exists,
      existingByteLength: existingLength,
      bundledAssetByteLength: bundledLength,
    )) {
      final bytes = byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        bundledLength,
      );
      final transferable = TransferableTypedData.fromList([bytes]);
      await Isolate.run(() async {
        final materialized = transferable.materialize().asUint8List();
        await File(targetPath).writeAsBytes(materialized, flush: true);
      });
    }
  }

  return SherpaModelPaths(
    encoderPath: p.join(modelsDir.path, SherpaModelLoader.encoderFileName),
    decoderPath: p.join(modelsDir.path, SherpaModelLoader.decoderFileName),
    joinerPath: p.join(modelsDir.path, SherpaModelLoader.joinerFileName),
    tokensPath: p.join(modelsDir.path, SherpaModelLoader.tokensFileName),
  );
}
