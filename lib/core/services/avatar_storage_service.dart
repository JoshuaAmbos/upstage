import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

abstract class AvatarImagePicker {
  Future<Uint8List?> pickImage(ImageSource source);
}

class DeviceAvatarImagePicker implements AvatarImagePicker {
  final ImagePicker _picker;

  DeviceAvatarImagePicker([ImagePicker? picker])
      : _picker = picker ?? ImagePicker();

  @override
  Future<Uint8List?> pickImage(ImageSource source) async {
    final file = await _picker.pickImage(
      source: source,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 85,
    );
    if (file == null) return null;
    return file.readAsBytes();
  }
}

final avatarImagePickerProvider = Provider<AvatarImagePicker>((ref) {
  return DeviceAvatarImagePicker();
});

final avatarStorageServiceProvider = Provider<AvatarStorageService>((ref) {
  return AvatarStorageService();
});

class AvatarStorageService {
  static const String _folderName = 'user_avatars';
  static int _saveSequence = 0;

  final Future<Directory> Function() _directoryResolver;

  AvatarStorageService({
    Future<Directory> Function()? directoryResolver,
  }) : _directoryResolver = directoryResolver ?? getApplicationDocumentsDirectory;

  Future<Directory> _resolveAvatarDir() async {
    final docsDir = await _directoryResolver();
    final dir = Directory(p.join(docsDir.path, _folderName));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<String> saveAvatarBytes(
    Uint8List bytes, {
    String? previousLocalPath,
  }) async {
    final dir = await _resolveAvatarDir();
    _saveSequence += 1;
    final fileName =
        'avatar_${DateTime.now().microsecondsSinceEpoch}_$_saveSequence.jpg';
    final file = File(p.join(dir.path, fileName));
    await file.writeAsBytes(bytes, flush: true);

    if (previousLocalPath != null && previousLocalPath != file.path) {
      await deleteLocalAvatar(previousLocalPath);
    }
    return file.path;
  }

  Future<Uint8List?> readLocalBytes(String? path) async {
    if (path == null || path.isEmpty) return null;
    final file = File(path);
    if (!await file.exists()) return null;
    return file.readAsBytes();
  }

  Future<void> deleteLocalAvatar(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }
}
