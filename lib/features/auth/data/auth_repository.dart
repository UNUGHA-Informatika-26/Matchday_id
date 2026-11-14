import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';

class AuthRepository {
  AuthRepository(this._client);
  final SupabaseClient? _client;
  bool get isConfigured => _client != null;
  User? get currentUser => _client?.auth.currentUser;
  Stream<AuthState> get authChanges =>
      _client?.auth.onAuthStateChange ?? const Stream.empty();

  SupabaseClient get _required =>
      _client ?? (throw const AuthException('Supabase belum dikonfigurasi.'));
  Future<void> signIn(String email, String password) async => _required.auth
      .signInWithPassword(email: email.trim(), password: password);
  Future<bool> signUp({
    required String name,
    required String email,
    required String password,
    required String accountType,
    String? phone,
  }) async {
    if (accountType != 'team_manager') {
      throw const AuthException(
        'Pendaftaran publik hanya tersedia untuk akun Manager Tim.',
      );
    }
    final projectUri = SupabaseConfig.projectUri;
    if (kDebugMode && projectUri != null) {
      // Supabase GoTrue 2.27.3 appends /signup to its /auth/v1 base URL.
      // Log only the endpoint; never log the key, callback, or form contents.
      debugPrint(
        'MATCHDAY_ID Supabase Auth signup endpoint: ${projectUri.resolve('/auth/v1/signup')}',
      );
    }
    final response = await _required.auth.signUp(
      email: email.trim().toLowerCase(),
      password: password,
      data: {
        'full_name': name.trim(),
        'account_type': accountType,
        if (phone?.trim().isNotEmpty == true) 'phone': phone!.trim(),
      },
      emailRedirectTo: SupabaseConfig.authRedirectUrl,
    );
    final user = response.user;
    if (user == null) {
      throw const AuthException(
        'Supabase tidak mengembalikan data akun. Coba lagi beberapa saat.',
      );
    }
    // GoTrue intentionally returns an empty identities list for an email that
    // is already registered, to prevent account enumeration. Do not report
    // that response as a successful signup or route the user to email check.
    if (user.identities?.isEmpty == true) {
      throw const AuthException(
        'Email ini sudah terdaftar. Masuk dengan akun tersebut atau gunakan email lain untuk akun Manager Tim.',
      );
    }
    return response.session == null;
  }

  Future<void> resetPassword(String email) async =>
      _required.auth.resetPasswordForEmail(
        email.trim(),
        redirectTo: SupabaseConfig.authRedirectUrl,
      );
  Future<void> updatePassword(String password) async =>
      _required.auth.updateUser(UserAttributes(password: password));
  Future<void> signOut() async => _required.auth.signOut();
  Future<void> updateProfile({required String name, String? phone}) async {
    final user = _required.auth.currentUser;
    if (user == null) {
      throw const AuthException('Sesi berakhir. Silakan masuk kembali.');
    }
    await _required.auth.updateUser(
      UserAttributes(
        data: {
          'full_name': name.trim(),
          if (phone?.trim().isNotEmpty == true) 'phone': phone!.trim(),
        },
      ),
    );
    await _required
        .from('profiles')
        .update({
          'full_name': name.trim(),
          if (phone?.trim().isNotEmpty == true) 'phone': phone!.trim(),
        })
        .eq('id', user.id);
  }

  Future<Map<String, dynamic>?> loadProfile() async {
    final user = _required.auth.currentUser;
    if (user == null) {
      throw const AuthException('Sesi berakhir. Silakan masuk kembali.');
    }
    return await _required
        .from('profiles')
        .select('full_name,phone,account_type')
        .eq('id', user.id)
        .maybeSingle();
  }

  Future<void> setInitialAccountType(String accountType) async {
    if (accountType != 'team_manager') {
      throw const AuthException(
        'Jenis akun baru hanya dapat dipulihkan sebagai Manager Tim.',
      );
    }
    if (_required.auth.currentUser == null) {
      throw const AuthException('Sesi berakhir. Silakan masuk kembali.');
    }
    await _required.rpc(
      'set_my_account_type',
      params: {'p_account_type': accountType},
    );
  }
}
