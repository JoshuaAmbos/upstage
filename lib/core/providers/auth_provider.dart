import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../features/profiles/presentation/providers/profile_providers.dart';
import '../../features/sessions/presentation/providers/session_providers.dart';
import 'app_preferences_provider.dart';

/// Provides the initialized [SupabaseClient], or `null` when Supabase has not
/// been initialized (e.g. in widget tests or when launched without env defines).
final supabaseClientProvider = Provider<SupabaseClient?>((ref) {
  try {
    return Supabase.instance.client;
  } catch (_) {
    return null;
  }
});

/// Broadcasts Supabase authentication state changes.
final authStateProvider = StreamProvider<AuthState>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) {
    return const Stream<AuthState>.empty();
  }
  return client.auth.onAuthStateChange;
});

/// The currently signed-in Supabase [User] (anonymous or permanent), if any.
final currentUserProvider = Provider<User?>((ref) {
  ref.watch(authStateProvider);
  final client = ref.watch(supabaseClientProvider);
  return client?.auth.currentUser;
});

final authControllerProvider = Provider<AuthController>((ref) {
  return AuthController(ref);
});

/// Coordinates zero-friction anonymous authentication and optional account
/// linking / sign-in.
class AuthController {
  final Ref _ref;

  const AuthController(this._ref);

  SupabaseClient? get _client => _ref.read(supabaseClientProvider);

  /// Ensures an active Supabase session exists by signing in anonymously when
  /// no session is cached. Never throws on network errors so offline rehearsal
  /// continues uninterrupted.
  Future<bool> ensureAnonymousSession() async {
    final client = _client;
    if (client == null) return false;
    if (client.auth.currentSession != null) return true;

    try {
      await client.auth.signInAnonymously();
      return client.auth.currentSession != null;
    } catch (_) {
      return false;
    }
  }

  static const String emailRedirectUrl = String.fromEnvironment(
    'SUPABASE_REDIRECT_URL',
    defaultValue: 'io.supabase.upstage://login-callback',
  );

  /// Upgrades the current anonymous user in place by attaching an email and
  /// password, preserving the existing `user.id`.
  Future<UserResponse> linkEmailAndPassword({
    required String email,
    required String password,
  }) async {
    final client = _requireClient();
    return client.auth.updateUser(
      UserAttributes(
        email: email.trim(),
        password: password,
      ),
      emailRedirectTo: emailRedirectUrl,
    );
  }

  /// Signs into an existing Supabase account with email and password.
  /// Clears local SQLite user data if switching to a different `user.id` so
  /// previous user records cannot be synced into the new account.
  Future<AuthResponse> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    final client = _requireClient();
    final previousUserId = client.auth.currentUser?.id;
    final response = await client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
    if (response.user != null && response.user!.id != previousUserId) {
      await _resetLocalUserData();
    }
    return response;
  }

  /// Signs out of the current Supabase session and clears local user data.
  Future<void> signOut() async {
    final client = _client;
    if (client == null) return;
    await client.auth.signOut();
    await _resetLocalUserData();
  }

  Future<void> _resetLocalUserData() async {
    await _ref.read(dbHelperProvider).clearLocalUserData();
    await PrefsSyncStore.setPending(false);
    _ref.invalidate(profilesListProvider);
    _ref.invalidate(activeProfileProvider);
    _ref.invalidate(activeProfileSessionsProvider);
    _ref.invalidate(profileSessionCountsProvider);
  }

  SupabaseClient _requireClient() {
    final client = _client;
    if (client == null) {
      throw StateError(
        'Supabase is not initialized. Run with --dart-define-from-file=.env.',
      );
    }
    return client;
  }
}
