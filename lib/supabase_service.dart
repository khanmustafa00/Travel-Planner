import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Thin wrapper around Supabase for all database + storage operations.
/// Every method throws on failure so callers can show the real error.
class SupabaseDB {
  static SupabaseClient get _db => Supabase.instance.client;
  static String? get userId => _db.auth.currentUser?.id;

  // ── Profile ───────────────────────────────

  /// The signed-in user's `public.profiles` row, or null if there is none.
  /// The row itself is created by the `on_auth_user_created` DB trigger.
  static Future<Map<String, dynamic>?> fetchMyProfile() async {
    final uid = userId;
    if (uid == null) return null;
    return _db
        .from('profiles')
        .select('id, name, is_provider, is_admin')
        .eq('id', uid)
        .maybeSingle();
  }

  /// Fills ONLY missing keys of auth user_metadata (role / name for a new
  /// Google account). Never sent with 'admin'.
  static Future<void> fillUserMetadata(Map<String, dynamic> data) async {
    if (data.isEmpty) return;
    await _db.auth.updateUser(UserAttributes(data: data));
  }

  /// Calls `public.sync_my_profile()` (supabase/google_auth.sql): creates the
  /// profile if missing, fills an empty name and applies a new account's
  /// provider choice. Idempotent and never touches is_admin.
  static Future<void> syncMyProfile() async {
    await _db.rpc('sync_my_profile');
  }

  // ── Listings ──────────────────────────────

  static Future<List<Map<String, dynamic>>> fetchListings() async {
    final res = await _db.from('listings').select().order('created_at');
    return List<Map<String, dynamic>>.from(res as List);
  }

  static Future<void> upsertListing(Map<String, dynamic> row) async {
    await _db.from('listings').upsert(row);
  }

  // ── Closures ──────────────────────────────

  static Future<List<Map<String, dynamic>>> fetchClosures() async {
    final res = await _db.from('closures').select().order('start_date');
    return List<Map<String, dynamic>>.from(res as List);
  }

  static Future<void> upsertClosure(Map<String, dynamic> row) async {
    await _db.from('closures').upsert(row);
  }

  static Future<void> deleteClosure(String id) async {
    await _db.from('closures').delete().eq('id', id);
  }

  // ── Itineraries ───────────────────────────

  static Future<List<Map<String, dynamic>>> fetchItineraries() async {
    final uid = userId;
    if (uid == null) return [];
    final res = await _db
        .from('itineraries')
        .select()
        .eq('user_id', uid)
        .order('saved_at', ascending: false);
    return List<Map<String, dynamic>>.from(res as List);
  }

  static Future<void> upsertItinerary(Map<String, dynamic> row) async {
    final uid = userId;
    if (uid == null) {
      throw const AuthException('Not signed in — trip saved on this device only.');
    }
    await _db.from('itineraries').upsert({...row, 'user_id': uid});
  }

  static Future<void> deleteItinerary(String id) async {
    await _db.from('itineraries').delete().eq('id', id);
  }

  // ── Destination requests ──────────────────

  static Future<List<Map<String, dynamic>>> fetchDestinationRequests() async {
    final res = await _db
        .from('destination_requests')
        .select()
        .order('requested_at');
    return List<Map<String, dynamic>>.from(res as List);
  }

  static Future<void> upsertDestinationRequest(Map<String, dynamic> row) async {
    await _db.from('destination_requests').upsert(row);
  }

  // ── Customer support ──────────────────────

  /// Email of the signed-in user, or null (also when Supabase is not set up,
  /// e.g. in tests).
  static String? get userEmail {
    try {
      return _db.auth.currentUser?.email;
    } catch (_) {
      return null;
    }
  }

  /// Tests replace the Edge Function call with this (no Supabase in tests).
  /// Receives the function name and JSON body; returns the response data.
  @visibleForTesting
  static Future<Object?> Function(String function, Map<String, dynamic> body)?
      invokeOverride;

  /// Sends a support query to the `support_query` Edge Function, which saves
  /// it in `support_queries` and emails the admin. Returns the function's
  /// JSON (`{ok, id, emailed}`); throws when the query could not be saved.
  static Future<Map<String, dynamic>> submitSupportQuery(
      Map<String, dynamic> body) async {
    final override = invokeOverride;
    final Object? data;
    if (override != null) {
      data = await override('support_query', body);
    } else {
      try {
        final res = await _db.functions.invoke('support_query', body: body);
        data = res.data;
      } on FunctionException catch (e) {
        final d = e.details;
        throw Exception(d is Map && d['error'] != null
            ? d['error']
            : 'Support service error (${e.status})');
      }
    }
    final map = data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
    if (map['ok'] != true) {
      throw Exception(map['error'] ?? 'The support service did not respond.');
    }
    return map;
  }

  // ── Photos ────────────────────────────────

  /// Upload from a file path (mobile/desktop).
  static Future<String?> uploadPhoto(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    final ext = filePath.split('.').last.toLowerCase().replaceAll('jpeg', 'jpg');
    return _uploadBytes(bytes, ext);
  }

  /// Upload from raw bytes (web / when path is unavailable).
  static Future<String?> uploadPhotoBytes(Uint8List bytes, String ext) =>
      _uploadBytes(bytes, ext.toLowerCase().replaceAll('jpeg', 'jpg'));

  /// Tests replace the storage upload with this (no Supabase in tests).
  @visibleForTesting
  static Future<String?> Function(Uint8List bytes, String ext)? uploadOverride;

  static Future<String?> _uploadBytes(Uint8List bytes, String ext) async {
    final override = uploadOverride;
    if (override != null) return override(bytes, ext);
    try {
      final uid = userId ?? 'anon';
      final name = '$uid/${DateTime.now().millisecondsSinceEpoch}.$ext';
      await _db.storage.from('listing-photos').uploadBinary(
            name,
            bytes,
            fileOptions: FileOptions(contentType: 'image/$ext', upsert: true),
          );
      return _db.storage.from('listing-photos').getPublicUrl(name);
    } catch (e) {
      debugPrint('[SupabaseDB] photo upload failed: $e');
      return null;
    }
  }
}
