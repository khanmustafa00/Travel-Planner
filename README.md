# Travel Planner

Travel Planner is a Flutter web app for budget-checked trip planning in
Gilgit-Baltistan.
A Flutter Android app for planning budget-checked trips to Gilgit-Baltistan and the northern areas of Pakistan (Hunza, Skardu, Naran-Kaghan, Swat and more).

## Run locally
> **⚠️ Learning project — not a real service.**
> I built this app only to learn and practise Android development with Flutter.
> It is not a commercial product.
> - No real bookings or payments are made.
> - Listings, prices and route closures are sample or user-entered data. They have not been verified.
> - Please don't rely on it for actual travel plans.

Use the VS Code **Travel Planner (Web Server - port 5050)** launch
configuration, then open the printed URL in Chrome, or run:
---

```powershell
flutter run -d chrome --web-port 5050
## What it does

The app has three kinds of users:

### 🎒 Traveler
- Browse stays, transport and restaurants by destination, with search and filters.
- Plan a trip:
  - Enter group size, dates and budget.
  - Pick rooms, transport and food.
  - Get a day-by-day itinerary with total and per-person cost.
  - The app warns you if the trip goes over budget.
- Save itineraries to **My Trips**. Saved trips stay available offline.
- See live **route closure** alerts for destinations.

### 🏨 Service Provider
- List a guesthouse/hotel, transport service or restaurant with a step-by-step wizard:
  - rooms or vehicles, menu, prices and photos;
  - unfinished listings are saved as drafts.
- Listings go to an admin for approval before travelers can see them.

### 🛡️ Admin
- Approve or reject provider listings, giving a reason when rejecting.
- Add and remove route closures for destinations.
- View simple reports.

### Accounts
- Email + password sign-up and login, with email confirmation and password reset.
- **Continue with Google** on Android.
  - An existing email account with the same Google address is signed into, not duplicated.
- First-launch Quick Tips and a guided walkthrough of the Explore screen.

---

## Tech stack

| Part             | Used for                                                     |
|------------------|--------------------------------------------------------------|
| Flutter / Dart 3 | The app (Material 3, custom "glass" UI)                      |
| Supabase         | Auth, Postgres database with Row Level Security, photo storage |
| `google_sign_in` | Native Google account picker on Android                      |
| SharedPreferences | Session and offline cache                                   |
| `image_picker` / `file_picker` | Listing photos                                 |

---

## Getting started

### Requirements
- Flutter SDK (stable channel, Dart ≥ 3.0)
- Android Studio or the Android SDK, plus an Android phone or emulator
- A free [Supabase](https://supabase.com) project

### 1. Clone and install

```bash
git clone https://github.com/khanmustafa00/Travel-Planner.git
cd Travel-Planner
flutter pub get
```

### 2. Set up the backend (Supabase)

1. Create a Supabase project.
2. In **SQL Editor**, run [`supabase/schema.sql`](supabase/schema.sql). It creates the tables, security policies and the photo bucket.
   - ⚠️ This file **drops and recreates** the app tables. Only run it on a new or empty project.
3. Put your project URL and anon key in `lib/main.dart` (`Supabase.initialize`) and in `lib/supabase_config.dart`.
4. To make an account an admin, run this once in the SQL Editor:

   ```sql
   update public.profiles set is_admin = true
   where id = (select id from auth.users where email = 'you@example.com');
   ```

### 3. (Optional) Google Sign-In

Follow [`docs/google_sign_in_setup.md`](docs/google_sign_in_setup.md). It covers the Google Cloud OAuth clients, the SHA-1 key, the Supabase provider settings, and where to paste the Web Client ID (`lib/google_auth_config.dart`).

### 4. Run on Android

```bash
flutter run
```

Port `5000` is intentionally not used because it is occupied by PostgreSQL on
the development machine. The fixed port makes the demo URL predictable:
<http://localhost:5050>.
With a phone connected (USB debugging on) or an emulator running.

---

## Build an APK

```bash
flutter build apk --release
```

The APK is written to `build/app/outputs/flutter-apk/app-release.apk`, which is about 56 MB.

- Copy it to an Android phone and allow **Install unknown apps** to install it.
- Release builds are currently signed with the debug key. That's fine for testing, but not for publishing on Google Play.

---

## Tests

```bash
flutter analyze
flutter test
```

The tests cover the listing forms, room selection, onboarding flow, Google account and role rules, and the sign-in buttons.

---

## Project structure

```
lib/
  main.dart                  App start, Supabase init, startup routing
  login_screen.dart          Log in (email + Google)
  signup_screen.dart         Sign up as Traveler or Service Provider
  traveler_home_screen.dart  Explore / My Trips / Account
  trip_plan_screen.dart      Trip planning: group, dates, budget
  suggestions_screen.dart    Pick stays, transport, food
  itinerary_screen.dart      Day-by-day plan and cost check
  provider_listing_screen.dart  Provider dashboard and listing wizard
  admin_dashboard_screen.dart   Review listings, route closures, reports
  google_auth_service.dart   Google sign-in (Android / web)
  account_resolver.dart      Role and name rules (unit tested)
  supabase_service.dart      Database and storage calls
supabase/
  schema.sql                 Full database setup
  google_auth.sql            Google sign-in profile helpers
docs/
  google_sign_in_setup.md    Google Cloud + Supabase setup
test/                        Widget and unit tests
```

---

## Privacy

Google Sign-In receives only your name, email and Google account ID. See [`policy.md`](policy.md).

## Disclaimer

This project exists **for learning Android app development only**.

The first debug launch can take about a minute while Flutter compiles the
project and initializes Chrome. Later launches and hot reloads are faster
because the generated build is cached. For a presentation, start the app once
before demonstrating it and leave the Flutter process running.
- It comes with no warranty.
- It is not affiliated with any tourism authority, hotel or transport company.
- Any business names or prices shown in the app are examples or were entered by test users.
