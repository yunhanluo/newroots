import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Authentication service backed by Firebase Auth (email/password, Google).
class AuthService {
  AuthService(this._auth);

  final FirebaseAuth _auth;

  Stream<AppUser?> authStateChanges() {
    return _auth.userChanges().map(_mapUser);
  }

  AppUser? get currentUser => _mapUser(_auth.currentUser);

  Future<void> signInWithEmail(String email, String password) async {
    try {
      await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      throw AuthException(_errorCode(e));
    }
  }

  Future<void> createAccountWithEmail(
    String email,
    String password, {
    String? languageCode,
  }) async {
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      if (languageCode != null && languageCode.isNotEmpty) {
        await _auth.setLanguageCode(languageCode);
      }
      try {
        await credential.user?.sendEmailVerification();
      } catch (_) {
        // Account is created; the user can resend from the verification screen.
      }
    } on FirebaseAuthException catch (e) {
      throw AuthException(_errorCode(e));
    }
  }

  /// Firebase's provider flow exists only on web, Android and iOS.
  static bool get supportsGoogleSignIn =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  /// Signs in with a Google account, creating the Firebase user on first use.
  /// Returns true when a new account was created.
  Future<bool> signInWithGoogle({String? languageCode}) async {
    final provider = GoogleAuthProvider()
      ..setCustomParameters({'prompt': 'select_account'});
    try {
      if (languageCode != null && languageCode.isNotEmpty) {
        await _auth.setLanguageCode(languageCode);
      }
      final credential = kIsWeb
          ? await _auth.signInWithPopup(provider)
          : await _auth.signInWithProvider(provider);
      return credential.additionalUserInfo?.isNewUser ?? false;
    } on FirebaseAuthException catch (e) {
      throw AuthException(_errorCode(e));
    }
  }

  Future<void> sendEmailVerification({String? languageCode}) async {
    final user = _auth.currentUser;
    if (user == null) return;
    try {
      if (languageCode != null && languageCode.isNotEmpty) {
        await _auth.setLanguageCode(languageCode);
      }
      await user.sendEmailVerification();
    } on FirebaseAuthException catch (e) {
      throw AuthException(_errorCode(e));
    }
  }

  /// Reloads the current Firebase user and refreshes the ID token once
  /// verified so Firestore, Storage, and Cloud Functions see the updated claim.
  Future<bool> reloadEmailVerified() async {
    final user = _auth.currentUser;
    if (user == null) return false;
    try {
      await user.reload();
      final refreshed = _auth.currentUser;
      if (refreshed != null && refreshed.emailVerified) {
        await refreshed.getIdToken(true);
        return true;
      }
      return false;
    } on FirebaseAuthException catch (e) {
      throw AuthException(_errorCode(e));
    }
  }

  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      // Don't reveal whether an account exists for this email.
      if (e.code == 'user-not-found') return;
      throw AuthException(_errorCode(e));
    }
  }

  Future<void> signOut() => _auth.signOut();

  AppUser? _mapUser(User? user) {
    if (user == null) return null;
    return AppUser(
      uid: user.uid,
      email: user.email,
      phoneNumber: user.phoneNumber,
      emailVerified: user.emailVerified,
    );
  }

  /// Maps Firebase error codes to app-level codes the UI can translate.
  AuthErrorCode _errorCode(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
        return AuthErrorCode.invalidEmail;
      case 'user-disabled':
        return AuthErrorCode.userDisabled;
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return AuthErrorCode.wrongCredentials;
      case 'email-already-in-use':
        return AuthErrorCode.emailInUse;
      case 'weak-password':
        return AuthErrorCode.weakPassword;
      case 'network-request-failed':
        return AuthErrorCode.network;
      case 'too-many-requests':
        return AuthErrorCode.tooManyRequests;
      case 'account-exists-with-different-credential':
        return AuthErrorCode.accountExistsWithDifferentCredential;
      case 'popup-blocked':
        return AuthErrorCode.popupBlocked;
      case 'popup-closed-by-user':
      case 'cancelled-popup-request':
      case 'web-context-canceled':
      case 'web-context-cancelled':
      case 'canceled':
        return AuthErrorCode.cancelled;
      default:
        return AuthErrorCode.unknown;
    }
  }
}

enum AuthErrorCode {
  invalidEmail,
  userDisabled,
  wrongCredentials,
  emailInUse,
  weakPassword,
  network,
  tooManyRequests,
  accountExistsWithDifferentCredential,
  popupBlocked,
  cancelled,
  unknown,
}

/// Thrown for auth failures; translate [code] in the UI.
class AuthException implements Exception {
  const AuthException(this.code);
  final AuthErrorCode code;

  @override
  String toString() => 'AuthException($code)';
}

/// Lightweight user model independent of Firebase types.
class AppUser {
  const AppUser({
    required this.uid,
    this.email,
    this.phoneNumber,
    this.emailVerified = false,
  });

  final String uid;
  final String? email;
  final String? phoneNumber;
  final bool emailVerified;
}

final authServiceProvider = Provider<AuthService>(
  (ref) => AuthService(FirebaseAuth.instance),
);

/// Emits the current auth state for routing/guards.
final authStateProvider = StreamProvider<AppUser?>((ref) {
  return ref.watch(authServiceProvider).authStateChanges();
});

/// Per-user Firestore streams must restart on sign-in/out. Yields
/// [whenSignedOut] first so the previous account's data is never shown.
Stream<T> watchForSignedInUser<T>({
  required Ref ref,
  required T whenSignedOut,
  required Stream<T> Function(String uid) watch,
}) async* {
  final user = ref.watch(authStateProvider).value;
  yield whenSignedOut;
  if (user == null || !user.emailVerified) return;
  yield* watch(user.uid);
}
