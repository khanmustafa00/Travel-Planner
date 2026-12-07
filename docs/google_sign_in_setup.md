# Google Sign-In setup

"Continue with Google" is on the **Log in** and **Sign up (step 2)** screens.
The code is done. It needs your own Google Cloud and Supabase settings before it works.

| Platform      | How it signs in                                                                                   |
|---------------|---------------------------------------------------------------------------------------------------|
| Android / iOS | Native Google account picker (`google_sign_in` 7.x) → ID token → `supabase.auth.signInWithIdToken` |
| Web           | `supabase.auth.signInWithOAuth(OAuthProvider.google)` (full-page redirect through Supabase)         |
| Windows/macOS | Not supported; the button shows a SnackBar                                                       |

Values used below:

- **Supabase project ref:** `fgjvijitdsmvxzkmmhaj`
- **Supabase callback URL:** `https://fgjvijitdsmvxzkmmhaj.supabase.co/auth/v1/callback`
- **Android package name:** `com.example.travel_planner` (from `android/app/build.gradle.kts` → `applicationId`)
- **Local web URL:** `http://localhost:8081` (launch config `travel-planner-release`). The debug config uses `8080`.

---

## 1. Google Cloud Console

Go to <https://console.cloud.google.com/>. Create or select a project.

### 1a. OAuth consent screen
**APIs & Services → OAuth consent screen** (in the new UI: **Google Auth Platform → Branding / Audience / Data access**)

1. User type: **External**.
2. App name: `Travel Planner`. Add a support email and a developer contact email.
3. Scopes: `openid`, `.../auth/userinfo.email`, `.../auth/userinfo.profile`. These are non-sensitive, so the app needs no verification.
4. Publishing status: while it is **Testing**, add every Google account that will sign in under **Test users**. Choose **Publish app** when anyone should be able to sign in.

### 1b. Web client ID (required on every platform)
**APIs & Services → Credentials → Create credentials → OAuth client ID**

- Application type: **Web application**
- Name: `Travel Planner Web (Supabase)`
- **Authorized JavaScript origins:**
  - `http://localhost:8081`
  - `http://localhost:8080`
  - your deployed web origin, if you have one
- **Authorized redirect URIs:**
  - `https://fgjvijitdsmvxzkmmhaj.supabase.co/auth/v1/callback`

Copy the **Client ID** and the **Client secret**. Two places use them:

- The client ID goes into the app (step 3). It is passed as `serverClientId`.
- The client ID and the secret both go into Supabase (step 2).

### 1c. Android client ID (one per signing key)
Create an Android client for each signing key that will sign a build: **Create credentials → OAuth client ID → Android**

- Package name: `com.example.travel_planner`
- SHA-1 certificate fingerprint: see below.

To get the SHA-1, run this from the project folder:

```powershell
cd android; ./gradlew signingReport
```

Look for `Variant: debug` and `Variant: release`, then `SHA1:`. Alternatively, run `keytool` directly on the debug keystore:

```powershell
keytool -list -v -alias androiddebugkey -keystore "$env:USERPROFILE\.android\debug.keystore" -storepass android -keypass android
```

- **Debug key:** the SHA-1 printed for the debug keystore.
- **Release key:** right now `build.gradle.kts` signs release builds with the **debug** key, so the same SHA-1 covers both. If you add a real upload keystore later, add a second Android client with that keystore's SHA-1:
  `keytool -list -v -keystore <your-upload.jks> -alias <alias>`.
- **Google Play App Signing:** if you publish on Play, also add the **App signing key** SHA-1. You can find it in Play Console → Setup → App integrity.

The app never uses the Android client ID directly. Google only checks that the package name and SHA-1 match it. If they don't match, the button shows *"Google sign-in is misconfigured (client ID / SHA-1)"*.

### 1d. (Only for an iOS build) iOS client ID
**Create credentials → OAuth client ID → iOS**, bundle ID from Xcode. Then:

- put it in `googleIosClientId` in `lib/google_auth_config.dart`;
- add the reversed client ID as a URL scheme in `ios/Runner/Info.plist` (`CFBundleURLTypes`), together with `GIDClientID`. See the `google_sign_in_ios` README.

---

## 2. Supabase Dashboard

Go to <https://supabase.com/dashboard/project/fgjvijitdsmvxzkmmhaj>.

### 2a. Authentication → Sign In / Providers → Google
- **Enable Sign in with Google:** on
- **Client ID (for OAuth):** the **Web** client ID from 1b. After a comma, add the Android client ID(s) from 1c (and the iOS one if any). Supabase accepts ID tokens whose audience is any ID in this list.
  - Newer dashboards have a separate field named **Authorized Client IDs**. If you see it, put the Android/iOS IDs there instead.
- **Client Secret (for OAuth):** the **Web** client secret from 1b.
- **Skip nonce checks:** leave **off**. The app does not send a nonce, and that works with it off.
  - If sign-in on Android fails with a nonce error, turn it on.
- Save.

### 2b. Authentication → URL Configuration (web)
- **Site URL:** your main web URL, e.g. `http://localhost:8081` during development.
- **Redirect URLs:** add
  - `http://localhost:8081`
  - `http://localhost:8081/**`
  - `http://localhost:8080/**`
  - your deployed origin + `/**`
  - keep the existing `travelplanner://login-callback` and `travelplanner://reset-password`

  The web flow redirects back to `Uri.base.origin`, i.e. the page's own origin.

### 2c. Account linking (same email = same account)
Supabase **automatically links** a Google identity to an existing user with the same **verified** email. This is on by default. Manual linking is a separate, optional setting and is not needed.

- An email/password account signing in with Google lands in the **same** `auth.users` row. It has the same `id`, profile, listings and trips.
- If that account's email was **never confirmed**, Supabase does not link it. It may create a second user instead. Have users confirm their email first. Email confirmations are on by default.

### 2d. Run the SQL (once)
Supabase → **SQL Editor** → paste and run [`supabase/google_auth.sql`](../supabase/google_auth.sql).

- It doesn't drop anything and is safe to re-run.
- Do **not** re-run `schema.sql` for this: that file drops all tables.
- `schema.sql` already has the same changes, so you only need it for a fresh install.

What the SQL does:

- **`handle_new_user()` trigger:** a new Google user's profile gets a `name` from Google's `full_name` / `name`, and the email prefix as a last resort. Uses `on conflict do nothing`, so it never overwrites an existing profile.
- **`sync_my_profile()` RPC:** the app calls it after a Google sign-in. It works for the caller only:
  - creates the profile if it's missing;
  - fills `name` only if it is empty;
  - sets `is_provider` only if the metadata role is `provider`.
  - It **never** changes `is_admin`.

---

## 3. App configuration

Edit **`lib/google_auth_config.dart`**. This is the only place the IDs live:

```dart
const String googleWebClientId = '1234567890-abc...apps.googleusercontent.com'; // Web client from 1b
const String googleIosClientId = ''; // only for iOS builds
```

While the placeholder `YOUR_WEB_CLIENT_ID...` is there, tapping the button on Android/iOS shows *"Google sign-in is not set up yet"*. Web doesn't need this constant, because its client ID lives in Supabase.

### AndroidManifest / Gradle
**No changes needed.**

- `google_sign_in` 7.x uses Android Credential Manager. It needs only the `INTERNET` permission, which is already declared, and no `google-services.json`.
- The existing `travelplanner://` intent filters are for email links and are unrelated.
- `minSdk` stays at Flutter's default, which the plugin supports.

---

## 4. How roles and profiles behave

The logic lives in `lib/account_resolver.dart`, which is unit-tested in `test/google_account_test.dart`. `lib/account_session.dart` applies it.

| Case | Result |
|---|---|
| New Google user from **Log in** | role `traveler` |
| New Google user from **Sign up → Traveler** | role `traveler` |
| New Google user from **Sign up → Service Provider** | role `provider`, opens the provider dashboard. Business name and service type are empty and can be added later. |
| Existing email/password account (same verified email) | Signs into that account. Its role is **read, never changed**, even from the other sign-up tab. If its role differs from the sign-up tab you picked, a SnackBar says it signed into the existing account. |
| Admin (`profiles.is_admin = true` or metadata role `admin`) | Admin dashboard. Admin is never self-assigned. |
| Name | profile name → metadata `name` → Google `full_name` → email prefix |

Only **missing** metadata keys (`role`, `name`) are written back. The app keeps routing on `user_metadata.role` exactly as email sign-up does.

---

## 5. Test checklist
1. Android, debug build: tap **Continue with Google** on the Log in screen and pick an account. You should land on Traveler home with your Google name.
2. In the Supabase table editor, open `profiles`. There should be exactly one row for that user, with `name` filled.
3. Sign out, then sign up with Google as a **Service Provider** using a new Google account. You should land on the provider dashboard, and `is_provider` should be `true`.
4. Create an email/password account, confirm it, then use **Continue with Google** with the same Gmail. It should be the same user `id` with the same role. Check `auth.identities`: it should show two identities.
5. Open the picker and press back. You should see a quiet *"Google sign-in cancelled."* message and no error.
6. Web: run `travel-planner-release` (port 8081) and tap the button. Google should redirect back to `localhost:8081` and land on home.
