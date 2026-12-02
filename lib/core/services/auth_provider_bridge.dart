import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../providers/auth_provider.dart';

/// Exposes [supabaseClientProvider] to core services without circular imports.
final syncSupabaseClientProvider = Provider<SupabaseClient?>((ref) {
  return ref.watch(supabaseClientProvider);
});
