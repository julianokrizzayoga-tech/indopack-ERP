// Papan Produksi (Fase 12, seperti daftar Manufacturing Order Odoo): semua tugas dalam satu daftar,
// difilter per status. Status mengikuti kejadian di app (Mulai, Selesai, surat jalan, lunas), tidak diisi manual.
import 'package:flutter/material.dart';

import '../../core/akuntansi.dart' show normalTanggal;
import '../../core/entities.dart';
import '../app.dart';
import '../data.dart';
import '../format.dart';
import '../kit.dart';
import '../nav.dart';
import '../widgets.dart';

enum TahapTugas {
  stokKurang('Stok kurang', Soft.amber),
  antre('Antre', Soft.sky),
  dikerjakan('Dikerjakan', Soft.red),
  terkendala('Terkendala', Soft.red),
  siapKirim('Selesai produksi', Soft.ok),
  dikirimSebagian('Dikirim sebagian', Soft.amber),
  dikirim('Dikirim', Soft.ok),
  diterima('Diterima', Soft.ok),
  selesai('Selesai', Soft.gray);

  const TahapTugas(this.label, this.soft);
  final String label;
  final Soft soft;

  bool get aktif => index <= TahapTugas.terkendala.index;
}

InvoiceEntity? _invoice(ProductionTaskEntity t) {
  final ref = gk.db.taskInvoiceRefs.where((r) => r.taskId == t.id).firstOrNull;
  return ref == null ? null : gk.db.store.invoices[ref.invoiceId];
}

/// Status satu tugas dari datanya: produksi (status tugas) lalu pengiriman (tahap pesanan).
/// [kurang] = hasil pembagian stok (kekuranganStokTugas).
TahapTugas tahapTugas(ProductionTaskEntity t, [Map<String, int> kurang = const {}]) {
  final st = t.status.toLowerCase();
  if (t.status == 'Terkendala') return TahapTugas.terkendala;
  if (st == 'selesai') {
    final inv = _invoice(t);
    if (inv == null) return TahapTugas.selesai; // tugas stok, tanpa pesanan
    if (inv.tanggalKirim == null && gk.repo.kirimanSebagian(inv.id).isNotEmpty) return TahapTugas.dikirimSebagian;
    return switch (tahapInvoice(inv)) {
      Tahap.lunas => TahapTugas.selesai,
      // Diterima customer (konfirmasi terima di surat jalan), belum lunas.
      Tahap.dikirim => inv.deliveryReceivedDate != null ? TahapTugas.diterima : TahapTugas.dikirim,
      _ => TahapTugas.siapKirim,
    };
  }
  if (st == 'proses') return TahapTugas.dikerjakan;
  return kurang.containsKey(t.id) ? TahapTugas.stokKurang : TahapTugas.antre;
}

class PapanProduksiScreen extends StatefulWidget {
  const PapanProduksiScreen({super.key});

  @override
  State<PapanProduksiScreen> createState() => _PapanProduksiScreenState();
}

class _PapanProduksiScreenState extends State<PapanProduksiScreen> {
  TahapTugas? _f; // null = semua yang masih aktif
  String _q = '';
  // Filter tanggal riwayat (owner 2026-11-09): tanggal selesai produksi, atau tanggal dibuat kalau belum selesai.
  DateTimeRange? _rentang;
  String _label = 'Semua tanggal';

  bool _diRentang(ProductionTaskEntity t) {
    final r = _rentang;
    if (r == null) return true;
    final ms = t.selesaiTimestamp ?? t.createdAt;
    if (ms <= 0) return false;
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return !d.isBefore(r.start) && d.isBefore(DateTime(r.end.year, r.end.month, r.end.day + 1));
  }

  Future<void> _pilihPeriode(String label) async {
    final n = DateTime.now(), hari = DateTime(n.year, n.month, n.day);
    final r = switch (label) {
      '7 hari' => DateTimeRange(start: hari.subtract(const Duration(days: 6)), end: hari),
      'Bulan ini' => DateTimeRange(start: DateTime(n.year, n.month), end: hari),
      'Bulan lalu' => DateTimeRange(start: DateTime(n.year, n.month - 1), end: DateTime(n.year, n.month, 0)),
      'Pilih tanggal' => await showDateRangePicker(context: context, firstDate: DateTime(2024), lastDate: hari.add(const Duration(days: 365)), initialDateRange: _rentang),
      _ => null,
    };
    if (label == 'Pilih tanggal' && r == null) return;
    setState(() {
      _rentang = r;
      _label = r == null ? 'Semua tanggal' : (label == 'Pilih tanggal' ? '${tglPendek(r.start)} – ${tglPendek(r.end)}' : label);
    });
  }

  String _jamTgl(DateTime d) => '${tglPendek(d)} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final repo = gk.repo, profil = gk.db.store.companyProfile;
        final jadwal = repo.susunJadwal(repo.getActiveProductionTasks(), profil);
        final urutan = {for (final (i, j) in jadwal.tugas.indexed) j.task.id: i};
        final kurang = repo.kekuranganStokTugas([for (final j in jadwal.tugas) j.task]);
        final semua = [
          for (final t in gk.db.store.productionTasks.values)
            if (!t.status.toLowerCase().contains('batal') && _diRentang(t)) (t, tahapTugas(t, kurang)),
        ];
        final jumlah = {for (final s in TahapTugas.values) s: semua.where((x) => x.$2 == s).length};
        final q = _q.trim().toLowerCase();
        final isi = semua.where((x) {
          if (_f == null ? !x.$2.aktif : x.$2 != _f) return false;
          if (q.isEmpty) return true;
          final inv = _invoice(x.$1);
          return '${x.$1.nomorTask} ${x.$1.namaBarang} ${inv == null ? '' : '${inv.nomorInvoice} ${namaCustomer(inv.customerId)}'}'.toLowerCase().contains(q);
        }).toList()
          ..sort((a, b) => a.$2.aktif
              ? (urutan[a.$1.id] ?? 9999).compareTo(urutan[b.$1.id] ?? 9999)
              : (b.$1.selesaiTimestamp ?? 0).compareTo(a.$1.selesaiTimestamp ?? 0));
        return GkPage(
          title: 'Papan produksi',
          subtitle: '${semua.where((x) => x.$2.aktif).length} tugas aktif',
          back: true,
          children: [
            FilterChips<TahapTugas?>(
              items: [
                (null, 'Aktif', semua.where((x) => x.$2.aktif).length),
                for (final s in TahapTugas.values) (s, s.label, jumlah[s]),
              ],
              value: _f,
              onChanged: (v) => setState(() => _f = v),
            ),
            gap10,
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final p in const ['Semua tanggal', '7 hari', 'Bulan ini', 'Bulan lalu', 'Pilih tanggal'])
                ChoiceTag(p == 'Pilih tanggal' && _rentang != null && !const ['7 hari', 'Bulan ini', 'Bulan lalu'].contains(_label) ? _label : p,
                    kecil: true, selected: _label == p || (p == 'Pilih tanggal' && !const ['Semua tanggal', '7 hari', 'Bulan ini', 'Bulan lalu'].contains(_label)), onTap: () => _pilihPeriode(p)),
            ]),
            gap10,
            GkField(label: 'Cari customer, barang, no. tugas/invoice', onChanged: (v) => setState(() => _q = v), white: true, icon: Icons.search_rounded),
            gap10,
            if (isi.isEmpty)
              GkCard(child: Text('Tidak ada tugas di status ini.', style: tMuted))
            else
              GkList(children: [
                for (final (t, s) in isi.take(150))
                  () {
                    final inv = _invoice(t);
                    final rencana = jadwal.untuk(t.id)?.rencana;
                    final selesaiRencana = rencana?.selesaiPada;
                    final dl = DateTime.tryParse(normalTanggal(t.deadlineTanggal));
                    final ket = s.aktif
                        ? [
                            if (dl != null) 'deadline ${tglPendek(dl)} ${t.deadlineJam}',
                            if (selesaiRencana != null) 'perkiraan ${_jamTgl(selesaiRencana)}${rencana!.telat ? (jadwal.aturan.hariKirim > 0 ? ' (lewat batas produksi, ${jadwal.aturan.hariKirim} hari kerja sebelum deadline untuk kirim)' : ' (lewat deadline)') : ''}',
                            if (kurang[t.id] != null) 'stok cup kurang ${angka(kurang[t.id]!)} pcs',
                            if (s == TahapTugas.terkendala && (t.alasanKendala ?? '').isNotEmpty) t.alasanKendala!,
                          ].join(' · ')
                        : t.selesaiTimestamp == null
                            ? ''
                            : 'selesai ${_jamTgl(DateTime.fromMillisecondsSinceEpoch(t.selesaiTimestamp!))}';
                    final asal = switch (t.sumber) {
                      'STOK_CUSTOMER' => 'stok ${t.customerId == null ? 'customer' : namaCustomer(t.customerId!)}',
                      'SAMPEL' => 'sampel',
                      _ => 'stok',
                    };
                    // Sudah dikirim/diterima tapi belum lunas: sisa tagihan & jatuh tempo (tempo / pembayaran 1-3).
                    final tagih = inv != null && (s == TahapTugas.dikirim || s == TahapTugas.diterima) && inv.remainingAmount > 0.5
                        ? '\nsisa tagihan ${rp(inv.remainingAmount)}${inv.dueDate == null ? '' : ' · jatuh tempo ${tglPendek(DateTime.fromMillisecondsSinceEpoch(inv.dueDate!))}'}'
                        : '';
                    return GkTile(
                      title: inv == null ? '${t.namaBarang} · $asal' : namaCustomer(inv.customerId),
                      sub: '${t.namaBarang} × ${angka(t.qtyTarget)} · ${t.nomorTask}${ket.isEmpty ? '' : '\n$ket'}$tagih',
                      trailing: Pill(rencana?.telat == true && s.aktif ? 'Telat' : s.label, soft: rencana?.telat == true && s.aktif ? Soft.red : s.soft),
                      onTap: () => bukaRute(context, 'tugas:${t.id}'),
                    );
                  }(),
              ]),
            if (isi.length > 150) Padding(padding: EdgeInsets.only(top: 8), child: Text('Menampilkan 150 teratas. Persempit dengan tanggal atau pencarian.', style: tSmall)),
          ],
        );
      });
}
