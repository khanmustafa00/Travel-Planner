import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'account_session.dart';
import 'google_auth_config.dart';

/// What happened when the user tapped "Continue with Google".
sealed class GoogleSignInOutcome {
  const GoogleSignInOutcome();
}

/// Signed in; [user] is the Supabase user (new or existing account).
class GoogleSignInSuccess extends GoogleSignInOutcome {
  const GoogleSignInSuccess(this.user);
  final User user;
}

/// The user closed the Google account picker. Not an error.
class GoogleSignInCancelled extends GoogleSignInOutcome {
  const GoogleSignInCancelled();
}

/// Web only: the browser is leaving for Google. main.dart finishes the
/// sign-in when the page comes back with a session.
class GoogleSignInRedirecting extends GoogleSignInOutcome {
  const GoogleSignInRedirecting();
}

class GoogleSignInFailure extends GoogleSignInOutcome {
  const GoogleSignInFailure(this.message);
  final String message;
}

/// "Continue with Google" for Supabase.
///
/// * Android / iOS: native Google account picker (`google_sign_in` 7.x) →
///   ID token → `auth.signInWithIdToken`.
/// * Web: `auth.signInWithOAuth` (full-page redirect via Supabase).
///
/// Supabase links a Google identity to an existing user with the same
/// verified email, so this signs into that account rather than creating a
/// second one.
abstract final class GoogleAuthService {
  static const _scopes = ['email', 'profile'];

  /// Tests replace the Google/Supabase round trip with this.
  @visibleForTesting
  static Future<GoogleSignInOutcome> Function(String? requestedRole)?
      signInOverride;
  static Future<void>? _init;

  static bool get _isMobile =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// [requestedRole] is 'traveler' / 'provider' from the sign-up screen, or
  /// null from the login screen. It only applies to a brand-new account.
  static Future<GoogleSignInOutcome> signIn({String? requestedRole}) async {
    final override = signInOverride;
    if (override != null) return override(requestedRole);
    if (kIsWeb) return _signInWeb(requestedRole);
    if (!_isMobile) {
      return const GoogleSignInFailure(
          'Google sign-in is available on Android, iOS and web only.');
    }
    if (!isGoogleSignInConfigured) {
      return const GoogleSignInFailure(
          'Google sign-in is not set up yet (missing Web Client ID).');
    }

    try {
      final google = GoogleSignIn.instance;
      _init ??= google.initialize(
        serverClientId: googleWebClientId,
        clientId: googleIosClientId.isEmpty ? null : googleIosClientId,
      ).catchError((Object e, StackTrace s) {
        _init = null; // let the next tap retry initialisation
        Error.throwWithStackTrace(e, s);
      });
      await _init;

      final account = await google.authenticate(scopeHint: _scopes);
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        return const GoogleSignInFailure(
            'Google did not return an ID token. Check the Web Client ID.');
      }
      final authz = await account.authorizationClient
              .authorizationForScopes(_scopes) ??
          await account.authorizationClient.authorizeScopes(_scopes);

      final res = await Supabase.instance.client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        accessToken: authz.accessToken,
      );
      final user = res.user;
      if (user == null) {
        return const GoogleSignInFailure('Google sign-in failed. Try again.');
      }
      return GoogleSignInSuccess(user);
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        return const GoogleSignInCancelled();
      }
      debugPrint('[GoogleAuth] ${e.code}: ${e.description}');
      return GoogleSignInFailure(_googleMessage(e.code));
    } on AuthException catch (e) {
      debugPrint('[GoogleAuth] Supabase: ${e.message}');
      return GoogleSignInFailure('Google sign-in failed: ${e.message}');
    } catch (e) {
      debugPrint('[GoogleAuth] $e');
      return const GoogleSignInFailure(
          'Google sign-in failed. Check your connection and try again.');
    }
  }

  static Future<GoogleSignInOutcome> _signInWeb(String? requestedRole) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (requestedRole != null) {
        await prefs.setString(AccountSession.pendingRoleKey, requestedRole);
      } else {
        await prefs.remove(AccountSession.pendingRoleKey);
      }
      final launched = await Supabase.instance.client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: Uri.base.origin,
      );
      return launched
          ? const GoogleSignInRedirecting()
          : const GoogleSignInFailure('Could not open Google sign-in.');
    } on AuthException catch (e) {
      return GoogleSignInFailure('Google sign-in failed: ${e.message}');
    } catch (_) {
      return const GoogleSignInFailure(
          'Google sign-in failed. Check your connection and try again.');
    }
  }

  /// Ends the Google session too, so the next tap shows the account picker.
  static Future<void> signOutQuietly() async {
    if (!_isMobile || _init == null) return;
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
  }

  static String _googleMessage(GoogleSignInExceptionCode code) {
    switch (code) {
      case GoogleSignInExceptionCode.clientConfigurationError:
      case GoogleSignInExceptionCode.providerConfigurationError:
        return 'Google sign-in is misconfigured (client ID / SHA-1). '
            'See docs/google_sign_in_setup.md.';
      case GoogleSignInExceptionCode.interrupted:
        return 'Google sign-in was interrupted. Please try again.';
      case GoogleSignInExceptionCode.uiUnavailable:
        return 'Google sign-in could not open. Please try again.';
      default:
        return 'Google sign-in failed. Please try again.';
    }
  }
}
