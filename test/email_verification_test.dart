import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:newroots/core/l10n/app_locale.dart';
import 'package:newroots/core/router/app_router.dart';
import 'package:newroots/core/services/auth_service.dart';
import 'package:newroots/core/services/pending_signup_store.dart';
import 'package:newroots/features/auth/presentation/verify_email_screen.dart';
import 'package:newroots/features/welcome/presentation/welcome_screen.dart';
import 'package:newroots/l10n/app_localizations.dart';

class _FakeAuthService implements AuthService {
  _FakeAuthService({AppUser? initialUser}) : _currentUser = initialUser;

  final _controller = StreamController<AppUser?>.broadcast();
  AppUser? _currentUser;

  int sendVerificationCalls = 0;
  int signOutCalls = 0;
  bool nextReloadVerified = false;

  void setUser(AppUser? user) {
    _currentUser = user;
    _controller.add(user);
  }

  @override
  Stream<AppUser?> authStateChanges() async* {
    yield _currentUser;
    yield* _controller.stream;
  }

  @override
  AppUser? get currentUser => _currentUser;

  @override
  Future<void> createAccountWithEmail(
    String email,
    String password, {
    String? languageCode,
  }) async {
    sendVerificationCalls++;
    setUser(AppUser(uid: 'u1', email: email, emailVerified: false));
  }

  @override
  Future<void> sendEmailVerification({String? languageCode}) async {
    sendVerificationCalls++;
  }

  @override
  Future<bool> reloadEmailVerified() async {
    if (nextReloadVerified && _currentUser != null) {
      setUser(
        AppUser(
          uid: _currentUser!.uid,
          email: _currentUser!.email,
          emailVerified: true,
        ),
      );
      return true;
    }
    return _currentUser?.emailVerified ?? false;
  }

  @override
  Future<void> signInWithEmail(String email, String password) async {
    setUser(AppUser(uid: 'u1', email: email, emailVerified: false));
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<void> signOut() async {
    signOutCalls++;
    setUser(null);
  }

  void dispose() {
    _controller.close();
  }
}

Widget _buildTestApp({
  required _FakeAuthService authService,
  required Widget home,
}) {
  return ProviderScope(
    overrides: [authServiceProvider.overrideWithValue(authService)],
    child: MaterialApp(
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    ),
  );
}

void main() {
  testWidgets('unverified user is redirected to /verify-email by router', (
    tester,
  ) async {
    final fakeAuth = _FakeAuthService(
      initialUser: const AppUser(
        uid: 'u1',
        email: 'new@example.com',
        emailVerified: false,
      ),
    );
    addTearDown(fakeAuth.dispose);

    late GoRouter router;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authServiceProvider.overrideWithValue(fakeAuth)],
        child: Consumer(
          builder: (context, ref, _) {
            router = ref.watch(routerProvider);
            return MaterialApp.router(
              routerConfig: router,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      router.routerDelegate.currentConfiguration.uri.path,
      '/verify-email',
    );
    expect(find.text('Check your email'), findsOneWidget);
    expect(find.textContaining('new@example.com'), findsOneWidget);
  });

  testWidgets(
    'VerifyEmailScreen checks status, resends with cooldown, and signs out',
    (tester) async {
      final fakeAuth = _FakeAuthService(
        initialUser: const AppUser(
          uid: 'u1',
          email: 'user@example.com',
          emailVerified: false,
        ),
      );
      addTearDown(fakeAuth.dispose);

      await tester.pumpWidget(
        _buildTestApp(authService: fakeAuth, home: const VerifyEmailScreen()),
      );
      await tester.pumpAndSettle();

      // Tapping continue while still unverified shows an error banner.
      await tester.tap(find.text("I've verified my email"));
      await tester.pumpAndSettle();
      expect(find.textContaining("isn't verified yet"), findsOneWidget);

      // Tapping resend calls sendEmailVerification and starts cooldown.
      final resendFinder = find.text('Resend verification email');
      await tester.ensureVisible(resendFinder);
      await tester.tap(resendFinder);
      await tester.pump();
      expect(fakeAuth.sendVerificationCalls, 1);
      expect(
        find.text('Verification email sent. Check your inbox.'),
        findsOneWidget,
      );
      expect(find.textContaining('Resend in'), findsOneWidget);

      // Sign out clears session.
      final signOutFinder = find.text('Sign out');
      await tester.ensureVisible(signOutFinder);
      await tester.tap(signOutFinder);
      await tester.pump();
      expect(fakeAuth.signOutCalls, 1);
    },
  );

  testWidgets('verifying after signup redirects to /welcome', (tester) async {
    final fakeAuth = _FakeAuthService(
      initialUser: const AppUser(
        uid: 'u1',
        email: 'new@example.com',
        emailVerified: false,
      ),
    );
    addTearDown(fakeAuth.dispose);

    late GoRouter router;
    late ProviderContainer container;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authServiceProvider.overrideWithValue(fakeAuth)],
        child: Consumer(
          builder: (context, ref, _) {
            container = ProviderScope.containerOf(context);
            router = ref.watch(routerProvider);
            return MaterialApp.router(
              routerConfig: router,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    container.read(justSignedUpProvider.notifier).mark();

    fakeAuth.nextReloadVerified = true;
    await fakeAuth.reloadEmailVerified();
    await tester.pumpAndSettle();

    expect(router.routerDelegate.currentConfiguration.uri.path, '/welcome');
  });

  test(
    'watchForSignedInUser stays signed-out until emailVerified is true',
    () async {
      final fakeAuth = _FakeAuthService(
        initialUser: const AppUser(
          uid: 'u1',
          email: 'unverified@example.com',
          emailVerified: false,
        ),
      );
      addTearDown(fakeAuth.dispose);

      final container = ProviderContainer(
        overrides: [authServiceProvider.overrideWithValue(fakeAuth)],
      );
      addTearDown(container.dispose);

      var watchedUids = <String>[];
      final testProvider = StreamProvider<String>((ref) {
        return watchForSignedInUser(
          ref: ref,
          whenSignedOut: 'signed-out',
          watch: (uid) {
            watchedUids.add(uid);
            return Stream.value('data-$uid');
          },
        );
      });

      final sub = container.listen(testProvider, (_, _) {});
      addTearDown(sub.close);

      await container.read(authStateProvider.future);
      await Future<void>.delayed(Duration.zero);
      expect(watchedUids, isEmpty);
      expect(container.read(testProvider).value, 'signed-out');

      fakeAuth.setUser(
        const AppUser(
          uid: 'u1',
          email: 'unverified@example.com',
          emailVerified: true,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(watchedUids, ['u1']);
      expect(container.read(testProvider).value, 'data-u1');
    },
  );

  testWidgets(
    'persisted pending signup preserves language and /welcome redirect across reload',
    (tester) async {
      final fakeAuth = _FakeAuthService(
        initialUser: const AppUser(
          uid: 'u1',
          email: 'reloaded@example.com',
          emailVerified: false,
        ),
      );
      addTearDown(fakeAuth.dispose);

      late GoRouter router;
      late Locale activeLocale;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authServiceProvider.overrideWithValue(fakeAuth),
            initialPendingSignupProvider.overrideWithValue(
              const PendingSignupState(uid: 'u1', languageCode: 'es'),
            ),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              router = ref.watch(routerProvider);
              activeLocale = ref.watch(appLocaleProvider);
              return MaterialApp.router(
                locale: activeLocale,
                routerConfig: router,
                localizationsDelegates: const [
                  AppLocalizations.delegate,
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
                supportedLocales: AppLocalizations.supportedLocales,
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(activeLocale.languageCode, 'es');
      expect(
        router.routerDelegate.currentConfiguration.uri.path,
        '/verify-email',
      );

      // Changing language while unverified also updates persisted pending signup.
      final container = ProviderScope.containerOf(
        tester.element(find.byType(VerifyEmailScreen)),
      );
      container.read(localeOverrideProvider.notifier).setCode('vi');
      await tester.pump();
      expect(container.read(pendingSignupProvider)?.languageCode, 'vi');

      // Simulate verification after reload (justSignedUpProvider is false).
      fakeAuth.nextReloadVerified = true;
      await fakeAuth.reloadEmailVerified();
      await tester.pumpAndSettle();

      expect(router.routerDelegate.currentConfiguration.uri.path, '/welcome');
      expect(activeLocale.languageCode, 'vi');
    },
  );
}
