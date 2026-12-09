import 'dart:convert';
import 'dart:io';
import 'package:cce106_upstage/core/constants/app_assets.dart';
import 'package:cce106_upstage/core/database/db_helper.dart';
import 'package:cce106_upstage/core/database/tables.dart';
import 'package:cce106_upstage/core/models/target_profile.dart';
import 'package:cce106_upstage/core/models/user_avatar.dart';
import 'package:cce106_upstage/core/providers/app_preferences_provider.dart';
import 'package:cce106_upstage/core/providers/auth_provider.dart';
import 'package:cce106_upstage/core/services/auth_provider_bridge.dart';
import 'package:cce106_upstage/core/services/avatar_storage_service.dart';
import 'package:cce106_upstage/core/services/sync_service.dart';
import 'package:cce106_upstage/core/theme/app_theme.dart';
import 'package:cce106_upstage/core/widgets/speaker_avatar.dart';
import 'package:cce106_upstage/core/widgets/supabase_auth_dialog.dart';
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
import 'package:supabase_flutter/supabase_flutter.dart';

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

  testWidgets('ProfileEditorSheet does not expose Speech Profile badge and saves cleanly',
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

    expect(find.text('Profile Badge'), findsNothing);

    await tester.enterText(
      find.byKey(ProfileEditorSheet.titleFieldKey),
      'Board Pitch',
    );
    await tester.ensureVisible(find.byKey(ProfileEditorSheet.submitButtonKey));
    await tester.tap(find.byKey(ProfileEditorSheet.submitButtonKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final profiles = await db.getAllProfiles();
    expect(profiles.any((p) => p.title == 'Board Pitch'), isTrue);
  });

  test('UserAvatarNotifier schedules sync on preset, custom, and clear updates',
      () async {
    final tempDir = Directory.systemTemp.createTempSync('upstage_avatar_sync_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    final storage = _SyncTestAvatarStorageService(tempDir);
    late _RecordingSyncService recordingSync;

    final container = ProviderContainer(
      overrides: [
        avatarStorageServiceProvider.overrideWithValue(storage),
        syncServiceProvider.overrideWith((ref) {
          recordingSync = _RecordingSyncService(ref);
          return recordingSync;
        }),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(userAvatarProvider.notifier);

    await notifier.setPresetAvatar(AppAssets.userAvatars[0]);
    expect(recordingSync.scheduleSyncCalls, 1);
    expect(await PrefsSyncStore.isPending(), isTrue);

    await notifier.setCustomAvatarBytes(_samplePngBytes);
    expect(recordingSync.scheduleSyncCalls, 2);
    expect(container.read(userAvatarProvider).isCustom, isTrue);

    await notifier.clearAvatar();
    expect(recordingSync.scheduleSyncCalls, 3);
    expect(container.read(userAvatarProvider), UserAvatar.none);
  });

  test('ActiveProfileNotifier.build hydrates activeProfileId without dirtying prefsSyncPending',
      () async {
    final db = await _openTestDb();
    addTearDown(db.close);

    final container = ProviderContainer(
      overrides: [dbHelperProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);

    final active = await container.read(activeProfileProvider.future);
    expect(AppPrefsCache.activeProfileId, active.id);
    expect(await PrefsSyncStore.isPending(), isFalse);
  });

  test('AuthController.resetLocalDataIfUserChanged clears user avatar and deletes local file',
      () async {
    final tempDir = Directory.systemTemp.createTempSync('upstage_avatar_reset_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    final storage = _SyncTestAvatarStorageService(tempDir);
    final db = await _openTestDb();
    addTearDown(db.close);

    final container = ProviderContainer(
      overrides: [
        dbHelperProvider.overrideWithValue(db),
        avatarStorageServiceProvider.overrideWithValue(storage),
      ],
    );
    addTearDown(container.dispose);

    await container
        .read(userAvatarProvider.notifier)
        .setCustomAvatarBytes(_samplePngBytes);
    final localPath = container.read(userAvatarProvider).localFilePath!;
    expect(File(localPath).existsSync(), isTrue);

    await container
        .read(authControllerProvider)
        .resetLocalDataIfUserChanged('guest_1', 'linked_2');

    expect(container.read(userAvatarProvider), UserAvatar.none);
    expect(AppPrefsCache.userAvatar, UserAvatar.none);
    expect(await PrefsSyncStore.isPending(), isFalse);
    expect(File(localPath).existsSync(), isFalse);
  });

  testWidgets('Linking email triggers syncAll after linkEmailAndPassword succeeds',
      (WidgetTester tester) async {
    late _LinkingFakeAuthController fakeAuth;
    late _RecordingSyncService recordingSync;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith((ref) {
            fakeAuth = _LinkingFakeAuthController(ref);
            return fakeAuth;
          }),
          syncServiceProvider.overrideWith((ref) {
            recordingSync = _RecordingSyncService(ref);
            return recordingSync;
          }),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => ElevatedButton(
                onPressed: () =>
                    showSupabaseAuthDialog(context, ref, isLinking: true),
                child: const Text('Link Account'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Link Account'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(SupabaseAuthKeys.emailFieldKey),
      'speaker@example.com',
    );
    await tester.enterText(
      find.byKey(SupabaseAuthKeys.passwordFieldKey),
      'secret123',
    );
    await tester.enterText(
      find.byType(TextFormField).at(2),
      'secret123',
    );
    await tester.tap(find.byKey(SupabaseAuthKeys.submitButtonKey));
    await tester.pumpAndSettle();

    expect(fakeAuth.linkedEmail, 'speaker@example.com');
    expect(recordingSync.syncAllCalls, 1);
  });

  test('SyncService syncs guest custom avatar and pulls linked remote avatar without overwriting',
      () async {
    final previousOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = previousOverrides);

    final tempDir = Directory.systemTemp.createTempSync('upstage_sync_http_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    final remoteStorage = <String, Uint8List>{};
    final remotePrefsByUser = <String, Map<String, dynamic>>{};
    final remoteProfilesByUser = <String, List<Map<String, dynamic>>>{};

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);

    server.listen((HttpRequest req) async {
      final path = req.uri.path;
      final bodyBytes = await req.fold<List<int>>([], (a, b) => a..addAll(b));
      final bodyStr = utf8.decode(bodyBytes, allowMalformed: true);

      if (path.startsWith('/rest/v1/speech_profiles')) {
        final userId = req.uri.queryParameters['user_id']?.replaceFirst('eq.', '');
        if (req.method == 'GET') {
          final rows = remoteProfilesByUser[userId] ?? const [];
          req.response
            ..statusCode = 200
            ..headers.contentType = ContentType.json
            ..write(jsonEncode(rows));
        } else {
          final decoded = jsonDecode(bodyStr) as List<dynamic>;
          for (final item in decoded) {
            final row = Map<String, dynamic>.from(item as Map);
            final uid = row['user_id'] as String;
            final list = remoteProfilesByUser.putIfAbsent(uid, () => []);
            list.removeWhere((e) => e['id'] == row['id']);
            list.add(row);
          }
          req.response
            ..statusCode = 201
            ..headers.contentType = ContentType.json
            ..write('[]');
        }
      } else if (path.startsWith('/rest/v1/rehearsal_sessions')) {
        req.response
          ..statusCode = 200
          ..headers.contentType = ContentType.json
          ..write('[]');
      } else if (path.startsWith('/rest/v1/user_preferences')) {
        if (req.method == 'GET') {
          final userId =
              req.uri.queryParameters['user_id']?.replaceFirst('eq.', '');
          final row = remotePrefsByUser[userId];
          if (req.headers.value('accept')?.contains('vnd.pgrst.object') ??
              false) {
            if (row == null) {
              req.response
                ..statusCode = 406
                ..headers.contentType = ContentType.json
                ..write('{"code":"PGRST116","message":"0 rows"}');
            } else {
              req.response
                ..statusCode = 200
                ..headers.contentType = ContentType.json
                ..write(jsonEncode(row));
            }
          } else {
            req.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(jsonEncode(row == null ? [] : [row]));
          }
        } else {
          final decoded = jsonDecode(bodyStr);
          final row = decoded is List
              ? Map<String, dynamic>.from(decoded.first as Map)
              : Map<String, dynamic>.from(decoded as Map);
          remotePrefsByUser[row['user_id'] as String] = row;
          req.response
            ..statusCode = 201
            ..headers.contentType = ContentType.json
            ..write('[]');
        }
      } else if (path.startsWith('/storage/v1/object/user-avatars/')) {
        final objectPath =
            path.substring('/storage/v1/object/user-avatars/'.length);
        if (req.method == 'POST' || req.method == 'PUT') {
          final contentType = req.headers.contentType;
          final boundary = contentType?.parameters['boundary'];
          Uint8List stored = Uint8List.fromList(bodyBytes);
          if (boundary != null) {
            final fileHeaderPos = _indexOfBytes(
              bodyBytes,
              utf8.encode('filename='),
            );
            final headerEnd = fileHeaderPos >= 0
                ? _indexOfBytes(bodyBytes, [13, 10, 13, 10], fileHeaderPos)
                : -1;
            final closing = utf8.encode('\r\n--$boundary');
            final bodyEnd =
                headerEnd >= 0 ? _indexOfBytes(bodyBytes, closing, headerEnd + 4) : -1;
            if (headerEnd >= 0 && bodyEnd > headerEnd + 4) {
              stored = Uint8List.fromList(bodyBytes.sublist(headerEnd + 4, bodyEnd));
            }
          }
          remoteStorage[objectPath] = stored;
          req.response
            ..statusCode = 200
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({'Key': 'user-avatars/$objectPath'}));
        } else if (req.method == 'GET') {
          final bytes = remoteStorage[objectPath];
          if (bytes == null) {
            req.response.statusCode = 404;
          } else {
            req.response
              ..statusCode = 200
              ..add(bytes);
          }
        } else {
          req.response.statusCode = 200;
        }
      } else {
        req.response
          ..statusCode = 200
          ..headers.contentType = ContentType.json
          ..write('{}');
      }
      await req.response.close();
    });

    String makeJwt(String sub, {required bool isAnonymous}) {
      String b64(Map<String, dynamic> map) => base64Url
          .encode(utf8.encode(jsonEncode(map)))
          .replaceAll('=', '');
      final header = b64({'alg': 'HS256', 'typ': 'JWT'});
      final payload = b64({
        'sub': sub,
        'aud': 'authenticated',
        'role': 'authenticated',
        'is_anonymous': isAnonymous,
        'exp': 1999999999,
      });
      return '$header.$payload.sig';
    }

    final baseUrl = 'http://127.0.0.1:${server.port}';
    final guestClient = SupabaseClient(
      baseUrl,
      'anon-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(guestClient.dispose);
    await guestClient.auth.recoverSession(
      jsonEncode({
        'access_token': makeJwt('guest-1', isAnonymous: true),
        'refresh_token': 'rt-guest',
        'expires_in': 3600,
        'token_type': 'bearer',
        'user': {
          'id': 'guest-1',
          'aud': 'authenticated',
          'role': 'authenticated',
          'is_anonymous': true,
          'app_metadata': {},
          'user_metadata': {},
          'created_at': '2026-01-01T00:00:00Z',
        },
      }),
    );

    final db = await _openTestDb();
    addTearDown(db.close);
    final storage = _SyncTestAvatarStorageService(tempDir);

    SupabaseClient activeClient = guestClient;
    final container = ProviderContainer(
      overrides: [
        dbHelperProvider.overrideWithValue(db),
        avatarStorageServiceProvider.overrideWithValue(storage),
        syncSupabaseClientProvider.overrideWith((ref) => activeClient),
      ],
    );
    addTearDown(container.dispose);

    // 1. Guest sets a custom avatar and syncs -> uploads to user-avatars/guest-1/...
    await container
        .read(userAvatarProvider.notifier)
        .setCustomAvatarBytes(_samplePngBytes);
    final guestOk = await container.read(syncServiceProvider).syncAll();
    expect(guestOk, isTrue);

    final guestPrefs = remotePrefsByUser['guest-1'];
    expect(guestPrefs, isNotNull);
    final guestAvatarRef = guestPrefs!['avatar_ref'] as String?;
    expect(guestAvatarRef, startsWith('storage:guest-1/'));
    final uploadedKey = guestAvatarRef!.substring('storage:'.length);
    expect(remoteStorage[uploadedKey], _samplePngBytes);
    expect(await PrefsSyncStore.isPending(), isFalse);

    // 2. Seed remote linked account with its own custom avatar, then switch user.
    final linkedAvatarBytes = Uint8List.fromList([9, 8, 7, 6]);
    remoteStorage['linked-9/avatar_remote.jpg'] = linkedAvatarBytes;
    remotePrefsByUser['linked-9'] = {
      'user_id': 'linked-9',
      'speaker_name': 'Linked Speaker',
      'theme_mode': 'dark',
      'dark_stage_hud_mode': true,
      'active_profile_id': SpeechProfile.defaultCapstoneId,
      'avatar_ref': 'storage:linked-9/avatar_remote.jpg',
    };

    final linkedClient = SupabaseClient(
      baseUrl,
      'anon-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(linkedClient.dispose);
    await linkedClient.auth.recoverSession(
      jsonEncode({
        'access_token': makeJwt('linked-9', isAnonymous: false),
        'refresh_token': 'rt-linked',
        'expires_in': 3600,
        'token_type': 'bearer',
        'user': {
          'id': 'linked-9',
          'email': 'linked@example.com',
          'aud': 'authenticated',
          'role': 'authenticated',
          'is_anonymous': false,
          'app_metadata': {},
          'user_metadata': {},
          'created_at': '2026-01-01T00:00:00Z',
        },
      }),
    );

    // Simulate switching account + hydrating activeProfileProvider before sync.
    await container
        .read(authControllerProvider)
        .resetLocalDataIfUserChanged('guest-1', 'linked-9');
    activeClient = linkedClient;
    container.invalidate(syncSupabaseClientProvider);
    await container.read(activeProfileProvider.future);
    expect(await PrefsSyncStore.isPending(), isFalse);

    final linkedOk = await container.read(syncServiceProvider).syncAll();
    expect(linkedOk, isTrue);

    // Remote linked avatar must be downloaded and not overwritten by guest prefs.
    expect(
      remotePrefsByUser['linked-9']!['avatar_ref'],
      'storage:linked-9/avatar_remote.jpg',
    );
    final syncedAvatar = container.read(userAvatarProvider);
    expect(syncedAvatar.isCustom, isTrue);
    expect(syncedAvatar.remoteStoragePath, 'linked-9/avatar_remote.jpg');
    expect(
      File(syncedAvatar.localFilePath!).readAsBytesSync(),
      linkedAvatarBytes,
    );
  });
}

class _RecordingSyncService extends SyncService {
  int scheduleSyncCalls = 0;
  int syncAllCalls = 0;

  _RecordingSyncService(super.ref);

  @override
  void scheduleSync() {
    scheduleSyncCalls += 1;
  }

  @override
  Future<bool> syncAll() async {
    syncAllCalls += 1;
    return true;
  }
}

class _LinkingFakeAuthController extends AuthController {
  String? linkedEmail;

  _LinkingFakeAuthController(super.ref);

  @override
  Future<UserResponse> linkEmailAndPassword({
    required String email,
    required String password,
  }) async {
    linkedEmail = email.trim();
    return UserResponse.fromJson({});
  }
}

int _indexOfBytes(List<int> haystack, List<int> needle, [int start = 0]) {
  for (int i = start; i <= haystack.length - needle.length; i++) {
    bool match = true;
    for (int j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) {
        match = false;
        break;
      }
    }
    if (match) return i;
  }
  return -1;
}
