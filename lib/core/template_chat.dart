// Template chat WhatsApp yang bisa diubah dari Pengaturan. Tersimpan di profil usaha, jadi sama di semua HP.
import 'dart:convert';

import 'entities.dart';
import 'indopack_repository.dart';

class TemplateChat {
  const TemplateChat(this.id, this.judul, this.bawaan, this.kolom);
  final String id, judul, bawaan;

  /// Kolom yang bisa dipakai di teks → artinya.
  final Map<String, String> kolom;
}

const _garis = '--------------------------------';

const daftarTemplateChat = [
  TemplateChat(
    'penawaran',
    'Penawaran harga',
    '*PENAWARAN HARGA - INDOPACK LESTARI*\nKepada: {customer}\nRef: {nomor}\n$_garis\n{rincian}\n$_garis\n{ringkasan}\n{catatan}\n$_garis\nPenawaran berlaku sampai {berlaku}.\nBalas *OKE* untuk lanjut produksi. Terima kasih.',
    {'customer': 'nama customer', 'nomor': 'nomor invoice', 'rincian': 'daftar barang dan harga', 'ringkasan': 'total, DP, estimasi kirim', 'catatan': 'catatan invoice', 'berlaku': 'tanggal berlaku'},
  ),
  TemplateChat(
    'ingat_dp',
    'Ingat DP',
    'Halo Kak {nama}, pesanan {barang} sudah kami siapkan.\nMohon DP {dp} supaya produksi bisa mulai.\n{rekening}\nInvoice: {nomor}. Terima kasih.',
    {'nama': 'nama customer', 'barang': 'daftar barang', 'dp': 'jumlah DP', 'rekening': 'rekening tujuan', 'nomor': 'nomor invoice'},
  ),
  TemplateChat(
    'ingat_lunas',
    'Ingat pelunasan',
    'Halo {nama}, kami dari Indopack Lestari ingin mengingatkan tagihan {keterangan} sebesar *{sisa}*{tempo}\n{rekening}\nAbaikan pesan ini jika sudah membayar. Terima kasih.',
    {'nama': 'nama customer', 'keterangan': 'nomor pesanan', 'sisa': 'sisa tagihan', 'tempo': 'keterangan jatuh tempo', 'rekening': 'rekening tujuan'},
  ),
  TemplateChat(
    'tagih_tegas',
    'Tagihan lewat tempo (tegas)',
    'Halo {nama}, tagihan {keterangan} sebesar *{sisa}* sudah lewat {telat} hari dari jatuh tempo {jatuh_tempo}.\nMohon segera diselesaikan, atau kabari kami jadwal pembayarannya.\n{rekening}\nAbaikan pesan ini jika sudah membayar. Terima kasih.',
    {'nama': 'nama customer', 'keterangan': 'nomor pesanan', 'sisa': 'sisa tagihan', 'telat': 'jumlah hari telat', 'jatuh_tempo': 'tanggal jatuh tempo', 'rekening': 'rekening tujuan'},
  ),
  TemplateChat(
    'tagih_kepastian',
    'Tagihan lewat tempo (minta kepastian)',
    'Halo {nama}, tagihan {keterangan} sebesar *{sisa}* sudah lewat {telat} hari dari jatuh tempo {jatuh_tempo}.\nMohon konfirmasi jadwal pembayaran hari ini supaya bisa kami bantu.\n{rekening}\nAbaikan pesan ini jika sudah membayar. Terima kasih.',
    {'nama': 'nama customer', 'keterangan': 'nomor pesanan', 'sisa': 'sisa tagihan', 'telat': 'jumlah hari telat', 'jatuh_tempo': 'tanggal jatuh tempo', 'rekening': 'rekening tujuan'},
  ),
  TemplateChat(
    'ingat_piutang',
    'Ingatkan semua tagihan customer',
    'Halo Kak {nama}, kami ingatkan tagihan Indopack:\n{rincian}\nTotal {total}.\n{rekening}\nTerima kasih.',
    {'nama': 'nama customer', 'rincian': 'daftar tagihan', 'total': 'total tagihan', 'rekening': 'rekening tujuan'},
  ),
  TemplateChat(
    'invoice',
    'Kirim invoice',
    'Halo Kak {nama}, berikut invoice {nomor}:\n{barang}\nTotal {total}, sudah dibayar {dibayar}, sisa {sisa}.\n{rekening}\nTerima kasih.',
    {'nama': 'nama customer', 'nomor': 'nomor invoice', 'barang': 'daftar barang', 'total': 'total', 'dibayar': 'sudah dibayar', 'sisa': 'sisa tagihan', 'rekening': 'rekening tujuan'},
  ),
  TemplateChat(
    'tagihan_lain',
    'Tagihan lain',
    'Halo {nama}, berikut tagihan Indopack:\n{rincian}\nTotal {total}{pembayaran}.\n{rekening}\nTerima kasih.',
    {'nama': 'nama penerima', 'rincian': 'daftar rincian', 'total': 'total', 'pembayaran': 'sudah dibayar dan sisa', 'rekening': 'rekening tujuan'},
  ),
  TemplateChat(
    'siap_kirim',
    'Pesanan siap kirim',
    'Halo Kak {nama}, pesanan {barang} ({nomor}) sudah selesai diproduksi dan siap dikirim.\nAlamat kirim: {alamat}. Mohon konfirmasi bila ada perubahan.\nSisa tagihan {sisa}.\n{rekening}\nTerima kasih.',
    {'nama': 'nama customer', 'barang': 'daftar barang', 'nomor': 'nomor invoice', 'alamat': 'alamat kirim', 'sisa': 'sisa tagihan', 'rekening': 'rekening tujuan'},
  ),
  TemplateChat(
    'dikirim',
    'Pesanan dikirim',
    'Halo Kak {nama}, pesanan {nomor} sudah dikirim{kurir}.\nSisa tagihan {sisa} mohon ditransfer setelah barang diterima.\n{rekening}\nMohon kirim foto saat barang sudah diterima ya. Terima kasih.',
    {'nama': 'nama customer', 'nomor': 'nomor invoice', 'kurir': 'nama kurir', 'sisa': 'sisa tagihan', 'rekening': 'rekening tujuan'},
  ),
  TemplateChat(
    'resi',
    'Kirim resi',
    'Halo {nama}, pesanan {nomor} sudah dikirim via {ekspedisi}.\nNo. resi: {resi}\n{catatan_ongkir}\nTerima kasih - {perusahaan}',
    {'nama': 'nama penerima', 'nomor': 'nomor invoice', 'ekspedisi': 'ekspedisi dan layanan', 'resi': 'nomor resi', 'catatan_ongkir': 'catatan ongkir bayar di tujuan', 'perusahaan': 'nama perusahaan'},
  ),
  TemplateChat(
    'terima_kasih',
    'Terima kasih (lunas)',
    'Halo Kak {nama}, pembayaran pesanan {nomor} sudah kami terima lunas. Terima kasih atas kepercayaannya, ditunggu pesanan berikutnya.',
    {'nama': 'nama customer', 'nomor': 'nomor invoice'},
  ),
  TemplateChat(
    'penyesuaian_harga',
    'Penyesuaian harga',
    'Halo Kak {nama}, karena kenaikan harga bahan, mulai pesanan berikutnya harga kami menjadi:\n{rincian}\nTerima kasih atas pengertiannya.',
    {'nama': 'nama customer', 'rincian': 'daftar harga baru'},
  ),
  TemplateChat(
    'po',
    'PO ke supplier',
    'Halo {nama}, kami pesan ({nomor}):\n{rincian}\nTotal {total}.\nMohon dikirim {tanggal}.\nTerima kasih. — Indopack Lestari',
    {'nama': 'nama supplier', 'nomor': 'nomor PO', 'rincian': 'daftar barang dan harga', 'total': 'total PO', 'tanggal': 'tanggal kirim'},
  ),
];

/// Mengisi kolom {nama}. Nilai null berarti datanya tidak ada: seluruh baris yang memakai kolom itu dibuang.
String isiTemplate(String template, Map<String, String?> nilai) {
  final kolom = RegExp(r'\{([a-z_]+)\}');
  final baris = <String>[];
  for (final b in template.split('\n')) {
    final kosong = kolom.allMatches(b).any((m) => nilai.containsKey(m[1]) && nilai[m[1]] == null);
    if (!kosong) baris.add(b.replaceAllMapped(kolom, (m) => nilai[m[1]] ?? m[0]!));
  }
  return baris.join('\n');
}

Map<String, String> bacaTemplateChat(String? isi) {
  if ((isi ?? '').isEmpty) return const {};
  try {
    return (jsonDecode(isi!) as Map).map((k, v) => MapEntry(k.toString(), v.toString()));
  } on FormatException {
    return const {};
  }
}

/// Teks chat siap kirim: pakai yang disimpan, atau teks bawaan kalau belum pernah diubah.
String teksChat(String id, Map<String, String?> nilai, [Map<String, String> tersimpan = const {}]) =>
    isiTemplate(tersimpan[id] ?? daftarTemplateChat.firstWhere((t) => t.id == id).bawaan, nilai);

extension TemplateChatRepo on IndopackRepository {
  Map<String, String> get templateChatTersimpan => bacaTemplateChat(db.store.companyProfile?.templateChat);

  String chat(String id, Map<String, String?> nilai) => teksChat(id, nilai, templateChatTersimpan);

  /// Teks kosong mengembalikan template ke bawaan.
  Future<void> simpanTemplateChat(String id, String teks) async {
    final m = Map<String, String>.of(templateChatTersimpan);
    if (teks.trim().isEmpty) {
      m.remove(id);
    } else {
      m[id] = teks.trim();
    }
    final p = db.store.companyProfile ?? const CompanyProfileEntity();
    await saveCompanyProfile(p.copyWith(templateChat: m.isEmpty ? '' : jsonEncode(m), updatedAt: DateTime.now().millisecondsSinceEpoch));
  }
}
