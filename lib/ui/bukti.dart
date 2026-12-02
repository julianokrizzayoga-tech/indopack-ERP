// Ambil foto bukti (transfer, nota, faktur) dari kamera atau galeri.
// Bukti staf terautentikasi disimpan privat di VPS; mode lokal tanpa VPS memakai fallback lama.
// Mengembalikan URL atau referensi bukti VPS yang dapat dibaca lintas perangkat.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:printing/printing.dart';

import '../core/indopack_repository.dart';
import '../core/unified_storage_manager.dart';
import '../core/vps_sync_client.dart';
import 'app.dart';
import 'kit.dart';

/// Widget untuk menampilkan gambar dari URL, bukti privat VPS, atau file lokal.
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
    if (VpsSyncClient.buktiKasVps(path)) {
      return FutureBuilder<({Uint8List bytes, bool pdf})>(
        future: VpsSyncClient.bacaBuktiKas(path),
        builder: (context, snapshot) {
          if (snapshot.hasData) {
            if (snapshot.data!.pdf) {
              return Container(
                width: width,
                height: height,
                decoration: BoxDecoration(
                  color: const Color(0xFFF3F1EC),
                  borderRadius: BorderRadius.circular(borderRadius),
                ),
                child: const Center(child: Icon(Icons.picture_as_pdf_rounded)),
              );
            }
            return ClipRRect(
              borderRadius: BorderRadius.circular(borderRadius),
              child: Image.memory(
                snapshot.data!.bytes,
                width: width,
                height: height,
                fit: fit,
                errorBuilder: (_, _, _) =>
                    _placeholder(width, height, borderRadius),
              ),
            );
          }
          if (snapshot.hasError) {
            return _placeholder(width, height, borderRadius);
          }
          return SizedBox(
            width: width,
            height: height,
            child: Center(
              child: CircularProgressIndicator(strokeWidth: 2, color: GK.red),
            ),
          );
        },
      );
    }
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
              Text(
                'Gagal memuat',
                style: TextStyle(fontSize: 10, color: GK.muted),
              ),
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
              Icon(
                Icons.image_not_supported_rounded,
                color: GK.muted,
                size: 24,
              ),
              SizedBox(height: 4),
              Text(
                'File lokal hilang',
                style: TextStyle(fontSize: 10, color: GK.muted),
              ),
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

  Widget _placeholder(double? width, double? height, double radius) =>
      Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: const Color(0xFFF3F1EC),
          borderRadius: BorderRadius.circular(radius),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.broken_image_rounded, color: GK.muted, size: 24),
            const SizedBox(height: 4),
            Text(
              'Bukti tidak dapat dibuka',
              style: TextStyle(fontSize: 10, color: GK.muted),
            ),
          ],
        ),
      );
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
          title: Text(
            judul,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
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

/// Membuka lampiran bukti kas/faktur — mendukung gambar (zoom fullscreen) maupun PDF.
Future<void> bukaLampiranBukti(
  BuildContext context,
  String urlAtauPath, {
  String judul = 'Lampiran Bukti',
  String? mimeType,
  String? namaFile,
}) async {
  final m = (mimeType ?? '').toLowerCase();
  final p = urlAtauPath.toLowerCase();
  final isPdf = m.contains('pdf') || p.endsWith('.pdf') || p.startsWith('data:application/pdf');
  if (!isPdf) {
    lihatFotoBukti(context, urlAtauPath, judul: judul);
    return;
  }
  try {
    final res = await VpsSyncClient.bacaBuktiKas(urlAtauPath);
    if (!context.mounted) return;
    final fname = (namaFile != null && namaFile.trim().isNotEmpty)
        ? (namaFile.toLowerCase().endsWith('.pdf') ? namaFile : '$namaFile.pdf')
        : 'lampiran_bukti.pdf';
    await Printing.sharePdf(bytes: res.bytes, filename: fname);
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Gagal membuka PDF: $e')),
    );
  }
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
        builder: (context) => GkList(
          children: [
            // Versi web (laptop/iPhone browser): cukup unggah file/foto.
            if (!kIsWeb)
              GkTile(
                leading: const IconBox(
                  Icons.photo_camera_rounded,
                  soft: Soft.red,
                ),
                title: 'Kamera',
                onTap: () => Navigator.pop(context, ImageSource.camera),
              ),
            GkTile(
              leading: const IconBox(
                Icons.photo_library_rounded,
                soft: Soft.sky,
              ),
              title: kIsWeb ? 'Pilih file / foto' : 'Galeri / screenshot',
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      );
  if (sumber == null) return null;
  try {
    final f = await ImagePicker().pickImage(
      source: sumber,
      imageQuality: 70,
      maxWidth: 1600,
    );
    if (f == null) return null;
    onFotoLokal?.call(f.path);

    final bytes = await f.readAsBytes();
    if (VpsSyncClient.ready) {
      try {
        return await VpsSyncClient.unggahBuktiKas(bytes);
      } catch (e) {
        if (context.mounted) toast(context, 'Bukti gagal diunggah ke VPS: $e');
        return null;
      }
    }

    // Guest/offline lokal memakai jalur penyimpanan lama sampai layanan VPS tersedia.
    final result = await UnifiedStorageManager.uploadImageWithFailover(
      bytes: kIsWeb ? bytes : null,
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
