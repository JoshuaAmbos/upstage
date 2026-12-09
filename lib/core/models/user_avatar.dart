import 'package:flutter/foundation.dart';
import '../constants/app_assets.dart';

enum UserAvatarType {
  none,
  preset,
  custom,
}

@immutable
class UserAvatar {
  static const String _presetPrefix = 'preset:';
  static const String _storagePrefix = 'storage:';
  static const String _noneValue = 'none';

  final UserAvatarType type;
  final String? assetPath;
  final String? localFilePath;
  final String? remoteStoragePath;

  const UserAvatar._({
    required this.type,
    this.assetPath,
    this.localFilePath,
    this.remoteStoragePath,
  });

  static const UserAvatar none = UserAvatar._(type: UserAvatarType.none);

  factory UserAvatar.preset(String assetPath) {
    if (!AppAssets.isValidUserAvatar(assetPath)) {
      return UserAvatar.none;
    }
    return UserAvatar._(
      type: UserAvatarType.preset,
      assetPath: assetPath,
    );
  }

  factory UserAvatar.custom({
    String? localFilePath,
    String? remoteStoragePath,
  }) {
    final cleanLocal = localFilePath?.trim();
    final cleanRemote = remoteStoragePath?.trim();
    final hasLocal = cleanLocal != null && cleanLocal.isNotEmpty;
    final hasRemote = cleanRemote != null && cleanRemote.isNotEmpty;
    if (!hasLocal && !hasRemote) {
      return UserAvatar.none;
    }
    return UserAvatar._(
      type: UserAvatarType.custom,
      localFilePath: hasLocal ? cleanLocal : null,
      remoteStoragePath: hasRemote ? cleanRemote : null,
    );
  }

  bool get isNone => type == UserAvatarType.none;
  bool get isPreset => type == UserAvatarType.preset && assetPath != null;
  bool get isCustom => type == UserAvatarType.custom;

  bool get needsRemoteUpload =>
      isCustom &&
      localFilePath != null &&
      localFilePath!.isNotEmpty &&
      (remoteStoragePath == null || remoteStoragePath!.isEmpty);

  String get displayLabel {
    switch (type) {
      case UserAvatarType.none:
        return 'Initials';
      case UserAvatarType.preset:
        final idx = assetPath != null
            ? AppAssets.userAvatars.indexOf(assetPath!)
            : -1;
        return idx >= 0 ? 'Avatar #${idx + 1}' : 'Preset Avatar';
      case UserAvatarType.custom:
        return 'Custom Photo';
    }
  }

  UserAvatar copyWith({
    String? localFilePath,
    String? remoteStoragePath,
  }) {
    if (type != UserAvatarType.custom) return this;
    return UserAvatar.custom(
      localFilePath: localFilePath ?? this.localFilePath,
      remoteStoragePath: remoteStoragePath ?? this.remoteStoragePath,
    );
  }

  /// Serializes the avatar reference stored in Supabase `user_preferences.avatar_ref`.
  /// Returns `null` if a local custom photo has not been uploaded to Storage yet.
  String? toSyncString() {
    switch (type) {
      case UserAvatarType.none:
        return _noneValue;
      case UserAvatarType.preset:
        return '$_presetPrefix$assetPath';
      case UserAvatarType.custom:
        final remote = remoteStoragePath;
        if (remote == null || remote.isEmpty) return null;
        return '$_storagePrefix$remote';
    }
  }

  static UserAvatar fromSyncString(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty || trimmed == _noneValue) {
      return UserAvatar.none;
    }
    if (trimmed.startsWith(_presetPrefix)) {
      final path = trimmed.substring(_presetPrefix.length);
      return UserAvatar.preset(path);
    }
    if (trimmed.startsWith(_storagePrefix)) {
      final remotePath = trimmed.substring(_storagePrefix.length);
      return UserAvatar.custom(remoteStoragePath: remotePath);
    }
    return UserAvatar.none;
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is UserAvatar &&
            other.type == type &&
            other.assetPath == assetPath &&
            other.localFilePath == localFilePath &&
            other.remoteStoragePath == remoteStoragePath);
  }

  @override
  int get hashCode =>
      Object.hash(type, assetPath, localFilePath, remoteStoragePath);
}
