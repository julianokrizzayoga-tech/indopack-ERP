// Port persis PenawaranHarga.kt: penawaran harga dari Draft (Quotation ala Odoo) dan teks WA penagihan.
// Tidak mengubah stok, kas, atau status apa pun.
import 'helpers.dart' show Formatters;
import 'indopack_repository.dart' show InvoiceWithDetails;

class PenawaranHarga {
  static const berlakuHari = 7;

  static String buildPesan(InvoiceWithDetails d, String berlakuSampai) {
    final inv = d.invoice;
    final sb = StringBuffer()..writeln('*PENAWARAN HARGA - INDOPACK LESTARI*');
    final c = d.customer;
    if (c != null) sb.writeln('Kepada: ${c.namaCustomer}${(c.namaBisnis ?? '').trim().isNotEmpty ? ' (${c.namaBisnis})' : ''}');
    sb
      ..writeln('Ref: ${inv.nomorInvoice}')
      ..writeln('--------------------------------');

    bool tutup(String t) => t.toUpperCase() == 'TUTUP';
    // Tutup yang dipasang ke cup ditampilkan di bawah cup-nya
    final lidPasangan = d.items.where((i) => !tutup(i.itemType)).map((i) => i.pairedKodeBarang).whereType<String>().toSet();
    var no = 0;
    for (final itm in d.items) {
      if (tutup(itm.itemType) && lidPasangan.contains(itm.kodeBarang)) continue;
      no++;
      sb
        ..writeln('$no. ${itm.namaBarang}')
        ..writeln('   ${Formatters.formatNumber(itm.qty)} pcs x ${Formatters.formatRupiah(itm.hargaSatuan)} = ${Formatters.formatRupiah(itm.subtotal)}');
      if ((itm.printSablon ?? '').trim().isNotEmpty && itm.printSablon != 'Polos') {
        final warna = [itm.warnaSablon, itm.warnaSablon2].whereType<String>().where((w) => w.trim().isNotEmpty && w != '-').join(' + ');
        sb.writeln('   Sablon: ${itm.printSablon}${warna.isNotEmpty ? ' ($warna)' : ''}');
      }
      final lid = d.items.where((l) => l.kodeBarang == itm.pairedKodeBarang && tutup(l.itemType)).firstOrNull;
      if (lid != null) {
        sb.writeln('   + Tutup ${lid.namaBarang}: ${Formatters.formatNumber(lid.qty)} pcs x ${Formatters.formatRupiah(lid.hargaSatuan)} = ${Formatters.formatRupiah(lid.subtotal)}');
      }
    }

    sb.writeln('--------------------------------');
    if (inv.diskonNominal > 0) {
      sb
        ..writeln('Subtotal: ${Formatters.formatRupiah(inv.subtotal)}')
        ..writeln('Diskon: -${Formatters.formatRupiah(inv.diskonNominal)}');
    }
    sb.writeln('*Total: ${Formatters.formatRupiah(inv.totalAkhir)}*');
    if (inv.downPayment > 0) sb.writeln('DP: ${Formatters.formatRupiah(inv.downPayment)}');
    if ((inv.deadlineTanggal ?? '').trim().isNotEmpty) sb.writeln('Estimasi kirim: ${inv.deadlineTanggal}');

    final catatan = (inv.catatan ?? '').split('\n').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    if (catatan.isNotEmpty) {
      sb
        ..writeln('--------------------------------')
        ..writeln('Catatan:');
      for (var i = 0; i < catatan.length; i++) {
        sb.writeln('${i + 1}. ${catatan[i]}');
      }
    }
    sb
      ..writeln('--------------------------------')
      ..writeln('Penawaran berlaku sampai $berlakuSampai.')
      ..write('Balas *OKE* untuk lanjut produksi. Terima kasih.');
    return sb.toString();
  }

  /// Nomor HP Indonesia -> format wa.me (62...). Kosong kalau tidak ada nomor.
  static String normalisasiNomor(String? phone) {
    final digit = (phone ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    if (digit.startsWith('0')) return '62${digit.substring(1)}';
    if (digit.startsWith('8')) return '62$digit';
    return digit;
  }
}

/// Teks WA penagihan: pengingat satu tagihan & rekap semua tagihan customer. Tujuan transfer = rekening Utama.
class PengingatTagihan {
  static String? _tujuanTransfer(RekeningWa? rek) =>
      rek == null ? null : 'Pembayaran bisa ditransfer ke ${rek.bank} ${rek.nomor}${rek.atasNama.trim().isNotEmpty ? ' a.n. ${rek.atasNama}' : ''}.';

  /// [jatuhTempo] & [hariIni] format yyyy-MM-dd.
  static String pesanPengingat(String pihak, String keterangan, double sisa, String? jatuhTempo, String hariIni, RekeningWa? rekening) {
    final sb = StringBuffer('Halo $pihak, kami dari Indopack Lestari ingin mengingatkan tagihan $keterangan sebesar *${Formatters.formatRupiah(sisa)}*');
    if (jatuhTempo == null || jatuhTempo.trim().isEmpty) {
      sb.write('.');
    } else if (jatuhTempo.compareTo(hariIni) < 0) {
      sb.write(', sudah melewati jatuh tempo $jatuhTempo.');
    } else {
      sb.write(', jatuh tempo $jatuhTempo.');
    }
    final t = _tujuanTransfer(rekening);
    if (t != null) sb.write('\n$t');
    sb.write('\nAbaikan pesan ini jika sudah membayar. Terima kasih.');
    return sb.toString();
  }

  /// Teks per tingkat penagihan: 0-1 pengingat biasa, 2 lebih tegas, 3 minta kepastian hari ini.
  static String pesanTingkat(int tingkat, String pihak, String keterangan, double sisa, String jatuhTempo, int telatHari, String hariIni, RekeningWa? rekening) {
    if (tingkat <= 1) return pesanPengingat(pihak, keterangan, sisa, jatuhTempo, hariIni, rekening);
    final t = _tujuanTransfer(rekening);
    final minta = tingkat == 2
        ? 'Mohon segera diselesaikan, atau kabari kami jadwal pembayarannya.'
        : 'Mohon konfirmasi jadwal pembayaran hari ini supaya bisa kami bantu.';
    return 'Halo $pihak, tagihan $keterangan sebesar *${Formatters.formatRupiah(sisa)}* sudah lewat $telatHari hari dari jatuh tempo $jatuhTempo.\n'
        '$minta${t == null ? '' : '\n$t'}\nAbaikan pesan ini jika sudah membayar. Terima kasih.';
  }

  /// [tagihan] = (nomor invoice, tanggal, sisa).
  static String pesanRekap(String namaCustomer, List<(String, String, double)> tagihan, RekeningWa? rekening) {
    final sb = StringBuffer()
      ..writeln('*REKAP TAGIHAN - INDOPACK LESTARI*')
      ..writeln('Kepada: $namaCustomer')
      ..writeln('--------------------------------');
    for (var i = 0; i < tagihan.length; i++) {
      final (nomor, tanggal, sisa) = tagihan[i];
      sb.writeln('${i + 1}. $nomor ($tanggal): ${Formatters.formatRupiah(sisa)}');
    }
    sb
      ..writeln('--------------------------------')
      ..writeln('*Total belum dibayar: ${Formatters.formatRupiah(tagihan.fold(0.0, (a, t) => a + t.$3))}*');
    final t = _tujuanTransfer(rekening);
    if (t != null) sb.writeln(t);
    sb.write('Terima kasih.');
    return sb.toString();
  }
}

class RekeningWa {
  const RekeningWa(this.bank, this.nomor, this.atasNama);
  final String bank, nomor, atasNama;
}
