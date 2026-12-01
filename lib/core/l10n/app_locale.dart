import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/auth_service.dart';
import '../services/pending_signup_store.dart';
import '../services/user_profile_service.dart';
import 'app_languages.dart';

class LocaleOverride extends Notifier<String?> {
  /// Starts from `?lang=` so links from the localized static site keep the
  /// visitor's chosen language.
  @override
  String? build() {
    final code = Uri.base.queryParameters['lang'];
    return isSupportedAppLanguage(code) ? code : null;
  }

  void setCode(String? code) {
    state = code;
    if (code == null || !isSupportedAppLanguage(code)) return;
    final pending = ref.read(pendingSignupProvider);
    if (pending == null || pending.languageCode == code) return;
    final currentUid = ref.read(authServiceProvider).currentUser?.uid;
    if (currentUid != null && pending.uid == currentUid) {
      unawaited(
        ref
            .read(pendingSignupProvider.notifier)
            .setPending(uid: currentUid, languageCode: code),
      );
    }
  }
}

/// Session override used before a profile is saved (auth + onboarding).
final localeOverrideProvider = NotifierProvider<LocaleOverride, String?>(
  LocaleOverride.new,
);

/// Active UI locale: override → pending signup → profile → device → English.
final appLocaleProvider = Provider<Locale>((ref) {
  final override = ref.watch(localeOverrideProvider);
  if (isSupportedAppLanguage(override)) {
    return Locale(normalizeAppLanguageCode(override));
  }

  final pending = ref.watch(pendingSignupProvider);
  final currentUid = ref.watch(authStateProvider).value?.uid;
  if (pending != null &&
      currentUid != null &&
      pending.uid == currentUid &&
      isSupportedAppLanguage(pending.languageCode)) {
    return Locale(normalizeAppLanguageCode(pending.languageCode));
  }

  final profileCode =
      ref.watch(userProfileProvider).value?.languageCode.trim() ?? '';
  if (isSupportedAppLanguage(profileCode)) {
    return Locale(normalizeAppLanguageCode(profileCode));
  }

  final device = WidgetsBinding.instance.platformDispatcher.locale;
  if (isSupportedAppLanguage(device.languageCode)) {
    return Locale(normalizeAppLanguageCode(device.languageCode));
  }
  return const Locale('en');
});
