import 'package:cce106_upstage/core/database/db_helper.dart';
import 'package:cce106_upstage/core/providers/app_preferences_provider.dart';
import 'package:cce106_upstage/core/providers/auth_provider.dart';
import 'package:cce106_upstage/core/services/sync_service.dart';
import 'package:cce106_upstage/core/theme/app_theme.dart';
import 'package:cce106_upstage/core/widgets/supabase_auth_dialog.dart';
import 'package:cce106_upstage/features/profiles/domain/speech_profile.dart';
import 'package:cce106_upstage/features/profiles/presentation/providers/profile_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeAuthController extends AuthController {
  String? lastResetEmail;
  String? lastUpdatedPassword;
  AuthException? nextError;

  _FakeAuthController(super.ref);

  @override
  Future<void> sendPasswordResetEmail({required String email}) async {
    if (nextError != null) throw nextError!;
    lastResetEmail = email.trim();
  }

  @override
  Future<UserResponse> updatePassword({required String newPassword}) async {
    if (nextError != null) throw nextError!;
    lastUpdatedPassword = newPassword;
    return UserResponse.fromJson({});
  }
}

class _FakeSyncService extends SyncService {
  int syncCalls = 0;

  _FakeSyncService(super.ref);

  @override
  Future<bool> syncAll() async {
    syncCalls += 1;
    return true;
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
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Sign In sheet supports Forgot Password flow and Link sheet hides it',
      (WidgetTester tester) async {
    late _FakeAuthController fakeAuth;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith((ref) {
            fakeAuth = _FakeAuthController(ref);
            return fakeAuth;
          }),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => Column(
                children: [
                  ElevatedButton(
                    onPressed: () =>
                        showSupabaseAuthDialog(context, ref, isLinking: false),
                    child: const Text('Open Sign In'),
                  ),
                  ElevatedButton(
                    onPressed: () =>
                        showSupabaseAuthDialog(context, ref, isLinking: true),
                    child: const Text('Open Link'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    // Link mode should not show Forgot password?
    await tester.tap(find.text('Open Link'));
    await tester.pumpAndSettle();
    expect(find.byKey(SupabaseAuthKeys.forgotPasswordButtonKey), findsNothing);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    // Sign In mode shows Forgot password? and preserves typed email.
    await tester.tap(find.text('Open Sign In'));
    await tester.pumpAndSettle();
    expect(find.byKey(SupabaseAuthKeys.forgotPasswordButtonKey), findsOneWidget);

    await tester.enterText(
      find.byKey(SupabaseAuthKeys.emailFieldKey),
      'speaker@example.com',
    );
    await tester.tap(find.byKey(SupabaseAuthKeys.forgotPasswordButtonKey));
    await tester.pumpAndSettle();

    expect(find.text('Reset Password'), findsOneWidget);
    expect(find.text('Send Reset Link'), findsOneWidget);
    expect(find.byKey(SupabaseAuthKeys.passwordFieldKey), findsNothing);

    await tester.tap(find.byKey(SupabaseAuthKeys.submitButtonKey));
    await tester.pumpAndSettle();

    expect(fakeAuth.lastResetEmail, 'speaker@example.com');
    expect(find.textContaining('Reset link sent to speaker@example.com'),
        findsOneWidget);
    expect(find.text('Resend Reset Link'), findsOneWidget);

    await tester.tap(find.byKey(SupabaseAuthKeys.backToSignInButtonKey));
    await tester.pumpAndSettle();
    expect(find.text('Sign In to Upstage'), findsOneWidget);
    expect(find.byKey(SupabaseAuthKeys.passwordFieldKey), findsOneWidget);
  });

  testWidgets('Update Password sheet validates, updates password, and triggers sync',
      (WidgetTester tester) async {
    _FakeAuthController? fakeAuth;
    _FakeSyncService? fakeSync;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith((ref) {
            return fakeAuth ??= _FakeAuthController(ref);
          }),
          syncServiceProvider.overrideWith((ref) {
            return fakeSync ??= _FakeSyncService(ref);
          }),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => ElevatedButton(
                onPressed: () => showUpdatePasswordDialog(context, ref),
                child: const Text('Open Recovery'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Recovery'));
    await tester.pumpAndSettle();
    expect(find.text('Set New Password'), findsOneWidget);

    await tester.enterText(
      find.byKey(SupabaseAuthKeys.newPasswordFieldKey),
      'newpass123',
    );
    await tester.enterText(
      find.byKey(SupabaseAuthKeys.confirmNewPasswordFieldKey),
      'mismatch',
    );
    await tester.tap(find.byKey(SupabaseAuthKeys.updatePasswordSubmitKey));
    await tester.pumpAndSettle();
    expect(find.text('Passwords do not match.'), findsOneWidget);
    expect(fakeAuth?.lastUpdatedPassword, isNull);

    await tester.enterText(
      find.byKey(SupabaseAuthKeys.confirmNewPasswordFieldKey),
      'newpass123',
    );
    await tester.tap(find.byKey(SupabaseAuthKeys.updatePasswordSubmitKey));
    await tester.pumpAndSettle();

    expect(fakeAuth?.lastUpdatedPassword, 'newpass123');
    expect(fakeSync?.syncCalls, 1);
    expect(find.text('Set New Password'), findsNothing);
    expect(find.text('Password updated.'), findsOneWidget);
  });

  test('AuthController.resetLocalDataIfUserChanged resets only when user ID changes',
      () async {
    final db = await _openTestDb();
    addTearDown(db.close);

    await db.saveProfile(
      SpeechProfile(
        id: 'guest_profile',
        title: 'Guest Draft',
        minWpm: 120,
        maxWpm: 145,
        rushThreshold: 160,
        targetDurationSeconds: 300,
        createdAt: 1700000000000,
      ),
    );

    final container = ProviderContainer(
      overrides: [dbHelperProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);

    final auth = container.read(authControllerProvider);

    // Same user ID -> keeps local profile.
    await auth.resetLocalDataIfUserChanged('user_a', 'user_a');
    expect((await db.getAllProfiles()).any((p) => p.id == 'guest_profile'),
        isTrue);

    // Different user ID (e.g. anonymous -> recovered account) -> resets local data.
    await auth.resetLocalDataIfUserChanged('anon_1', 'perm_2');
    expect((await db.getAllProfiles()).any((p) => p.id == 'guest_profile'),
        isFalse);
  });
}
