// Port persis PenawaranHarga.kt: penawaran harga dari Draft (Quotation ala Odoo) dan teks WA penagihan.
// Tidak mengubah stok, kas, atau status apa pun.
import 'helpers.dart' show Formatters;
import 'indopack_repository.dart' show InvoiceWithDetails;
import 'template_chat.dart' show teksChat;

class PenawaranHarga {
  static const berlakuHari = 7;

  static String buildPesan(InvoiceWithDetails d, String berlakuSampai, [Map<String, String> tersimpan = const {}]) {
    final inv = d.invoice;
    final c = d.customer;
    bool tutup(String t) => t.toUpperCase() == 'TUTUP';
    // Tutup yang dipasang ke cup ditampilkan di bawah cup-nya (sekali per baris tutup).
    final sudahTampil = <String>{};
    final rincian = <String>[];
    var no = 0;
    for (final itm in d.items) {
      if (tutup(itm.itemType)) continue;
      sudahTampil.add(itm.id);
      no++;
      rincian
        ..add('$no. ${itm.namaBarang}')
        ..add('   ${Formatters.formatNumber(itm.qty)} pcs x ${Formatters.formatRupiah(itm.hargaSatuan)} = ${Formatters.formatRupiah(itm.subtotal)}');
      if ((itm.printSablon ?? '').trim().isNotEmpty && itm.printSablon != 'Polos') {
        final warna = [itm.warnaSablon, itm.warnaSablon2].whereType<String>().where((w) => w.trim().isNotEmpty && w != '-').join(' + ');
        rincian.add('   Sablon: ${itm.printSablon}${warna.isNotEmpty ? ' ($warna)' : ''}');
      }
      final lid = d.items.where((l) => !sudahTampil.contains(l.id) && l.kodeBarang == itm.pairedKodeBarang && tutup(l.itemType)).firstOrNull;
      if (lid != null) {
        sudahTampil.add(lid.id);
        rincian.add('   + Tutup ${lid.namaBarang}: ${Formatters.formatNumber(lid.qty)} pcs x ${Formatters.formatRupiah(lid.hargaSatuan)} = ${Formatters.formatRupiah(lid.subtotal)}');
      }
    }
    for (final itm in d.items) {
      if (sudahTampil.contains(itm.id)) continue;
      sudahTampil.add(itm.id);
      no++;
      rincian
        ..add('$no. ${itm.namaBarang}')
        ..add('   ${Formatters.formatNumber(itm.qty)} pcs x ${Formatters.formatRupiah(itm.hargaSatuan)} = ${Formatters.formatRupiah(itm.subtotal)}');
    }
    final diskonNom = inv.diskonNominal > 0
        ? inv.diskonNominal
        : (inv.diskonPersen > 0 ? (inv.subtotal * inv.diskonPersen / 100).roundToDouble() : 0.0);
    final diskonLabel = inv.diskonPersen > 0
        ? 'Diskon (${inv.diskonPersen == inv.diskonPersen.roundToDouble() ? inv.diskonPersen.toInt() : inv.diskonPersen}%)'
        : 'Diskon';
    final ppnStr = inv.ppnPersen == inv.ppnPersen.roundToDouble() ? '${inv.ppnPersen.toInt()}' : '${inv.ppnPersen}';
    final ringkasan = [
      if (diskonNom > 0 || inv.ppnPersen > 0) 'Subtotal: ${Formatters.formatRupiah(inv.subtotal)}',
      if (diskonNom > 0) '$diskonLabel: -${Formatters.formatRupiah(diskonNom)}',
      if (inv.ppnPersen > 0) ...[
        'DPP: ${Formatters.formatRupiah(inv.dpp)}',
        'PPN ($ppnStr%${inv.ppnTermasuk ? ' termasuk' : ''}): ${Formatters.formatRupiah(inv.ppnNominal)}',
      ],
      '*Total: ${Formatters.formatRupiah(inv.totalAkhir)}*',
      if (inv.downPayment > 0) 'DP: ${Formatters.formatRupiah(inv.downPayment)}',
      if ((inv.deadlineTanggal ?? '').trim().isNotEmpty) 'Estimasi kirim: ${inv.deadlineTanggal}',
    ];
    final catatan = (inv.catatan ?? '').split('\n').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    return teksChat(
        'penawaran',
        {
          'customer': c == null ? null : '${c.namaCustomer}${(c.namaBisnis ?? '').trim().isNotEmpty ? ' (${c.namaBisnis})' : ''}',
          'nomor': inv.nomorInvoice,
          'rincian': rincian.join('\n'),
          'ringkasan': ringkasan.join('\n'),
          'catatan': catatan.isEmpty ? null : ['--------------------------------', 'Catatan:', for (var i = 0; i < catatan.length; i++) '${i + 1}. ${catatan[i]}'].join('\n'),
          'berlaku': berlakuSampai,
        },
        tersimpan);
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
      (rek == null || rek.nomor.trim().isEmpty)
          ? null
          : 'Pembayaran bisa ditransfer ke ${rek.bank} ${rek.nomor}${rek.atasNama.trim().isNotEmpty ? ' a.n. ${rek.atasNama}' : ''}.';

  /// [jatuhTempo] & [hariIni] format yyyy-MM-dd.
  static String pesanPengingat(String pihak, String keterangan, double sisa, String? jatuhTempo, String hariIni, RekeningWa? rekening, [Map<String, String> tersimpan = const {}]) {
    final tempo = jatuhTempo == null || jatuhTempo.trim().isEmpty
        ? '.'
        : (jatuhTempo.compareTo(hariIni) < 0 ? ', sudah melewati jatuh tempo $jatuhTempo.' : ', jatuh tempo $jatuhTempo.');
    return teksChat('ingat_lunas', {'nama': pihak, 'keterangan': keterangan, 'sisa': Formatters.formatRupiah(sisa), 'tempo': tempo, 'rekening': _tujuanTransfer(rekening)}, tersimpan);
  }

  /// Teks per tingkat penagihan: 0-1 pengingat biasa, 2 lebih tegas, 3 minta kepastian hari ini.
  static String pesanTingkat(int tingkat, String pihak, String keterangan, double sisa, String jatuhTempo, int telatHari, String hariIni, RekeningWa? rekening, [Map<String, String> tersimpan = const {}]) {
    if (tingkat <= 1) return pesanPengingat(pihak, keterangan, sisa, jatuhTempo, hariIni, rekening, tersimpan);
    return teksChat(
        tingkat == 2 ? 'tagih_tegas' : 'tagih_kepastian',
        {'nama': pihak, 'keterangan': keterangan, 'sisa': Formatters.formatRupiah(sisa), 'telat': '$telatHari', 'jatuh_tempo': jatuhTempo, 'rekening': _tujuanTransfer(rekening)},
        tersimpan);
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
