/// Process-wide auth navigation state.
///
/// When the user signs in or signs up from inside the app, that screen
/// navigates to the right home screen itself. Supabase still emits
/// `AuthChangeEvent.signedIn`, and the deep-link handler in `main.dart` used to
/// push a SECOND home screen in response. Two home screens meant two Explore
/// tabs, two stacked walkthroughs and a Quick Tips sheet marked as seen by the
/// screen that was thrown away.
///
/// [inAppSignIn] is true from the moment an in-app sign-in starts until the
/// user signs out, so only real deep links (email confirmation) navigate.
///
/// [startupHandledSession] covers the other race: when the app (re)starts
/// with a session already present — e.g. the web Google OAuth redirect lands
/// back on the app — `_StartupRouter` routes it, and the replayed `signedIn`
/// event must not push a second home screen.
class AppSession {
  AppSession._();

  static bool inAppSignIn = false;
  static bool startupHandledSession = false;

  /// True when the `signedIn` event should be handled as a deep link.
  static bool shouldHandleDeepLinkSignIn() =>
      !inAppSignIn && !startupHandledSession;

  /// Called on sign-out.
  static void reset() {
    inAppSignIn = false;
    startupHandledSession = false;
  }
}
