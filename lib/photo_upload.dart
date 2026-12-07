import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

/// Picks one photo from the gallery and uploads it to Supabase Storage.
/// Returns the permanent public URL, or null if the user cancelled.
Future<String?> pickAndUploadPhoto(String listingId) async {
  final picked = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    maxWidth: 1200,
    imageQuality: 85,
  );
  if (picked == null) return null;

  final ext = picked.path.split('.').last.toLowerCase();
  final fileName = '$listingId/${const Uuid().v4()}.$ext';

  await Supabase.instance.client.storage
      .from('listing-photos')
      .upload(fileName, File(picked.path));

  return Supabase.instance.client.storage
      .from('listing-photos')
      .getPublicUrl(fileName);
}
