// Ambil foto bukti (transfer, nota, faktur) dari kamera atau galeri.
// Otomatis mengunggah ke Cloudinary via UnifiedStorageManager (Failover + Offline-first).
// Mengembalikan HTTPS URL jika online, atau local path jika offline.
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/indopack_repository.dart';
import '../core/unified_storage_manager.dart';
import 'app.dart';
import 'kit.dart';

/// Widget serbaguna untuk menampilkan gambar dari URL internet (Cloudinary dll)
/// maupun file lokal perangkat secara otomatis.
class GambarBukti extends StatelessWidget {
  const GambarBukti(
    this.urlAtauPath, {
    super.key,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius = 8,
  });

  final String? urlAtauPath;
  final double? width;
  final double? height;
  final BoxFit fit;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    if (urlAtauPath == null || urlAtauPath!.trim().isEmpty) {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: const Color(0xFFF3F1EC),
          borderRadius: BorderRadius.circular(borderRadius),
        ),
        child: Icon(Icons.broken_image_outlined, color: GK.muted, size: 28),
      );
    }

    final path = urlAtauPath!.trim();
    final isNetwork = path.startsWith('http://') || path.startsWith('https://');

    Widget imageWidget;
    if (isNetwork) {
      imageWidget = Image.network(
        path,
        width: width,
        height: height,
        fit: fit,
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return Container(
            width: width,
            height: height,
            color: const Color(0xFFF3F1EC),
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2, color: GK.red),
              ),
            ),
          );
        },
        errorBuilder: (context, error, stackTrace) => Container(
          width: width,
          height: height,
          color: const Color(0xFFF3F1EC),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.broken_image_rounded, color: GK.muted, size: 24),
              SizedBox(height: 4),
              Text('Gagal memuat', style: TextStyle(fontSize: 10, color: GK.muted)),
            ],
          ),
        ),
      );
    } else {
      // Web (iPhone lewat browser) tidak bisa membaca file lokal: tampilkan placeholder.
      final f = kIsWeb ? null : File(path);
      if (f != null && f.existsSync()) {
        imageWidget = Image.file(
          f,
          width: width,
          height: height,
          fit: fit,
          errorBuilder: (_, _, _) => Container(
            width: width,
            height: height,
            color: const Color(0xFFF3F1EC),
            child: Icon(Icons.broken_image_rounded, color: GK.muted, size: 24),
          ),
        );
      } else {
        imageWidget = Container(
          width: width,
          height: height,
          color: const Color(0xFFF3F1EC),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.image_not_supported_rounded, color: GK.muted, size: 24),
              SizedBox(height: 4),
              Text('File lokal hilang', style: TextStyle(fontSize: 10, color: GK.muted)),
            ],
          ),
        );
      }
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: imageWidget,
    );
  }
}

/// Menampilkan foto bukti dalam dialog fullscreen interaktif
/// dilengkapi zoom in/out, pan gesture, dan tombol tutup.
void lihatFotoBukti(
  BuildContext context,
  String urlAtauPath, {
  String judul = 'Foto Bukti',
}) {
  showDialog<void>(
    context: context,
    builder: (dCtx) => Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black.withAlpha(200),
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.close_rounded, color: Colors.white),
            onPressed: () => Navigator.pop(dCtx),
          ),
          title: Text(judul, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
        ),
        body: Center(
          child: InteractiveViewer(
            panEnabled: true,
            minScale: 0.8,
            maxScale: 4.0,
            child: GambarBukti(
              urlAtauPath,
              fit: BoxFit.contain,
              borderRadius: 0,
            ),
          ),
        ),
      ),
    ),
  );
}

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
      // Versi web (laptop/iPhone browser): cukup unggah file/foto.
      if (!kIsWeb)
        GkTile(
          leading: const IconBox(Icons.photo_camera_rounded, soft: Soft.red),
          title: 'Kamera',
          onTap: () => Navigator.pop(context, ImageSource.camera),
        ),
      GkTile(
        leading: const IconBox(Icons.photo_library_rounded, soft: Soft.sky),
        title: kIsWeb ? 'Pilih file / foto' : 'Galeri / screenshot',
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
      // Web: path berupa blob URL, jadi kirim isi foto langsung.
      bytes: kIsWeb ? await f.readAsBytes() : null,
      filePath: kIsWeb ? null : f.path,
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
