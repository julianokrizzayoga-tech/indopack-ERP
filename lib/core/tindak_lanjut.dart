// Penagihan bertingkat (Odoo: Payment Follow-up) dan tugas tindak lanjut (Odoo: Activities).
// Modul sendiri supaya repository tidak bertambah besar. Riwayat tagih disimpan sebagai aktivitas selesai,
// jadi invoice tidak perlu kolom baru dan tiap tingkat hanya muncul sekali per invoice.
import 'akuntansi.dart' show normalTanggal;
import 'entities.dart';
import 'helpers.dart' show Formatters;
import 'indopack_repository.dart';

const jenisTugas = 'TUGAS', jenisTagih = 'TAGIH';
const refInvoice = 'invoice', refCustomer = 'customer';
const peranOwner = 'OWNER', peranAdmin = 'ADMIN', peranOperator = 'OPERATOR';

class AktivitasEntity {
  const AktivitasEntity({
    required this.id,
    required this.judul,
    required this.tenggat,
    this.jenis = jenisTugas,
    this.catatan,
    this.peran = peranAdmin,
    this.refTipe,
    this.refId,
    this.tingkat,
    this.selesai = false,
    this.selesaiPada,
    this.selesaiOleh,
    this.dibuatOleh,
    this.createdAt = 0,
  });

  final String id, judul, jenis, peran;

  /// yyyy-MM-dd.
  final String tenggat;
  final String? catatan, refTipe, refId, selesaiPada, selesaiOleh, dibuatOleh;

  /// Indeks [tingkatTagih], hanya untuk jenis TAGIH.
  final int? tingkat;
  final bool selesai;
  final int createdAt;

  AktivitasEntity selesaikan(String tanggal, String oleh) => AktivitasEntity(
        id: id,
        judul: judul,
        tenggat: tenggat,
        jenis: jenis,
        catatan: catatan,
        peran: peran,
        refTipe: refTipe,
        refId: refId,
        tingkat: tingkat,
        selesai: true,
        selesaiPada: tanggal,
        selesaiOleh: oleh,
        dibuatOleh: dibuatOleh,
        createdAt: createdAt,
      );

  Map<String, dynamic> toFirestoreMap() => {
        'judul': judul,
        'tenggat': tenggat,
        'jenis': jenis,
        'catatan': catatan,
        'peran': peran,
        'refTipe': refTipe,
        'refId': refId,
        'tingkat': tingkat,
        'selesai': selesai,
        'selesaiPada': selesaiPada,
        'selesaiOleh': selesaiOleh,
        'dibuatOleh': dibuatOleh,
        'createdAt': createdAt,
      };

  Map<String, Object?> toJson() => {'id': id, ...toFirestoreMap()};

  factory AktivitasEntity.fromFirestore(String id, Map<String, dynamic> d) => AktivitasEntity(
        id: id,
        judul: d['judul'] as String? ?? '',
        tenggat: d['tenggat'] as String? ?? '',
        jenis: d['jenis'] as String? ?? jenisTugas,
        catatan: d['catatan'] as String?,
        peran: d['peran'] as String? ?? peranAdmin,
        refTipe: d['refTipe'] as String?,
        refId: d['refId'] as String?,
        tingkat: (d['tingkat'] as num?)?.toInt(),
        selesai: d['selesai'] as bool? ?? false,
        selesaiPada: d['selesaiPada'] as String?,
        selesaiOleh: d['selesaiOleh'] as String?,
        dibuatOleh: d['dibuatOleh'] as String?,
        createdAt: (d['createdAt'] as num?)?.toInt() ?? 0,
      );
}

AktivitasEntity aktivitasFromJson(Map<String, dynamic> m) => AktivitasEntity.fromFirestore(m['id'] as String, m);

/// Tingkat penagihan: [hari] = hari setelah jatuh tempo (negatif = sebelum). Tingkat terakhir diputuskan Owner.
const tingkatTagih = <({String label, int hari, bool eskalasi})>[
  (label: 'Pengingat', hari: -1, eskalasi: false),
  (label: 'Lewat tempo', hari: 3, eskalasi: false),
  (label: 'Tagihan tegas', hari: 7, eskalasi: false),
  (label: 'Eskalasi Owner', hari: 14, eskalasi: true),
];

/// Tingkat tertinggi yang sudah waktunya; null bila belum. Yang terlewat tidak diulang satu per satu.
int? tingkatUntuk(int telatHari) {
  int? hasil;
  for (var i = 0; i < tingkatTagih.length; i++) {
    if (telatHari >= tingkatTagih[i].hari) hasil = i;
  }
  return hasil;
}

class ItemTagih {
  const ItemTagih({required this.invoice, required this.sisa, required this.jatuhTempo, required this.telatHari, required this.tingkat});
  final InvoiceEntity invoice;
  final double sisa;

  /// yyyy-MM-dd.
  final String jatuhTempo;

  /// Negatif = belum jatuh tempo.
  final int telatHari, tingkat;

  ({String label, int hari, bool eskalasi}) get info => tingkatTagih[tingkat];
}

String _iso(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime _hari(String? tanggal) {
  final d = DateTime.parse(normalTanggal(tanggal ?? Formatters.getCurrentDateStr()));
  return DateTime(d.year, d.month, d.day);
}

extension TindakLanjut on IndopackRepository {
  /// Tagihan yang perlu ditindak sekarang, paling telat dulu. Selaras dengan umur piutang: invoice disetujui
  /// yang sudah dikirim dan masih bersisa. Lunas = hilang sendiri; tingkat yang sudah dicatat tidak muncul lagi.
  List<ItemTagih> antreanTagih([String? hariIni]) {
    final hari = _hari(hariIni);
    final dibayar = <String, double>{};
    for (final p in db.store.payments.values) {
      dibayar[p.invoiceId] = (dibayar[p.invoiceId] ?? 0.0) + p.jumlah;
    }
    final hasil = <ItemTagih>[];
    for (final inv in db.store.invoices.values) {
      if (inv.statusApproval != 'Disetujui' || inv.tanggalKirim == null || inv.statusPesanan.toLowerCase() == 'batal') continue;
      final sisa = inv.totalAkhir - (dibayar[inv.id] ?? 0.0);
      if (sisa <= 0.5) continue;
      final tempo = inv.dueDate != null ? DateTime.fromMillisecondsSinceEpoch(inv.dueDate!) : _hari(inv.tanggalKirim);
      final jatuh = DateTime(tempo.year, tempo.month, tempo.day);
      final telat = hari.difference(jatuh).inDays;
      final tingkat = tingkatUntuk(telat);
      if (tingkat == null || db.store.aktivitas.containsKey(idTagih(inv.id, tingkat))) continue;
      hasil.add(ItemTagih(invoice: inv, sisa: sisa, jatuhTempo: _iso(jatuh), telatHari: telat, tingkat: tingkat));
    }
    return hasil..sort((a, b) => b.telatHari.compareTo(a.telatHari));
  }

  String idTagih(String invoiceId, int tingkat) => 'TAGIH-$invoiceId-$tingkat';

  /// Catat bahwa tagihan tingkat ini sudah dikirim/ditangani. Tingkat eskalasi hanya oleh Owner.
  Future<void> catatTagih(ItemTagih item, {required String oleh, required bool owner, String? catatan, String? hariIni}) async {
    if (item.info.eskalasi && !owner) throw StateError('Tingkat eskalasi ditangani Owner.');
    final tgl = _iso(_hari(hariIni));
    db.store.aktivitas[idTagih(item.invoice.id, item.tingkat)] = AktivitasEntity(
      id: idTagih(item.invoice.id, item.tingkat),
      jenis: jenisTagih,
      judul: '${item.info.label}: ${item.invoice.nomorInvoice}',
      tenggat: tgl,
      catatan: catatan,
      peran: item.info.eskalasi ? peranOwner : peranAdmin,
      refTipe: refInvoice,
      refId: item.invoice.id,
      tingkat: item.tingkat,
      selesai: true,
      selesaiPada: tgl,
      selesaiOleh: oleh,
      dibuatOleh: oleh,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
  }

  /// Tugas terbuka untuk peran ini, tenggat terdekat dulu. Owner melihat semua.
  List<AktivitasEntity> tugasTerbuka(String peran) => db.store.aktivitas.values
      .where((a) => a.jenis == jenisTugas && !a.selesai && (peran == peranOwner || a.peran == peran))
      .toList()
    ..sort((a, b) => a.tenggat.compareTo(b.tenggat));

  /// Semua aktivitas sebuah invoice/customer: yang terbuka dulu, lalu riwayat terbaru.
  List<AktivitasEntity> aktivitasDari(String refTipe, String refId) => db.store.aktivitas.values
      .where((a) => a.refTipe == refTipe && a.refId == refId)
      .toList()
    ..sort((a, b) => a.selesai != b.selesai ? (a.selesai ? 1 : -1) : b.createdAt.compareTo(a.createdAt));

  /// Jumlah tugas yang tenggatnya hari ini atau sudah lewat.
  int tugasJatuhTempo([String? hariIni]) {
    final t = _iso(_hari(hariIni));
    return db.store.aktivitas.values.where((a) => a.jenis == jenisTugas && !a.selesai && a.tenggat.compareTo(t) <= 0).length;
  }

  Future<void> simpanTugas(AktivitasEntity a) async {
    if (a.judul.trim().isEmpty) throw ArgumentError('Isi nama tugas.');
    if (normalTanggal(a.tenggat).isEmpty) throw ArgumentError('Isi tenggat tugas.');
    db.store.aktivitas[a.id] = a;
  }

  Future<void> selesaikanTugas(String id, {required String oleh, String? hariIni}) async {
    final a = db.store.aktivitas[id];
    if (a == null || a.selesai) return;
    db.store.aktivitas[id] = a.selesaikan(_iso(_hari(hariIni)), oleh);
  }
}
