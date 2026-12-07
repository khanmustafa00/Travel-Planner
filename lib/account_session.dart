import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'account_resolver.dart';
import 'mock_data.dart';
import 'supabase_service.dart';

/// Turns a signed-in Supabase user into the app's session (role, name,
/// SharedPreferences flags, MockStore ids). Used by Google sign-in, and by
/// main.dart when a session arrives from a redirect / deep link.
///
/// Role rules live in [decideAccount]: the existing account's role is read,
/// never overwritten, so a Google sign-in with an email that already has an
/// account (Supabase links the identity to that same user) keeps its role.
abstract final class AccountSession {
  /// SharedPreferences key holding the role chosen on the sign-up screen
  /// while the web OAuth redirect is in flight.
  static const pendingRoleKey = 'pending_signup_role';

  static Future<AccountDecision> establish(
    User user, {
    String? requestedRole,
    bool remember = true,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final pending = prefs.getString(pendingRoleKey);
    if (pending != null) await prefs.remove(pendingRoleKey);
    final wantedRole = requestedRole ?? pending;

    Map<String, dynamic>? profile;
    try {
      profile = await SupabaseDB.fetchMyProfile();
    } catch (e) {
      debugPrint('[AccountSession] profile read failed: $e');
    }

    final decision = decideAccount(
      metadata: user.userMetadata,
      profile: profile,
      email: user.email,
      requestedRole: wantedRole,
      isNewAccount: isNewlyCreatedAccount(user.createdAt, DateTime.now()),
    );

    // Fill missing metadata first (the app routes on metadata.role), then let
    // the DB function mirror it into profiles. Neither step is fatal: the
    // trigger already created the profile and routing uses [decision].
    try {
      await SupabaseDB.fillUserMetadata(decision.metadataUpdates);
    } catch (e) {
      debugPrint('[AccountSession] metadata update failed: $e');
    }
    if (profile == null ||
        (profile['name'] as String?)?.trim().isEmpty != false ||
        (decision.isProvider && profile['is_provider'] != true)) {
      try {
        await SupabaseDB.syncMyProfile();
      } catch (e) {
        debugPrint('[AccountSession] sync_my_profile failed '
            '(run supabase/google_auth.sql): $e');
      }
    }

    MockStore.currentProviderId = user.id;
    MockStore.isAdminSession = decision.isAdmin;
    if (remember) {
      await prefs.setBool('session_logged_in', true);
      await prefs.setBool('session_is_admin', decision.isAdmin);
      await prefs.setString(
          'session_name', decision.isAdmin ? 'Admin' : decision.name);
    }
    return decision;
  }
}
