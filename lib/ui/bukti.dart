// Ambil foto bukti (transfer, nota, faktur) dari kamera atau galeri.
// Otomatis mengunggah ke Cloudinary via UnifiedStorageManager (Failover + Offline-first).
// Mengembalikan HTTPS URL jika online, atau local path jika offline.
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/indopack_repository.dart';
import '../core/unified_storage_manager.dart';
import 'app.dart';
import 'kit.dart';

Future<String?> ambilFotoBukti(
  BuildContext context, {
  String judul = 'Foto bukti',
  String folder = 'indopack_media',
  String? entityType,
  String? entityId,
  String? fieldName,
  IndopackRepository? repo,
  /// Dipanggil dengan path foto di HP sebelum diunggah (mis. untuk OCR nominal).
  void Function(String pathLokal)? onFotoLokal,
}) async {
  final sumber = await showGkSheet<ImageSource>(
    context,
    title: judul,
    builder: (context) => GkList(children: [
      GkTile(
        leading: const IconBox(Icons.photo_camera_rounded, soft: Soft.red),
        title: 'Kamera',
        onTap: () => Navigator.pop(context, ImageSource.camera),
      ),
      GkTile(
        leading: const IconBox(Icons.photo_library_rounded, soft: Soft.sky),
        title: 'Galeri / screenshot',
        onTap: () => Navigator.pop(context, ImageSource.gallery),
      ),
    ]),
  );
  if (sumber == null) return null;
  try {
    final f = await ImagePicker().pickImage(source: sumber, imageQuality: 70, maxWidth: 1600);
    if (f == null) return null;
    onFotoLokal?.call(f.path);

    // Upload with failover to Cloudinary
    final result = await UnifiedStorageManager.uploadImageWithFailover(
      filePath: f.path,
      folder: folder,
      entityType: entityType,
      entityId: entityId,
      fieldName: fieldName,
      repo: repo,
      localDb: gk.local,
    );
    return result.urlOrPath;
  } catch (e) {
    if (context.mounted) toast(context, 'Foto tidak bisa diambil: $e');
    return null;
  }
}
