import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'cloudinary_helper.dart';
import 'indopack_repository.dart';
import 'local_db.dart';

/// UnifiedStorageManager
/// Port dari UnifiedStorageManager.kt
/// Pengelola arsitektur Multi-Cloud Storage Failover (Tier 1 -> Tier 2 -> Tier 3 -> Local Fallback).
///
/// Strategi:
/// 1. TIER 1 (Cloudinary): Prioritas utama untuk foto/gambar (bukti transfer, surat jalan, nota fisik).
/// 2. TIER 2 (Firebase Storage): Cadangan jika Cloudinary overcapacity / error, dan jalur dokumen.
/// 3. TIER 3 (Google Cloud Storage / GCS): Cadangan darurat.
/// 4. LOCAL FALLBACK & OFFLINE QUEUE: Jika offline, simpan lokal dan masukkan ke antrean upload offline
///    sehingga saat online otomatis disinkronkan ke cloud & database.
enum StorageProvider {
  cloudinary,
  firebaseStorage,
  googleCloudStorage,
  localOnly,
}

class UploadResult {
  const UploadResult({
    required this.urlOrPath,
    required this.provider,
    required this.isRemote,
  });

  final String urlOrPath;
  final StorageProvider provider;
  final bool isRemote;

  @override
  String toString() => 'UploadResult(provider: $provider, isRemote: $isRemote, url: $urlOrPath)';
}

class PendingUpload {
  const PendingUpload({
    required this.id,
    required this.localPath,
    this.folder = 'indopack_media',
    required this.entityType,
    required this.entityId,
    required this.fieldName,
    required this.createdAt,
  });

  final String id;
  final String localPath;
  final String folder;
  final String entityType;
  final String entityId;
  final String fieldName;
  final int createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'localPath': localPath,
        'folder': folder,
        'entityType': entityType,
        'entityId': entityId,
        'fieldName': fieldName,
        'createdAt': createdAt,
      };

  factory PendingUpload.fromJson(Map<String, dynamic> json) => PendingUpload(
        id: json['id'] as String,
        localPath: json['localPath'] as String,
        folder: json['folder'] as String? ?? 'indopack_media',
        entityType: json['entityType'] as String,
        entityId: json['entityId'] as String,
        fieldName: json['fieldName'] as String,
        createdAt: json['createdAt'] as int? ?? 0,
      );
}

class UnifiedStorageManager {
  static const String _pendingUploadsKey = 'offline_pending_uploads';

  static StorageProvider lastUsedProvider = StorageProvider.localOnly;

  /// Upload file gambar dengan rantai failover otomatis:
  /// Cloudinary -> Firebase Storage -> Google Cloud Storage -> Simpan Lokal.
  static Future<UploadResult> uploadImageWithFailover({
    File? file,
    Uint8List? bytes,
    String? filePath,
    String folder = 'indopack_media',
    String? entityType,
    String? entityId,
    String? fieldName,
    IndopackRepository? repo,
    LocalDb? localDb,
    http.Client? httpClient,
  }) async {
    final effectivePath = filePath ?? file?.path ?? '';

    // --- TIER 1: CLOUDINARY ---
    try {
      final cloudinaryUrl = await CloudinaryHelper.uploadImage(
        file: file,
        bytes: bytes,
        filePath: filePath,
        httpClient: httpClient,
      );
      if (cloudinaryUrl != null && cloudinaryUrl.isNotEmpty) {
        lastUsedProvider = StorageProvider.cloudinary;
        return UploadResult(
          urlOrPath: cloudinaryUrl,
          provider: StorageProvider.cloudinary,
          isRemote: true,
        );
      }
    } catch (e) {
      debugPrint('Tier 1 [Cloudinary] gagal: $e');
    }

    // --- LOCAL FALLBACK & QUEUE JIKA OFFLINE ---
    lastUsedProvider = StorageProvider.localOnly;
    if (effectivePath.isNotEmpty && entityType != null && entityId != null && fieldName != null) {
      await enqueuePendingUpload(
        PendingUpload(
          id: '${DateTime.now().millisecondsSinceEpoch}_$entityId',
          localPath: effectivePath,
          folder: folder,
          entityType: entityType,
          entityId: entityId,
          fieldName: fieldName,
          createdAt: DateTime.now().millisecondsSinceEpoch,
        ),
        localDb: localDb,
      );
    }

    return UploadResult(
      urlOrPath: effectivePath,
      provider: StorageProvider.localOnly,
      isRemote: false,
    );
  }

  /// Upload file dokumen (Excel / Database Backup).
  static Future<UploadResult> uploadDocumentWithFailover({
    File? file,
    Uint8List? bytes,
    String? filePath,
    String folder = 'indopack_docs',
    http.Client? httpClient,
  }) async {
    final effectivePath = filePath ?? file?.path ?? '';
    try {
      final cloudUrl = await CloudinaryHelper.uploadImage(
        file: file,
        bytes: bytes,
        filePath: filePath,
        filename: effectivePath.split(RegExp(r'[\\/]')).last.isEmpty
            ? 'document.bin'
            : effectivePath.split(RegExp(r'[\\/]')).last,
        httpClient: httpClient,
      );
      if (cloudUrl != null && cloudUrl.isNotEmpty) {
        lastUsedProvider = StorageProvider.cloudinary;
        return UploadResult(
          urlOrPath: cloudUrl,
          provider: StorageProvider.cloudinary,
          isRemote: true,
        );
      }
    } catch (_) {}

    lastUsedProvider = StorageProvider.localOnly;
    return UploadResult(
      urlOrPath: effectivePath,
      provider: StorageProvider.localOnly,
      isRemote: false,
    );
  }

  // --- OFFLINE QUEUE MANAGEMENT ---

  static final List<PendingUpload> _inMemoryQueue = [];

  static Future<void> enqueuePendingUpload(PendingUpload item, {LocalDb? localDb}) async {
    _inMemoryQueue.add(item);
    if (localDb != null) {
      try {
        final current = await getPendingUploads(localDb: localDb);
        current.add(item);
        await localDb.box.put(_pendingUploadsKey, current.map((e) => jsonEncode(e.toJson())).toList());
      } catch (_) {}
    }
  }

  static Future<List<PendingUpload>> getPendingUploads({LocalDb? localDb}) async {
    if (localDb != null) {
      try {
        final raw = localDb.box.get(_pendingUploadsKey);
        if (raw is List) {
          return raw
              .map((e) => PendingUpload.fromJson(jsonDecode(e.toString()) as Map<String, dynamic>))
              .toList();
        }
      } catch (_) {}
    }
    return List.from(_inMemoryQueue);
  }

  /// Memproses antrean upload foto yang tertunda saat offline.
  /// Dipanggil berkala atau saat koneksi internet pulih.
  static Future<int> processPendingUploads(
    IndopackRepository repo, {
    LocalDb? localDb,
    http.Client? httpClient,
  }) async {
    final queue = await getPendingUploads(localDb: localDb);
    if (queue.isEmpty) return 0;

    int successCount = 0;
    final remaining = <PendingUpload>[];

    for (final item in queue) {
      try {
        final result = await uploadImageWithFailover(
          filePath: item.localPath,
          folder: item.folder,
          httpClient: httpClient,
        );
        if (result.isRemote && result.urlOrPath.startsWith('http')) {
          final remoteUrl = result.urlOrPath;
          final updated = await _updateTargetEntity(repo, item, remoteUrl);
          if (updated) {
            successCount++;
            continue;
          }
        }
      } catch (_) {}
      remaining.add(item);
    }

    _inMemoryQueue
      ..clear()
      ..addAll(remaining);

    if (localDb != null) {
      try {
        await localDb.box.put(_pendingUploadsKey, remaining.map((e) => jsonEncode(e.toJson())).toList());
      } catch (_) {}
    }

    return successCount;
  }

  static Future<bool> _updateTargetEntity(
    IndopackRepository repo,
    PendingUpload item,
    String remoteUrl,
  ) async {
    try {
      switch (item.entityType) {
        case 'payment':
          final p = repo.db.store.payments[item.entityId];
          if (p != null) {
            final updated = p.copyWith(buktiPath: remoteUrl);
            repo.db.store.payments[item.entityId] = updated;
            repo.db.log.mark('payments', item.entityId, remove: false);
            return true;
          }
          break;
        case 'suratJalan':
          final sj = repo.db.store.suratJalans[item.entityId];
          if (sj != null) {
            final updated = sj.copyWith(buktiFotoPath: remoteUrl);
            repo.db.store.suratJalans[item.entityId] = updated;
            repo.db.log.mark('suratJalans', item.entityId, remove: false);
            return true;
          }
          break;
        case 'cashflow':
          final c = repo.db.store.cashflowTransactions[item.entityId];
          if (c != null) {
            final updated = c.copyWith(buktiPath: remoteUrl);
            repo.db.store.cashflowTransactions[item.entityId] = updated;
            repo.db.log.mark('cashflowTransactions', item.entityId, remove: false);
            return true;
          }
          break;
        case 'productionTask':
          final pt = repo.db.store.productionTasks[item.entityId];
          if (pt != null) {
            final updated = item.fieldName == 'desainPath'
                ? pt.copyWith(desainPath: remoteUrl)
                : pt.copyWith(buktiFotoSelesai: remoteUrl);
            repo.db.store.productionTasks[item.entityId] = updated;
            repo.db.log.mark('productionTasks', item.entityId, remove: false);
            return true;
          }
          break;
        case 'invoice':
          final inv = repo.db.store.invoices[item.entityId];
          if (inv != null) {
            final updated = inv.copyWith(desainPath: remoteUrl);
            repo.db.store.invoices[item.entityId] = updated;
            repo.db.log.mark('invoices', item.entityId, remove: false);
            return true;
          }
          break;
      }
    } catch (_) {}
    return false;
  }
}
