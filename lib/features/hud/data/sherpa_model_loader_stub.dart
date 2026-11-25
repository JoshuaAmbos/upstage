import 'sherpa_model_loader.dart';

Future<SherpaModelPaths> extractSherpaModelsToDisk() async {
  throw UnsupportedError(
    'Local filesystem model extraction is only supported on IO platforms.',
  );
}
