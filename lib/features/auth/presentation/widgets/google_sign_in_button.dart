import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_locale.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/services/auth_service.dart';
import '../../../../core/services/pending_signup_store.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../welcome/presentation/welcome_screen.dart';
import 'auth_widgets.dart';

/// "Continue with Google" button. Signs in (or creates the account) and sends
/// first-time users to Welcome; returning users are routed home by the router.
class GoogleSignInButton extends ConsumerStatefulWidget {
  const GoogleSignInButton({
    super.key,
    required this.onError,
    this.enabled = true,
  });

  /// Called with a localized message on failure, or null when a new attempt
  /// starts.
  final ValueChanged<String?> onError;
  final bool enabled;

  @override
  ConsumerState<GoogleSignInButton> createState() => _GoogleSignInButtonState();
}

class _GoogleSignInButtonState extends ConsumerState<GoogleSignInButton> {
  bool _loading = false;

  void _setLoading(bool value) {
    if (!mounted) return;
    setState(() => _loading = value);
  }

  Future<void> _signIn() async {
    final l10n = AppLocalizations.of(context);
    final onError = widget.onError;
    // The router may dispose this widget once auth state changes, so grab
    // everything needed afterwards up front.
    final authService = ref.read(authServiceProvider);
    final router = ref.read(routerProvider);
    final localeOverride = ref.read(localeOverrideProvider.notifier);
    final justSignedUp = ref.read(justSignedUpProvider.notifier);
    final pendingSignup = ref.read(pendingSignupProvider.notifier);
    final languageCode = ref.read(appLocaleProvider).languageCode;

    onError(null);
    _setLoading(true);
    try {
      final isNewUser = await authService.signInWithGoogle(
        languageCode: languageCode,
      );
      if (!isNewUser) return;
      localeOverride.setCode(languageCode);
      justSignedUp.mark();
      final uid = authService.currentUser?.uid;
      if (uid != null) {
        await pendingSignup.setPending(uid: uid, languageCode: languageCode);
      }
      router.goNamed(Routes.welcome);
    } on AuthException catch (e) {
      if (e.code != AuthErrorCode.cancelled && mounted) {
        onError(localizedAuthError(l10n, e.code));
      }
    } finally {
      _setLoading(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SizedBox(
      height: 52,
      width: double.infinity,
      child: OutlinedButton(
        onPressed: widget.enabled && !_loading ? _signIn : null,
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: Colors.black87,
          side: const BorderSide(color: Color(0xFFD9E2DE)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: _loading
            ? const SizedBox(
                height: 22,
                width: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: kBrandGreen,
                ),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset(
                    'assets/images/google_g.png',
                    height: 20,
                    width: 20,
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      l10n.authContinueWithGoogle,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Thin "or" separator between the email form and alternative sign-in options.
class AuthOrDivider extends StatelessWidget {
  const AuthOrDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        const Expanded(child: Divider(color: Color(0xFFD9E2DE))),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            l10n.authOrDivider,
            style: const TextStyle(color: Colors.black54),
          ),
        ),
        const Expanded(child: Divider(color: Color(0xFFD9E2DE))),
      ],
    );
  }
}
