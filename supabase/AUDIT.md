# Supabase ↔ App audit

Every column in `supabase/schema.sql` checked against the Dart code that reads or writes it.
Line numbers are as of this audit.

## Where the database code lives

| What | File |
|---|---|
| Full schema, RLS, storage | `supabase/schema.sql` |
| Read-only checks to run afterwards | `supabase/verify.sql` |
| Every Supabase call (tables + storage) | `lib/supabase_service.dart` |
| Row ↔ object mapping (`toSupabase` / `fromSupabase`) | `lib/mock_data.dart` |
| Load / save logic, local cache fallback | `lib/mock_data.dart` (`MockStore`) |
| Startup loads + error banner | `lib/main.dart` (`_route`) |
| Sign-up metadata → `profiles` trigger | `lib/signup_screen.dart` (`signUp(data: …)`) |
| Role used for routing | `lib/login_screen.dart`, `lib/main.dart` (`userMetadata['role']`) |
| Photo uploads | `lib/supabase_service.dart` (`_uploadBytes`), `lib/photo_upload.dart` |

## Column mapping

### `listings` — `MockListing` (`mock_data.dart:179` fromSupabase, `:190` toSupabase)

| Column | Type | Dart field | Written | Read | OK |
|---|---|---|---|---|---|
| id | text PK | `id` | yes | yes | ✓ |
| provider_id | uuid → auth.users | `providerId` | yes | yes | ✓ must be a logged-in user id |
| type | text, check guesthouse/transport/restaurant | `type` | yes | yes | ✓ |
| business_name | text | `businessName` | yes | yes | ✓ |
| destination | text | `destination` | yes | yes | ✓ |
| status | text, check pending/approved/rejected | `status` | yes | yes | ✓ |
| rejection_reason | text null | `rejectionReason` | yes | yes | ✓ |
| details | jsonb | `details` | yes | yes | ✓ was missing → PGRST204 |
| created_at | timestamptz default now() | — | no | order by (`supabase_service.dart:15`) | ✓ |
| updated_at | timestamptz, trigger | — | no | no | ✓ |

### `closures` — `RouteClosure` (`mock_data.dart:310`, `:320`)

| Column | Type | Dart field | OK |
|---|---|---|---|
| id | text PK | `id` | ✓ |
| route | text | `route` | ✓ |
| destination | text | `destination` | ✓ |
| reason | text | `reason` | ✓ |
| start_date | timestamp | `start` | ✓ ordered by (`supabase_service.dart:26`) |
| end_date | timestamp | `end` | ✓ |
| map_url | text null | `mapUrl` | ✓ |
| created_at | timestamptz default | — | ✓ |

### `itineraries` — `SavedItinerary` (`mock_data.dart:459`, `:471`)

| Column | Type | Dart field | OK |
|---|---|---|---|
| id | text PK | `id` | ✓ |
| user_id | uuid → auth.users | added in `SupabaseDB.upsertItinerary` | ✓ |
| title | text | `title` | ✓ |
| destinations | text[] | `destinations` (List<String>) | ✓ |
| start_date | timestamp | `startDate` | ✓ |
| end_date | timestamp | `endDate` | ✓ |
| group_size | integer | `groupSize` | ✓ |
| budget_pkr | integer | `budgetPkr` | ✓ |
| items | jsonb | `items` → `ItineraryItem.toJson()` | ✓ |
| saved_at | timestamp | `savedAt` | ✓ was missing → 42703 |
| created_at | timestamptz default | — | ✓ |

### `destination_requests` — `DestinationRequest` (`mock_data.dart:1581`, `:1589`) — NEW

| Column | Type | Dart field | OK |
|---|---|---|---|
| id | text PK | `id` | ✓ |
| name | text | `name` | ✓ |
| requested_by | uuid → auth.users | `requestedBy` | ✓ |
| status | text check | `status` | ✓ |
| requested_at | timestamp | `requestedAt` | ✓ |

### `profiles` — NEW, filled by trigger from `signUp(data: …)` in `signup_screen.dart`

| Column | Source in sign-up `data` | OK |
|---|---|---|
| id | auth user id | ✓ |
| name | `name` | ✓ |
| phone | `phone` | ✓ |
| business_name | `business_name` | ✓ |
| service_type | `service_type` | ✓ |
| is_provider | `role == 'provider'` | ✓ |
| is_admin | never from sign-up; set by SQL only | ✓ |

### Storage — bucket `listing-photos`, public

Upload paths: `<user_id>/<ms>.<ext>` (`supabase_service.dart`) and `<listingId>/<uuid>.<ext>` (`photo_upload.dart`).
Any logged-in user can upload. Only the uploader or an admin can overwrite or delete. Anyone can read.

## Who can do what (RLS)

| Table | Logged out | Traveler | Provider (own rows) | Admin |
|---|---|---|---|---|
| listings | read approved | read approved | read own, insert as pending, edit → back to pending, delete if not approved | everything |
| closures | read | read | read | everything |
| itineraries | — | own rows only | own rows only | own rows only |
| destination_requests | read approved | read approved | read own, insert as pending | everything |
| profiles | — | read own | read own | read all |

## Root causes found and fixed

| # | Problem | Where | Fix |
|---|---|---|---|
| 1 | `listings.details` column missing → PGRST204 on every listing save | DB | schema.sql recreates the table |
| 2 | `itineraries.saved_at` missing → 42703 on every trip load | DB | schema.sql |
| 3 | IDs came from a counter reset on each launch (`list_100`, `itin_1`) and shared by all users → saves overwrote other rows or were blocked by RLS | `mock_data.dart` `nextListingId` / `nextItineraryId` | UUID-based ids |
| 4 | Admin approve/reject called `saveListings()`, which pushed **every** in-memory listing, including the hard-coded seed rows, to Supabase. This is why seed data came back. | `admin_dashboard_screen.dart` `_approve` / `_reject` | Writes only the changed listing (`MockStore.updateListing`); `saveListings()` removed |
| 5 | Adding a closure pushed all seed closures too | `mock_data.dart` `addClosure` | Writes one row (`SupabaseDB.upsertClosure`) |
| 6 | Destination requests saved on the phone only, so the admin never saw them | `mock_data.dart` | New `destination_requests` table and load/save |
| 7 | `upsert` runs the INSERT policy even for existing rows, so admins could not approve a provider's listing | RLS | Admins have their own insert policy |
| 8 | Admin role checked from `user_metadata`, which users can edit themselves | RLS | `profiles.is_admin` + `is_admin()` |
| 9 | Dates shifted +5h after a round trip | DB types | `timestamp` for dates the app sends |
| 10 | Deletes, trip saves, closure adds and admin edits threw unhandled or silent errors | screens | All show the real Supabase error in a red SnackBar |

## Known limits (not bugs, but worth knowing)

- The app has no demo data. Every listing, closure, food option and request comes from Supabase. Empty tables show empty-state messages.
- The offline cache (`listings_cache_v2`, `closures_cache_v2`) only holds copies of real rows. The old `mock_listings` / `mock_closures` caches, which held demo data, are deleted on startup.
- The app still opens the admin dashboard based on `user_metadata.role`. The database only lets someone act as admin when `profiles.is_admin` is true. Set both (SQL at the end of `schema.sql`).
- A provider must be logged in to save a listing. `provider_id` has to be a real user id.
