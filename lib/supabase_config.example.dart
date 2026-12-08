// TEMPLATE — copy this file to `lib/supabase_config.dart` and fill it in.
//
//   Copy-Item lib/supabase_config.example.dart lib/supabase_config.dart
//
// `lib/supabase_config.dart` is git-ignored, so your project's values stay
// on your machine. This template is not imported anywhere.
//
// 1. Go to supabase.com → your project → Settings → API
// 2. Paste the "Project URL" into [supabaseUrl]
// 3. Paste the "anon / public" key into [supabaseAnonKey]
//
// Never put a service-role / secret key in the app: the anon key is safe for
// client-side use because Row Level Security controls what it can access.
// Edge Function secrets (RESEND_API_KEY, ADMIN_EMAIL) live in Supabase →
// Edge Functions → Secrets, never in this repo.

const String supabaseUrl = 'https://YOUR_PROJECT_REF.supabase.co';
const String supabaseAnonKey = 'YOUR_SUPABASE_ANON_KEY';
