/// Pure rules for turning a signed-in Supabase user into the app's session:
/// which role to route by, which name to show, and which user_metadata keys
/// are missing and may be filled in.
///
/// Kept free of Supabase so it can be unit tested (Supabase is not
/// initialised in tests). `account_session.dart` feeds it real data.
library;

/// Roles the app routes by. Stored as the strings 'traveler' / 'provider' /
/// 'admin' in auth user_metadata.role, the same as email sign-up writes.
abstract final class AccountRoles {
  static const traveler = 'traveler';
  static const provider = 'provider';
  static const admin = 'admin';

  /// Roles a user may give themself (sign-up). Admin is never self-assigned.
  static const selfAssignable = {traveler, provider};
}

class AccountDecision {
  const AccountDecision({
    required this.role,
    required this.name,
    required this.metadataUpdates,
  });

  /// 'traveler', 'provider' or 'admin'.
  final String role;

  /// Display name for the home screen ('Admin' is applied by the caller).
  final String name;

  /// Keys to write to auth user_metadata. Only ever fills keys that are
  /// missing; never contains 'admin' and never replaces an existing role.
  final Map<String, dynamic> metadataUpdates;

  bool get isAdmin => role == AccountRoles.admin;
  bool get isProvider => role == AccountRoles.provider;
}

String? _clean(Object? v) {
  if (v is! String) return null;
  final t = v.trim();
  return t.isEmpty ? null : t;
}

/// The name Google put in user_metadata (`full_name` first, then `name`).
String? googleDisplayName(Map<String, dynamic>? metadata) {
  if (metadata == null) return null;
  return _clean(metadata['full_name']) ?? _clean(metadata['name']);
}

/// Decides role and name for a signed-in user.
///
/// * [metadata] — auth user_metadata (email sign-up writes `role`, `name`;
///   Google adds `full_name`, `name`, `avatar_url`, …).
/// * [profile] — the user's `public.profiles` row, or null if it could not
///   be read. `is_admin` there is the value the database trusts.
/// * [requestedRole] — the role picked on the sign-up screen, or null when
///   signing in from the login screen. Only used when [isNewAccount] is true
///   and the account has no role yet; an existing account's role is never
///   changed (an older account without a role stays a traveler).
AccountDecision decideAccount({
  Map<String, dynamic>? metadata,
  Map<String, dynamic>? profile,
  String? email,
  String? requestedRole,
  bool isNewAccount = false,
}) {
  final meta = metadata ?? const <String, dynamic>{};
  final metaRole = _clean(meta['role']);
  final hasValidMetaRole = metaRole == AccountRoles.admin ||
      AccountRoles.selfAssignable.contains(metaRole);

  final String role;
  if (profile?['is_admin'] == true || metaRole == AccountRoles.admin) {
    role = AccountRoles.admin;
  } else if (hasValidMetaRole) {
    role = metaRole!; // existing account: keep what it already is
  } else if (profile?['is_provider'] == true) {
    role = AccountRoles.provider;
  } else if (isNewAccount && requestedRole == AccountRoles.provider) {
    role = AccountRoles.provider;
  } else {
    role = AccountRoles.traveler;
  }

  final emailName = _clean(email?.split('@').first);
  final name = _clean(profile?['name']) ??
      _clean(meta['name']) ??
      googleDisplayName(meta) ??
      emailName ??
      'Traveler';

  final updates = <String, dynamic>{};
  if (!hasValidMetaRole && role != AccountRoles.admin) {
    updates['role'] = role;
  }
  if (_clean(meta['name']) == null && name != 'Traveler') {
    updates['name'] = name;
  }

  return AccountDecision(role: role, name: name, metadataUpdates: updates);
}

/// True when an auth user was created within [window] of [now] — i.e. this
/// sign-in just created the account (Google sign-up), so the role picked on
/// the sign-up screen may be applied. [createdAt] is Supabase's ISO string.
bool isNewlyCreatedAccount(
  String? createdAt,
  DateTime now, {
  Duration window = const Duration(minutes: 10),
}) {
  final created = createdAt == null ? null : DateTime.tryParse(createdAt);
  if (created == null) return false;
  return now.toUtc().difference(created.toUtc()).abs() <= window;
}
