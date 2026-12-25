import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';

class AuthException implements Exception {
  AuthException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// The administrator's profile as the website's server returns it
/// (POST /api/admin/session).
class AdminProfile {
  AdminProfile({required this.uid, required this.email, required this.displayName, required this.role, required this.status, required this.isPrimary, this.photoURL = ''});

  factory AdminProfile.fromJson(Map<String, dynamic> j) => AdminProfile(
    uid: '${j['uid'] ?? ''}',
    email: '${j['email'] ?? ''}',
    displayName: '${j['displayName'] ?? ''}',
    photoURL: '${j['photoURL'] ?? ''}',
    role: '${j['role'] ?? ''}',
    status: '${j['status'] ?? ''}',
    isPrimary: j['isPrimary'] == true,
  );

  final String uid;
  final String email;
  final String displayName;
  final String photoURL;
  final String role;
  final String status;
  final bool isPrimary;

  bool get isSuper => isPrimary || role == 'super_admin';
  String get roleLabel => isSuper ? 'Super Admin' : 'Admin';
  String get name => displayName.isNotEmpty ? displayName : email.split('@').first;
  String get firstName => name.split(' ').first;
}

/// Firebase Authentication over its REST API (the same email and password
/// accounts the website's Admin uses). The refresh token is kept in the
/// phone's encrypted storage; ID tokens are refreshed when they expire.
class AdminAuth extends ChangeNotifier {
  AdminAuth({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _storage = FlutterSecureStorage();
  static const _kRefresh = 'admin.refreshToken';
  static const _kEmail = 'admin.email';
  static const _kBiometric = 'admin.biometric';

  String? _idToken;
  String? _refreshToken;
  DateTime _expires = DateTime.fromMillisecondsSinceEpoch(0);
  String email = '';
  String uid = '';
  bool biometricEnabled = false;

  bool get signedIn => _refreshToken != null;

  String get _key => AppConfig.apiKey;

  /// Loads a saved session (if any). Returns true when the admin was signed in before.
  Future<bool> restore() async {
    try {
      _refreshToken = await _storage.read(key: _kRefresh);
      email = await _storage.read(key: _kEmail) ?? '';
    } catch (_) {
      _refreshToken = null;
    }
    final prefs = await SharedPreferences.getInstance();
    biometricEnabled = prefs.getBool(_kBiometric) ?? false;
    return _refreshToken != null;
  }

  Future<void> signIn(String email, String password) async {
    final res = await _client
        .post(
          Uri.parse('https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=$_key'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({'email': email.trim(), 'password': password, 'returnSecureToken': true}),
        )
        .timeout(const Duration(seconds: 25));
    final j = _json(res);
    if (res.statusCode != 200) throw AuthException(_friendly('${(j['error'] as Map?)?['message'] ?? ''}'));
    _idToken = j['idToken'] as String?;
    _refreshToken = j['refreshToken'] as String?;
    _expires = DateTime.now().add(Duration(seconds: (int.tryParse('${j['expiresIn']}') ?? 3600) - 120));
    this.email = '${j['email'] ?? email}';
    uid = '${j['localId'] ?? ''}';
    await _storage.write(key: _kRefresh, value: _refreshToken);
    await _storage.write(key: _kEmail, value: this.email);
    notifyListeners();
  }

  /// A valid ID token, refreshed when needed. Null when signed out.
  Future<String?> idToken({bool force = false}) async {
    if (_refreshToken == null) return null;
    if (!force && _idToken != null && DateTime.now().isBefore(_expires)) return _idToken;
    final res = await _client
        .post(
          Uri.parse('https://securetoken.googleapis.com/v1/token?key=$_key'),
          headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
          body: {'grant_type': 'refresh_token', 'refresh_token': _refreshToken!},
        )
        .timeout(const Duration(seconds: 20));
    final j = _json(res);
    if (res.statusCode != 200) {
      final msg = '${(j['error'] as Map?)?['message'] ?? ''}';
      // The account was disabled, deleted or its password changed: sign out.
      if (msg.contains('TOKEN_EXPIRED') || msg.contains('USER_DISABLED') || msg.contains('USER_NOT_FOUND') || msg.contains('INVALID_REFRESH_TOKEN')) {
        await signOut();
        throw AuthException('Your session has ended. Please sign in again.');
      }
      throw AuthException('Could not reach the sign-in service. Check your connection.');
    }
    _idToken = j['id_token'] as String?;
    _refreshToken = j['refresh_token'] as String? ?? _refreshToken;
    uid = '${j['user_id'] ?? uid}';
    _expires = DateTime.now().add(Duration(seconds: (int.tryParse('${j['expires_in']}') ?? 3600) - 120));
    await _storage.write(key: _kRefresh, value: _refreshToken);
    return _idToken;
  }

  static const _kDevice = 'admin_device_token';
  String? _device;

  /// The token the website gave this phone after the emailed code (two-step sign-in), or ''.
  Future<String> deviceToken() async {
    if (_device != null) return _device!;
    try {
      _device = await _storage.read(key: _kDevice) ?? '';
    } catch (_) {
      _device = '';
    }
    return _device!;
  }

  Future<void> setDeviceToken(String t) async {
    _device = t;
    try {
      await _storage.write(key: _kDevice, value: t);
    } catch (_) {}
  }

  /// Confirms the password again (the server asks for this before sensitive actions).
  Future<void> reauthenticate(String password) => signIn(email, password);

  /// The website's own branded email (its link opens the website's or this app's set-password
  /// screen). Falls back to Firebase's email when the website cannot send.
  Future<void> sendPasswordReset(String email) async {
    try {
      final r = await _client
          .post(Uri.parse('${AppConfig.siteUrl}/api/password-reset'), headers: const {'Content-Type': 'application/json'}, body: jsonEncode({'email': email.trim()}))
          .timeout(const Duration(seconds: 20));
      final j = _json(r);
      if (j['ok'] == true || j['error'] == 'too_many' || j['error'] == 'invalid') return;
    } catch (_) {}
    try {
      await _client
          .post(
            Uri.parse('https://identitytoolkit.googleapis.com/v1/accounts:sendOobCode?key=$_key'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'requestType': 'PASSWORD_RESET', 'email': email.trim()}),
          )
          .timeout(const Duration(seconds: 20));
    } catch (_) {
      // Never reveal whether an account exists.
    }
  }

  /// A set-password link (invite or reset): checks the code and gives back the account's email.
  Future<String> checkPasswordCode(String code) async {
    final res = await _client
        .post(Uri.parse('https://identitytoolkit.googleapis.com/v1/accounts:resetPassword?key=$_key'), headers: const {'Content-Type': 'application/json'}, body: jsonEncode({'oobCode': code}))
        .timeout(const Duration(seconds: 25));
    final j = _json(res);
    if (res.statusCode != 200) throw AuthException(_codeProblem('${(j['error'] as Map?)?['message'] ?? ''}'));
    return '${j['email'] ?? ''}';
  }

  /// Sets the new password from a set-password link.
  Future<void> setPasswordWithCode(String code, String password) async {
    final res = await _client
        .post(
          Uri.parse('https://identitytoolkit.googleapis.com/v1/accounts:resetPassword?key=$_key'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({'oobCode': code, 'newPassword': password}),
        )
        .timeout(const Duration(seconds: 25));
    final j = _json(res);
    if (res.statusCode != 200) throw AuthException(_codeProblem('${(j['error'] as Map?)?['message'] ?? ''}'));
  }

  static String _codeProblem(String m) {
    if (m.contains('EXPIRED_OOB_CODE')) return 'This link has expired. Ask for a new one.';
    if (m.contains('INVALID_OOB_CODE')) return 'This link was already used or is not valid. Ask for a new one.';
    if (m.contains('WEAK_PASSWORD')) return 'Choose a stronger password: at least 8 characters.';
    if (m.contains('USER_DISABLED')) return 'This account is switched off. Ask a Super Admin.';
    return 'Could not set the password. Please try again.';
  }

  Future<void> signOut() async {
    _idToken = null;
    _refreshToken = null;
    uid = '';
    try {
      await _storage.delete(key: _kRefresh);
      // The website ends this phone's trust when an admin signs out.
      await _storage.delete(key: _kDevice);
      _device = '';
    } catch (_) {}
    notifyListeners();
  }

  // ---- fingerprint / face unlock --------------------------------------------

  static final _local = LocalAuthentication();

  static Future<bool> biometricAvailable() async {
    if (kIsWeb) return false; // the browser version signs in with the password
    try {
      return await _local.isDeviceSupported() && await _local.canCheckBiometrics;
    } catch (_) {
      return false;
    }
  }

  Future<void> setBiometric(bool on) async {
    biometricEnabled = on;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kBiometric, on);
    notifyListeners();
  }

  /// Asks for the fingerprint (or the phone's screen lock as a fallback).
  static Future<bool> unlock() async {
    try {
      return await _local.authenticate(localizedReason: 'Unlock Al-Asad Admin', persistAcrossBackgrounding: true);
    } catch (_) {
      return false;
    }
  }

  // ---------------------------------------------------------------------------

  static Map<String, dynamic> _json(http.Response res) {
    try {
      final v = jsonDecode(utf8.decode(res.bodyBytes));
      return v is Map<String, dynamic> ? v : <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  static String _friendly(String code) {
    if (code.contains('TOO_MANY_ATTEMPTS')) return 'Too many attempts. Please wait a few minutes and try again.';
    if (code.contains('USER_DISABLED')) return 'This account has been disabled.';
    if (code.contains('INVALID') || code.contains('EMAIL_NOT_FOUND') || code.contains('PASSWORD')) return 'The email or password is incorrect.';
    return 'Could not sign in. Please check your connection and try again.';
  }
}
