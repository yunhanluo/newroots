import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists sign-up state across app/page reloads while email verification is
/// pending so the user still lands on Welcome with their chosen language.
class PendingSignupState {
  const PendingSignupState({required this.uid, required this.languageCode});

  final String uid;
  final String languageCode;
}

class PendingSignupStore {
  static const _uidKey = 'pending_signup_uid';
  static const _languageKey = 'pending_signup_language';

  Future<PendingSignupState?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final uid = prefs.getString(_uidKey);
      final languageCode = prefs.getString(_languageKey);
      if (uid == null ||
          uid.isEmpty ||
          languageCode == null ||
          languageCode.isEmpty) {
        return null;
      }
      return PendingSignupState(uid: uid, languageCode: languageCode);
    } catch (_) {
      return null;
    }
  }

  Future<void> save(PendingSignupState state) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_uidKey, state.uid);
      await prefs.setString(_languageKey, state.languageCode);
    } catch (_) {
      // Best-effort persistence; in-memory state still works for this session.
    }
  }

  Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_uidKey);
      await prefs.remove(_languageKey);
    } catch (_) {}
  }
}

final pendingSignupStoreProvider = Provider<PendingSignupStore>(
  (ref) => PendingSignupStore(),
);

/// Seeded at startup from [PendingSignupStore.load] in `bootstrap()`.
final initialPendingSignupProvider = Provider<PendingSignupState?>(
  (ref) => null,
);

class PendingSignupNotifier extends Notifier<PendingSignupState?> {
  @override
  PendingSignupState? build() => ref.watch(initialPendingSignupProvider);

  Future<void> setPending({
    required String uid,
    required String languageCode,
  }) async {
    final next = PendingSignupState(uid: uid, languageCode: languageCode);
    state = next;
    await ref.read(pendingSignupStoreProvider).save(next);
  }

  Future<void> clear() async {
    state = null;
    await ref.read(pendingSignupStoreProvider).clear();
  }
}

final pendingSignupProvider =
    NotifierProvider<PendingSignupNotifier, PendingSignupState?>(
      PendingSignupNotifier.new,
    );
