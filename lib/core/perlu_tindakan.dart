// Daftar tindakan prioritas kerja harian (pagi, siang, sore).
import 'akuntansi.dart' show normalTanggal;
import 'catat_galat.dart';
import 'helpers.dart' show Formatters;
import 'indopack_repository.dart';
import 'jadwal_produksi.dart';
import 'menunggu_barang.dart';
import 'opname.dart';
import 'opname_berkala.dart';
import 'status_jurnal.dart';
import 'tindak_lanjut.dart';

extension PerluTindakanExtension on IndopackRepository {
  String _tambahHari(String tanggal, int days) {
    try {
      final dt = LocalDate.parse(normalTanggal(tanggal)).plusDays(days);
      return dt.toString();
    } catch (e) {
      catatGalat('hitung jatuh tempo "$tanggal"', e);
      return tanggal;
    }
  }

  Future<List<Tindakan>> perluTindakan([String? hariIni]) async {
    final tgl = hariIni ?? Formatters.getCurrentDateStr();
    final hasil = <Tindakan>[];
    void tambah(int jumlah, String judul, String keterangan, String rute) {
      if (jumlah > 0) {
        hasil.add(Tindakan(
          judul: judul,
          keterangan: keterangan,
          jumlah: jumlah,
          rute: rute,
        ));
      }
    }

    final approval = db.store.invoices.values
            .where((i) => i.statusApproval == 'Menunggu Persetujuan')
            .length +
        db.store.cashflowTransactions.values
            .where((t) =>
                t.statusApproval == 'Menunggu Persetujuan' ||
                t.statusApproval == 'PENDING')
            .length;
    tambah(
      approval,
      'Menunggu persetujuan Owner',
      'Invoice margin/MOQ & transaksi kas yang perlu di-ACC',
      'approvals',
    );

    final aktif = db.store.invoices.values
        .where((i) =>
            i.statusApproval == 'Disetujui' &&
            i.statusPesanan.toLowerCase() != 'batal')
        .toList();
    final menungguDp = aktif.where((inv) {
      return !const {'Lunas', 'Siap Kirim', 'Dikirim', 'Selesai'}
              .contains(inv.statusPesanan) &&
          !db.taskInvoiceRefs.any((r) => r.invoiceId == inv.id) &&
          !db.store.payments.values.any((p) => p.invoiceId == inv.id) &&
          !inv.produksiTanpaDp &&
          db.store.customers[inv.customerId]?.bolehTanpaDp != true;
    }).length;
    tambah(
      menungguDp,
      'Pesanan menunggu DP',
      'Produksi belum jalan sampai DP dicatat',
      'invoices',
    );

    final jt = await ringkasanJatuhTempo(tgl);
    tambah(
      jt.piutangJumlah,
      'Piutang lewat jatuh tempo',
      'Total ${Formatters.formatRupiah(jt.piutangTotal)} — lihat umur piutang & tagih via WA',
      'umur_piutang',
    );
    tambah(
      jt.hutangJumlah,
      'Utang jatuh tempo ≤ 2 hari',
      'Total ${Formatters.formatRupiah(jt.hutangTotal)}',
      'hutang_piutang',
    );

    final fakturBelumDatang = db.store.hutangPiutangs.values
        .where((h) =>
            h.tipe == 'HUTANG' &&
            h.status == 'Belum Lunas' &&
            h.statusFaktur == 'MENUNGGU')
        .length;
    tambah(
      fakturBelumDatang,
      'Faktur supplier belum datang',
      'Barang sudah diterima, lengkapi nomor & tanggal faktur',
      'hutang_piutang',
    );

    tambah(
      kemasanBelumDitimbang().length,
      'Kemasan belum ditimbang',
      'Timbang 1 dus penuh per kemasan supaya label sama dengan timbangan ekspedisi',
      'kelengkapan_barang',
    );

    tambah(
      {for (final l in kelengkapanBarang().values) ...l.map((p) => p.kodeBarang)}.length,
      'Data barang belum lengkap',
      'Lengkapi supaya HPP, saran restock, dan web akurat',
      'kelengkapan_barang',
    );

    tambah(
      (await penyesuaianHarga()).length,
      'Harga customer di bawah target margin',
      'HPP naik; pakai harga saran & kirim penawaran lewat WA',
      'penyesuaian_harga',
    );

    tambah(
      (await cocokPembelian()).length,
      'Pembelian tidak cocok',
      'Jumlah, harga, atau faktur supplier beda dengan PO',
      'cocok_pembelian',
    );

    final produksiTelat = db.store.productionTasks.values
        .where((t) =>
            t.status.toLowerCase() != 'selesai' &&
            normalTanggal(t.deadlineTanggal).compareTo(tgl) <= 0)
        .length;
    tambah(
      produksiTelat,
      'Produksi deadline hari ini / lewat',
      'Task sablon yang belum selesai',
      'production',
    );

    tambah(
      aktif.where((i) => i.statusPesanan == 'Siap Kirim').length,
      'Pesanan siap kirim',
      'Buat surat jalan & atur pengiriman',
      'surat_jalan',
    );

    final tanpaAcc = aktif.where((inv) {
      if (inv.accOwner) return false;
      final items = db.store.invoiceItems.values
          .where((i) => i.invoiceId == inv.id)
          .toList();
      return perluAccOwner(inv, items);
    }).length;
    tambah(
      tanpaAcc,
      'Disetujui tanpa ACC Owner',
      'Margin, MOQ, atau diskon butuh ACC tapi tidak ada persetujuan Owner',
      'invoices',
    );

    final dayNum = int.tryParse(tgl.substring(tgl.length - 2)) ?? 0;
    if (dayNum >= 25) {
      final bulanIni = tgl.substring(0, 7);
      final sudahOpname = db.activityLogs.any((l) =>
              l.tipe == 'OPNAME_SESI' &&
              normalTanggal(l.tanggal).startsWith(bulanIni)) ||
          db.stockMovements.any((m) =>
              m.tipe == 'OPNAME' &&
              normalTanggal(m.tanggal).startsWith(bulanIni));
      tambah(
        sudahOpname ? 0 : 1,
        'Stok opname bulan ini',
        'Hitung stok fisik sebelum tutup buku akhir bulan',
        'stock',
      );
    }

    tambah(
      db.store.suratJalans.values.where((s) => (s.ongkir ?? 0) > 0 && (s.kasOngkirId ?? '').isEmpty).length,
      'Ongkir ekspedisi belum dicatat',
      'Catat bayar ongkir ke kas (atau tandai ditanggung customer) di surat jalan',
      'surat_jalan',
    );

    final batasKirim = _tambahHari(tgl, -7);
    tambah(
      aktif
          .where((i) =>
              i.tanggalKirim == null &&
              normalTanggal(i.tanggal).compareTo(batasKirim) <= 0)
          .length,
      'Pesanan belum dikirim > 7 hari',
      'Stok masih dipesan; isi kurir di surat jalan supaya stok keluar',
      'surat_jalan',
    );

    final seminggu = normalTanggal(_tambahHari(tgl, 7));
    tambah(
      db.store.penawaranSuppliers.values.where((p) => p.berlakuSampai.compareTo(normalTanggal(tgl)) >= 0 && p.berlakuSampai.compareTo(seminggu) <= 0).length,
      'Penawaran supplier segera habis',
      'Minta penawaran baru supaya harga PO tetap terbaru',
      'suppliers',
    );

    tambah(
      bebanRutinBelumDicatat(tgl).length,
      'Beban rutin bulan ini',
      'Gaji, sewa, listrik yang belum dicatat ke kas',
      'beban_rutin',
    );

    tambah(
      (await saranRestock(denganSupplier: false)).length,
      'Barang perlu restock',
      'Stok + PO berjalan di bawah stok minimal',
      'stock/restock',
    );

    final followUp = db.store.prospeks.values
        .where((p) =>
            p.tahap != 'Deal' &&
            p.tahap != 'Batal' &&
            p.followUp != null &&
            p.followUp!.compareTo(tgl) <= 0)
        .length;
    tambah(
      db.store.invoices.values
          .where((i) => i.statusApproval == 'Disetujui' && i.tanggalKirim == null && i.statusPesanan.toLowerCase() != 'batal' && kurangStokPolos(i).isNotEmpty)
          .length,
      'Pesanan menunggu stok polos',
      'Cup/tutup polos kurang untuk dikirim, restock dulu',
      'stock/restock',
    );
    tambah(
      jadwalOpnameHariIni().length,
      'Barang jatuh tempo opname',
      'Barang laris tiap $hariOpnameLaris hari, lainnya tiap $hariOpnameBiasa hari',
      'opname',
    );
    tambah(
      permintaanOpnameMenunggu.length,
      'Selisih opname menunggu ACC',
      'Selisih stok besar yang perlu diputuskan Owner',
      'approvals',
    );
    tambah(
      antreanTagih(tgl).length,
      'Tagihan perlu diingatkan',
      'Penagihan bertingkat: kirim pengingat ke customer',
      'tindak_lanjut',
    );
    tambah(
      tugasJatuhTempo(tgl),
      'Tugas tindak lanjut',
      'Tenggatnya hari ini atau sudah lewat',
      'tindak_lanjut',
    );
    tambah(
      followUp,
      'Follow-up prospek',
      'Calon customer yang dijadwalkan dihubungi hari ini / terlewat',
      'prospek',
    );
    final aj = aturanJadwal(db.store.companyProfile);
    final tunggu = tugasMenungguBarang(urutkanAntrean(getActiveProductionTasks(), aj), aj);
    final tanpaPo = tunggu.values.where((d) => d == null).length;
    tambah(
      tunggu.length,
      'Cup kurang untuk produksi',
      '${tanpaPo > 0 ? '$tanpaPo belum ada PO. ' : ''}Tugas menunggu barang datang; buat PO dari Saran Restock.',
      'stock/restock',
    );
    final sj = statusJurnal();
    tambah(
      sj.hariTertinggal >= 1 ? 1 : 0,
      'Laporan keuangan tertinggal',
      'Jurnal baru sampai ${sj.jurnalSampai ?? 'belum ada'}, transaksi sampai ${sj.transaksiSampai}. Buka app di HP pembukuan.',
      'laporan',
    );
    // Pagi → siang → sore; urutan prioritas dalam satu waktu tetap.
    return [for (final w in [0, 1, 2]) ...hasil.where((t) => t.waktu == w)];
  }
}
