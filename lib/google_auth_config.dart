/// Google Sign-In client IDs — the ONE place to paste them.
///
/// See docs/google_sign_in_setup.md for how to create them.
///
/// * [googleWebClientId] — the "Web application" OAuth client from Google
///   Cloud Console. Android/iOS pass it as `serverClientId` so Google issues
///   an ID token Supabase accepts; the same ID + its secret go into
///   Supabase → Authentication → Providers → Google.
/// * [googleIosClientId] — only needed for an iOS build ("iOS" OAuth client).
///
/// Client IDs are not secrets; the client SECRET never goes in the app.
library;

const String googleWebClientId =
    '513678341321-jh8qivqorlsuak9pial9oeaoopidfpbc.apps.googleusercontent.com';
    
const String googleIosClientId = '';

/// False while [googleWebClientId] is still the placeholder.
bool get isGoogleSignInConfigured =>
    googleWebClientId.endsWith('.apps.googleusercontent.com') &&
    !googleWebClientId.startsWith('YOUR_');
