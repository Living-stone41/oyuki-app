import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/storage/token_storage.dart';
import '../../data/models.dart';
import '../../data/oyuki_api.dart';
import '../../data/providers.dart';

enum AuthStatus { unknown, signedOut, signedIn }

class AuthState {
  const AuthState._(this.status, this.user);

  final AuthStatus status;
  final AppUser? user;

  static const unknown = AuthState._(AuthStatus.unknown, null);
  static const signedOut = AuthState._(AuthStatus.signedOut, null);
  factory AuthState.signedIn(AppUser user) => AuthState._(AuthStatus.signedIn, user);
}

final authProvider = NotifierProvider<AuthController, AuthState>(AuthController.new);

class AuthController extends Notifier<AuthState> {
  OyukiApi get _api => ref.read(apiProvider);
  TokenStorage get _tokens => ref.read(tokenStorageProvider);

  @override
  AuthState build() {
    ref.read(apiClientProvider).onSessionExpired = _handleSessionExpired;
    Future.microtask(_restoreSession);
    return AuthState.unknown;
  }

  Future<void> _restoreSession() async {
    final refresh = await _tokens.refreshToken;
    if (refresh == null) {
      state = AuthState.signedOut;
      return;
    }
    try {
      final user = await _api.me();
      state = AuthState.signedIn(user);
    } on ApiException catch (e) {
      // A real "not allowed" answer means the saved tokens are no good.
      if (e.statusCode != null) await _tokens.clear();
      state = AuthState.signedOut;
    } catch (_) {
      state = AuthState.signedOut;
    }
  }

  void _handleSessionExpired() {
    if (state.status != AuthStatus.signedIn) return;
    _tokens.clear();
    state = AuthState.signedOut;
  }

  /// Signs in, or returns a [LoginChallenge] when two-step login is on:
  /// then call [verifyLoginCode] with the code the user received.
  Future<LoginChallenge?> login(String username, String password) async {
    final result = await _api.login(username.trim(), password);
    if (result.challenge != null) return result.challenge;
    await _tokens.save(access: result.tokens!.access, refresh: result.tokens!.refresh);
    state = AuthState.signedIn(result.user!);
    return null;
  }

  Future<void> verifyLoginCode(String challenge, String code) async {
    final result = await _api.verifyLoginCode(challenge, code.trim());
    await _tokens.save(access: result.tokens!.access, refresh: result.tokens!.refresh);
    state = AuthState.signedIn(result.user!);
  }

  Future<LoginChallenge> resendLoginCode(String challenge) => _api.resendLoginCode(challenge);

  /// After the server changed the user (phone verified, two-step login).
  void replaceUser(AppUser user) {
    if (state.status == AuthStatus.signedIn) state = AuthState.signedIn(user);
  }

  Future<({int userId, String? debugOtp})> register({
    required String username,
    required String email,
    required String phone,
    required String password,
    required String role,
  }) {
    return _api.register(
      username: username.trim(),
      email: email.trim(),
      phone: phone.trim(),
      password: password,
      role: role,
    );
  }

  Future<void> verifyOtp(int userId, String code) async {
    final tokens = await _api.verifyOtp(userId, code.trim());
    await _tokens.save(access: tokens.access, refresh: tokens.refresh);
    final user = await _api.me();
    state = AuthState.signedIn(user);
  }

  Future<String?> resendOtp(int userId) => _api.resendOtp(userId);

  /// Saves profile changes and updates the signed-in user everywhere.
  Future<void> updateProfile({String? fullName, String? email, String? phone}) async {
    final user = await _api.updateProfile(fullName: fullName, email: email, phone: phone);
    state = AuthState.signedIn(user);
  }

  Future<void> changePassword(String oldPassword, String newPassword) =>
      _api.changePassword(oldPassword, newPassword);

  /// Deletes the account on the server, then signs out on this phone.
  Future<void> deleteAccount(String password) async {
    await _api.deleteAccount(password);
    await _tokens.clear();
    state = AuthState.signedOut;
  }

  Future<String?> forgotPassword(String email) => _api.forgotPassword(email.trim());

  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) {
    return _api.resetPassword(
      email: email.trim(),
      code: code.trim(),
      newPassword: newPassword,
    );
  }

  Future<void> logout() async {
    final refresh = await _tokens.refreshToken;
    if (refresh != null) {
      try {
        await _api.logout(refresh);
      } catch (_) {
        // Still sign out locally if the server can't be reached.
      }
    }
    await _tokens.clear();
    state = AuthState.signedOut;
  }
}
