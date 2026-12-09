import 'dart:convert';
import 'dart:io';
import 'package:cce106_upstage/core/constants/app_assets.dart';
import 'package:cce106_upstage/core/database/db_helper.dart';
import 'package:cce106_upstage/core/database/tables.dart';
import 'package:cce106_upstage/core/models/target_profile.dart';
import 'package:cce106_upstage/core/models/user_avatar.dart';
import 'package:cce106_upstage/core/providers/app_preferences_provider.dart';
import 'package:cce106_upstage/core/services/avatar_storage_service.dart';
import 'package:cce106_upstage/core/theme/app_theme.dart';
import 'package:cce106_upstage/core/widgets/speaker_avatar.dart';
import 'package:cce106_upstage/features/home/presentation/home_screen.dart';
import 'package:cce106_upstage/features/hud/presentation/hud_screen.dart';
import 'package:cce106_upstage/features/me/presentation/me_screen.dart';
import 'package:cce106_upstage/features/me/presentation/widgets/avatar_picker_sheet.dart';
import 'package:cce106_upstage/features/profiles/domain/speech_profile.dart';
import 'package:cce106_upstage/features/profiles/presentation/profiles_screen.dart';
import 'package:cce106_upstage/features/profiles/presentation/providers/profile_providers.dart';
import 'package:cce106_upstage/features/profiles/presentation/widgets/profile_editor_sheet.dart';
import 'package:cce106_upstage/features/sessions/domain/rehearsal_session.dart';
import 'package:cce106_upstage/features/sessions/presentation/widgets/session_detail_sheet.dart';
import 'package:cce106_upstage/screens/onboarding/onboarding_ready_screen.dart';
import 'package:cce106_upstage/screens/onboarding/what_is_your_name_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// 1x1 transparent PNG bytes.
final Uint8List _samplePngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

class _FakeAvatarImagePicker implements AvatarImagePicker {
  final Uint8List? bytesToReturn;
  ImageSource? lastSource;

  _FakeAvatarImagePicker(this.bytesToReturn);

  @override
  Future<Uint8List?> pickImage(ImageSource source) async {
    lastSource = source;
    return bytesToReturn;
  }
}

class _SyncTestAvatarStorageService extends AvatarStorageService {
  final Directory rootDir;
  int _counter = 0;

  _SyncTestAvatarStorageService(this.rootDir);

  @override
  Future<String> saveAvatarBytes(
    Uint8List bytes, {
    String? previousLocalPath,
  }) async {
    _counter += 1;
    final file = File('${rootDir.path}/avatar_$_counter.jpg');
    file.writeAsBytesSync(bytes, flush: true);
    if (previousLocalPath != null && previousLocalPath != file.path) {
      await deleteLocalAvatar(previousLocalPath);
    }
    return file.path;
  }

  @override
  Future<Uint8List?> readLocalBytes(String? path) async {
    if (path == null || path.isEmpty) return null;
    final file = File(path);
    return file.existsSync() ? file.readAsBytesSync() : null;
  }

  @override
  Future<void> deleteLocalAvatar(String? path) async {
    if (path == null || path.isEmpty) return;
    final file = File(path);
    if (file.existsSync()) {
      file.deleteSync();
    }
  }
}

Future<DbHelper> _openTestDb() async {
  sqfliteFfiInit();
  final db = await databaseFactoryFfiNoIsolate.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: 1,
      onConfigure: DbHelper.configureDatabase,
      onCreate: DbHelper.createSchema,
    ),
  );
  return DbHelper.withDatabase(db);
}

void main() {
  setUp(() {
    AppPrefsCache.resetForTesting();
    SharedPreferences.setMockInitialValues({
      AppPrefsKeys.speakerName: 'Joshua Ambos',
      AppPrefsKeys.onboardingCompleted: true,
    });
  });

  test('AppAssets exposes all 17 predefined avatars and UserAvatar serializes sync refs', () {
    expect(AppAssets.userAvatars.length, 17);
    expect(
      AppAssets.userAvatars.first,
      'assets/user_avatars/vibrent_1.png',
    );
    expect(
      AppAssets.userAvatars.last,
      'assets/user_avatars/vibrent_17.png',
    );

    expect(UserAvatar.none.toSyncString(), 'none');
    expect(UserAvatar.fromSyncString('none'), UserAvatar.none);

    final preset = UserAvatar.preset(AppAssets.userAvatars[2]);
    expect(preset.isPreset, isTrue);
    expect(preset.displayLabel, 'Avatar #3');
    expect(
      preset.toSyncString(),
      'preset:assets/user_avatars/vibrent_3.png',
    );
    expect(UserAvatar.fromSyncString(preset.toSyncString()), preset);

    // Invalid preset falls back to none.
    expect(
      UserAvatar.fromSyncString('preset:assets/user_avatars/unknown.png'),
      UserAvatar.none,
    );

    // Local-only custom image waits for upload before syncing remote path.
    final pendingUpload = UserAvatar.custom(localFilePath: '/tmp/avatar.jpg');
    expect(pendingUpload.needsRemoteUpload, isTrue);
    expect(pendingUpload.toSyncString(), isNull);

    final syncedCustom = pendingUpload.copyWith(
      remoteStoragePath: 'user-1/avatar_123.jpg',
    );
    expect(syncedCustom.needsRemoteUpload, isFalse);
    expect(syncedCustom.toSyncString(), 'storage:user-1/avatar_123.jpg');
    expect(
      UserAvatar.fromSyncString('storage:user-1/avatar_123.jpg'),
      UserAvatar.custom(remoteStoragePath: 'user-1/avatar_123.jpg'),
    );
  });

  test('PrefsSyncStore snapshots and applies avatar_ref cleanly', () async {
    final preset = UserAvatar.preset(AppAssets.userAvatars[6]);
    await PrefsSyncStore.applyRemote(avatar: preset);
    final snapshot = await PrefsSyncStore.snapshot();
    expect(
      snapshot['avatar_ref'],
      'preset:assets/user_avatars/vibrent_7.png',
    );
    expect(AppPrefsCache.userAvatar, preset);
  });

  testWidgets(
      'MeScreen lets user pick predefined avatar, upload custom image, and reset to initials',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final tempDir = Directory.systemTemp.createTempSync('upstage_avatar_test_');
    addTearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    final db = await _openTestDb();
    addTearDown(db.close);
    final fakePicker = _FakeAvatarImagePicker(_samplePngBytes);
    final storageService = _SyncTestAvatarStorageService(tempDir);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dbHelperProvider.overrideWithValue(db),
          avatarImagePickerProvider.overrideWithValue(fakePicker),
          avatarStorageServiceProvider.overrideWithValue(storageService),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(body: MeScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Initially displays speaker initial 'J'.
    expect(find.text('J'), findsOneWidget);
    expect(find.text('Initials'), findsOneWidget);

    // Open AvatarPickerSheet via MeScreen avatar button.
    await tester.tap(find.byKey(MeScreen.avatarButtonKey));
    await tester.pumpAndSettle();
    expect(find.text('Choose Profile Avatar'), findsOneWidget);
    expect(
      find.text('Avatars by alohe/avatars (github.com/alohe/avatars)'),
      findsOneWidget,
    );

    // Pick predefined avatar #4 (updates both preview card and MeScreen behind sheet).
    await tester.tap(find.byKey(const ValueKey('avatar_preset_4')));
    await tester.pumpAndSettle();
    expect(find.text('Avatar #4'), findsNWidgets(2));

    // Upload custom image from gallery.
    await tester.tap(find.byKey(AvatarPickerSheet.galleryButtonKey));
    await tester.pumpAndSettle();
    expect(fakePicker.lastSource, ImageSource.gallery);
    expect(find.text('Custom Photo'), findsNWidgets(2));
    expect(AppPrefsCache.userAvatar.isCustom, isTrue);
    final savedFile = File(AppPrefsCache.userAvatar.localFilePath!);
    expect(savedFile.existsSync(), isTrue);

    // Close picker and confirm MeScreen displays Custom Photo.
    await tester.ensureVisible(find.byKey(AvatarPickerSheet.doneButtonKey));
    await tester.tap(find.byKey(AvatarPickerSheet.doneButtonKey));
    await tester.pumpAndSettle();
    expect(find.text('Custom Photo'), findsOneWidget);

    // Re-open via Account Details row and reset back to initials.
    await tester.ensureVisible(find.byKey(MeScreen.editAvatarTileKey));
    await tester.tap(find.byKey(MeScreen.editAvatarTileKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(AvatarPickerSheet.resetButtonKey));
    await tester.pumpAndSettle();
    expect(savedFile.existsSync(), isFalse);
    expect(AppPrefsCache.userAvatar, UserAvatar.none);

    await tester.ensureVisible(find.byKey(AvatarPickerSheet.doneButtonKey));
    await tester.tap(find.byKey(AvatarPickerSheet.doneButtonKey));
    await tester.pumpAndSettle();
    expect(find.text('J'), findsOneWidget);
    expect(find.text('Initials'), findsOneWidget);
  });

  testWidgets('HudScreen displays selected speaker avatar on the left of live transcript',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final preset = UserAvatar.preset(AppAssets.userAvatars[1]);
    await PrefsSyncStore.applyRemote(avatar: preset);
    AppPrefsCache.speakerName = 'Joshua';

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const HudScreen(autoTick: false),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    final avatarWidget = tester.widget<SpeakerAvatar>(
      find.byKey(HudScreen.transcriptAvatarKey),
    );
    expect(avatarWidget.avatar, preset);

    final avatarRect = tester.getRect(find.byKey(HudScreen.transcriptAvatarKey));
    final labelRect = tester.getRect(find.text('LIVE TRANSCRIPT'));
    expect(avatarRect.right, lessThan(labelRect.left));

    // Tapping the avatar toggles live transcript visibility.
    await tester.tap(find.byKey(HudScreen.transcriptAvatarKey));
    await tester.pump();
    expect(
      find.text('Transcript hidden • Tap avatar to show'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.visibility_off_rounded), findsOneWidget);

    await tester.tap(find.byKey(HudScreen.transcriptAvatarKey));
    await tester.pump();
    expect(
      find.text('Start speaking to see live transcript...'),
      findsOneWidget,
    );
  });

  testWidgets('HomeScreen header avatar opens AvatarPickerSheet without overflow on 320px width',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final db = await _openTestDb();
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [dbHelperProvider.overrideWithValue(db)],
        child: const MaterialApp(
          home: Scaffold(body: HomeScreen(speakerName: 'Alexander Hamilton')),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(HomeScreen.avatarButtonKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Choose Profile Avatar'), findsOneWidget);
  });

  testWidgets('Onboarding name step selects avatar and Stage Pass displays it',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final formKey = GlobalKey<FormState>();
    final nameController = TextEditingController(text: 'Josh');
    addTearDown(nameController.dispose);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: WhatIsYourNameStep(
              formKey: formKey,
              controller: nameController,
              onSubmit: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('onboarding_avatar_preset_3')));
    await tester.pumpAndSettle();
    expect(
      AppPrefsCache.userAvatar,
      UserAvatar.preset(AppAssets.userAvatars[2]),
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: OnboardingReadyStep(
              speakerName: 'Josh',
              profile: TargetProfile.presets.first,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final passAvatar = tester.widget<SpeakerAvatar>(
      find.byKey(OnboardingReadyStep.stagePassAvatarKey),
    );
    expect(passAvatar.avatar, UserAvatar.preset(AppAssets.userAvatars[2]));
  });

  testWidgets('SessionDetailSheet shows transcript speaker badge and Rehearsal Card summary',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    String? clipboardText;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        final args = Map<String, dynamic>.from(call.arguments as Map);
        clipboardText = args['text'] as String?;
      }
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    final db = await _openTestDb();
    addTearDown(db.close);
    AppPrefsCache.showTranscriptInSessions = true;
    await PrefsSyncStore.applyRemote(
      avatar: UserAvatar.preset(AppAssets.userAvatars[4]),
    );

    final profile = SpeechProfile.defaultCapstone();
    final session = RehearsalSession(
      id: 'summary_card_run_1',
      profileId: profile.id,
      startTimestamp: 1700000100000,
      actualDurationSeconds: 90,
      totalWords: 210,
      averageWpm: 140.0,
      pauseCount: 2,
      paceConsistencyScore: 91.0,
      transcript: 'Good morning judges, here is our capstone summary.',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [dbHelperProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: SessionDetailSheet(
              session: session,
              profile: profile,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    expect(
      find.byKey(SessionDetailSheet.transcriptSpeakerBadgeKey),
      findsOneWidget,
    );

    await tester.tap(find.byKey(SessionDetailSheet.shareSummaryButtonKey));
    await tester.pumpAndSettle();
    expect(find.text('Rehearsal Card'), findsOneWidget);
    expect(find.text('UPSTAGE'), findsOneWidget);

    await tester.tap(find.text('Copy Text'));
    await tester.pump();
    expect(clipboardText, contains('Upstage Rehearsal Summary'));
    expect(clipboardText, contains('140 WPM'));
  });

  testWidgets('ProfileEditorSheet saves per-profile badge to SQLite v4 and shows on ProfilesScreen',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    expect(DbTables.databaseVersion, 4);
    final db = await _openTestDb();
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [dbHelperProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const Scaffold(body: ProfilesScreen()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.byKey(ProfilesScreen.createProfileButtonKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.enterText(
      find.byKey(ProfileEditorSheet.titleFieldKey),
      'Board Pitch',
    );
    await tester.tap(find.byKey(ProfileEditorSheet.badgePickerButtonKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Profile Badge'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('avatar_preset_6')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.ensureVisible(find.byKey(AvatarPickerSheet.doneButtonKey));
    await tester.tap(find.byKey(AvatarPickerSheet.doneButtonKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.ensureVisible(find.byKey(ProfileEditorSheet.submitButtonKey));
    await tester.tap(find.byKey(ProfileEditorSheet.submitButtonKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final profiles = await db.getAllProfiles();
    final created = profiles.firstWhere((p) => p.title == 'Board Pitch');
    expect(
      created.avatarRef,
      'preset:assets/user_avatars/vibrent_6.png',
    );
    expect(
      created.resolvedAvatar,
      UserAvatar.preset(AppAssets.userAvatars[5]),
    );
  });
}
