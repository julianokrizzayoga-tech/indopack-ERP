import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:http/http.dart' as http;

/// CloudinaryHelper
/// Port dari CloudinaryHelper.kt
/// Mengunggah file gambar (bukti transfer, surat jalan, foto opname, nota)
/// ke Cloudinary secara direct unsigned upload.
/// URL aman HTTPS (https://res.cloudinary.com/...) akan disimpan di database
/// sehingga semua perangkat yang terhubung langsung bisa melihat foto yang sama.
class CloudinaryHelper {
  static const String cloudName = 'kznivbf4';
  static const String uploadPreset = 'indopack_upload';
  static const String uploadUrl = 'https://api.cloudinary.com/v1_1/$cloudName/image/upload';

  /// Upload file gambar ke Cloudinary.
  /// Mengembalikan URL HTTPS Cloudinary jika berhasil, atau null jika gagal/offline.
  static Future<String?> uploadImage({
    File? file,
    Uint8List? bytes,
    String? filePath,
    String filename = 'upload.jpg',
    http.Client? httpClient,
  }) async {
    final client = httpClient ?? http.Client();
    try {
      Uint8List? fileBytes = bytes;
      if (fileBytes == null && filePath != null) {
        final f = File(filePath);
        if (await f.exists() && await f.length() > 0) {
          fileBytes = await f.readAsBytes();
          filename = filePath.split(RegExp(r'[\\/]')).last;
        }
      } else if (fileBytes == null && file != null) {
        if (await file.exists() && await file.length() > 0) {
          fileBytes = await file.readAsBytes();
          filename = file.path.split(RegExp(r'[\\/]')).last;
        }
      }

      if (fileBytes == null || fileBytes.isEmpty) {
        return null;
      }

      final request = http.MultipartRequest('POST', Uri.parse(uploadUrl))
        ..fields['upload_preset'] = uploadPreset
        ..files.add(http.MultipartFile.fromBytes(
          'file',
          fileBytes,
          filename: filename,
        ));

      final streamedResponse = await client.send(request);
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final secureUrl = data['secure_url'] as String?;
        if (secureUrl != null && secureUrl.isNotEmpty) {
          return secureUrl;
        }
      }
    } catch (_) {
      // Gagal koneksi / offline
      return null;
    } finally {
      if (httpClient == null) {
        client.close();
      }
    }
    return null;
  }
}
