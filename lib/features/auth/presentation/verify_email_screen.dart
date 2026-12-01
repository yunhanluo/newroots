import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_locale.dart';
import '../../../core/router/app_router.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/pending_signup_store.dart';
import '../../../core/services/user_profile_service.dart';
import '../../../core/widgets/language_menu_button.dart';
import '../../../l10n/app_localizations.dart';
import '../../welcome/presentation/welcome_screen.dart';
import 'widgets/auth_widgets.dart';

/// Blocks access to the app until the signed-in user verifies their email.
class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

enum _VerifyBanner { notVerifiedYet, resent, authError }

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen>
    with WidgetsBindingObserver {
  static const _resendCooldownSeconds = 60;

  bool _checking = false;
  bool _resending = false;
  int _cooldownSeconds = 0;
  Timer? _cooldownTimer;
  _VerifyBanner? _banner;
  AuthErrorCode? _errorCode;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cooldownTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkVerified(silent: true);
    }
  }

  void _startCooldown() {
    _cooldownTimer?.cancel();
    setState(() => _cooldownSeconds = _resendCooldownSeconds);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _cooldownSeconds <= 1) {
        timer.cancel();
        if (mounted) setState(() => _cooldownSeconds = 0);
        return;
      }
      setState(() => _cooldownSeconds -= 1);
    });
  }

  Future<void> _checkVerified({bool silent = false}) async {
    if (_checking) return;
    if (!silent) {
      setState(() {
        _checking = true;
        _banner = null;
        _errorCode = null;
      });
    } else {
      _checking = true;
    }

    try {
      final verified = await ref
          .read(authServiceProvider)
          .reloadEmailVerified();
      if (!mounted) return;
      if (verified) {
        final uid = ref.read(authServiceProvider).currentUser?.uid;
        final pending = ref.read(pendingSignupProvider);
        final hasPending = pending != null && pending.uid == uid;
        final isNewSignup = ref.read(justSignedUpProvider) || hasPending;
        if (isNewSignup) {
          final languageCode =
              ref.read(localeOverrideProvider) ??
              (hasPending ? pending.languageCode : null) ??
              ref.read(appLocaleProvider).languageCode;
          ref.read(localeOverrideProvider.notifier).setCode(languageCode);
          ref.read(justSignedUpProvider.notifier).mark();
          try {
            await ref
                .read(userProfileServiceProvider)
                .updateField('languageCode', languageCode);
          } catch (_) {
            // Onboarding still has the session language.
          }
          await ref.read(pendingSignupProvider.notifier).clear();
          if (mounted) context.goNamed(Routes.welcome);
        } else {
          context.goNamed(Routes.home);
        }
        return;
      }
      if (!silent) {
        setState(() {
          _banner = _VerifyBanner.notVerifiedYet;
          _errorCode = null;
        });
      }
    } on AuthException catch (e) {
      if (!silent && mounted) {
        setState(() {
          _banner = _VerifyBanner.authError;
          _errorCode = e.code;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _checking = false);
      } else {
        _checking = false;
      }
    }
  }

  Future<void> _resend() async {
    if (_resending || _cooldownSeconds > 0) return;
    setState(() {
      _resending = true;
      _banner = null;
      _errorCode = null;
    });
    try {
      final languageCode = ref.read(appLocaleProvider).languageCode;
      await ref
          .read(authServiceProvider)
          .sendEmailVerification(languageCode: languageCode);
      if (!mounted) return;
      _startCooldown();
      setState(() {
        _banner = _VerifyBanner.resent;
        _errorCode = null;
      });
    } on AuthException catch (e) {
      if (mounted) {
        setState(() {
          _banner = _VerifyBanner.authError;
          _errorCode = e.code;
        });
      }
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  Future<void> _signOut() async {
    ref.read(justSignedUpProvider.notifier).clear();
    unawaited(ref.read(pendingSignupProvider.notifier).clear());
    await ref.read(authServiceProvider).signOut();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final email = ref.watch(authStateProvider).value?.email ?? '';
    final busy = _checking || _resending;

    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          Positioned.fill(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  'assets/images/liberty.png',
                  fit: BoxFit.cover,
                  opacity: const AlwaysStoppedAnimation(0.22),
                ),
                Container(color: kBrandGreen.withValues(alpha: 0.30)),
              ],
            ),
          ),
          const SafeArea(
            child: Align(
              alignment: AlignmentDirectional.topEnd,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 4),
                child: LanguageMenuButton(),
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(28, 56, 28, 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AuthHeader(subtitle: l10n.authVerifyEmailSubtitle),
                      const SizedBox(height: 28),
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFD9E2DE)),
                        ),
                        child: Column(
                          children: [
                            const Icon(
                              Icons.mark_email_unread_outlined,
                              size: 44,
                              color: kBrandGreen,
                            ),
                            const SizedBox(height: 14),
                            Text(
                              l10n.authVerifyEmailTitle,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: Colors.black87,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              l10n.authVerifyEmailBody(email),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 15,
                                height: 1.45,
                                color: Colors.black87,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              l10n.authVerifyEmailSpamHint,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 13,
                                height: 1.35,
                                color: Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_banner != null) ...[
                        const SizedBox(height: 16),
                        AuthMessageBanner(
                          message: switch (_banner!) {
                            _VerifyBanner.notVerifiedYet =>
                              l10n.authVerifyEmailNotYet,
                            _VerifyBanner.resent => l10n.authVerifyEmailResent,
                            _VerifyBanner.authError => localizedAuthError(
                              l10n,
                              _errorCode ?? AuthErrorCode.unknown,
                            ),
                          },
                          isError: _banner != _VerifyBanner.resent,
                        ),
                      ],
                      const SizedBox(height: 20),
                      AuthPrimaryButton(
                        label: l10n.authVerifyEmailContinue,
                        loading: _checking,
                        onPressed: busy ? null : () => _checkVerified(),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 48,
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed: busy || _cooldownSeconds > 0
                              ? null
                              : _resend,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: kBrandGreen,
                            backgroundColor: Colors.white,
                            side: const BorderSide(color: kBrandGreen),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: _resending
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: kBrandGreen,
                                  ),
                                )
                              : Text(
                                  _cooldownSeconds > 0
                                      ? l10n.authVerifyEmailResendWait(
                                          _cooldownSeconds,
                                        )
                                      : l10n.authVerifyEmailResend,
                                  style: const TextStyle(fontSize: 15),
                                ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: busy ? null : _signOut,
                        style: TextButton.styleFrom(
                          foregroundColor: kBrandGreen,
                        ),
                        child: Text(l10n.actionSignOut),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
