abstract final class AppAssets {
  static const String logo = 'assets/logo/upstage_logo.png';
  static const String speechGraphics = 'assets/images/speech_graphics.png';
  static const String profilesGraphics = 'assets/images/profiles_graphics.png';

  static const String userAvatarsDir = 'assets/user_avatars';

  static final List<String> userAvatars = List<String>.unmodifiable(
    List<String>.generate(
      17,
      (index) => '$userAvatarsDir/vibrent_${index + 1}.png',
    ),
  );

  static bool isValidUserAvatar(String assetPath) =>
      userAvatars.contains(assetPath);
}
