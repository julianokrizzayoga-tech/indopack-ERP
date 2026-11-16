import 'dart:collection';

/// Catatan baris yang berubah per tabel, supaya perubahan bisa disimpan ke HP dan dikirim ke Firestore.
/// Perubahan dari Firestore (`fromRemote`) cukup disimpan ke HP, tidak dikirim balik.
class ChangeLog {
  static const _tabelJurnal = <String>{
    'products',
    'invoices',
    'invoiceItems',
    'payments',
    'suratJalans',
    'cashflowTransactions',
    'hutangPiutangs',
    'productionTasks',
    'returBarangs',
    'companyProfile',
  };

  final Map<String, Set<String>> upsert = {};
  final Map<String, Set<String>> removed = {};
  final Set<String> tablesToSave = {};
  final Map<String, Set<String>> jurnalDirty = {};
  bool mutasiStokDirty = false;

  /// Dipanggil setiap ada perubahan (mis. untuk menjadwalkan simpan + sinkron).
  void Function()? onChange;

  /// Benar selama data dari Firestore sedang dipasang.
  bool Function() fromRemote = () => false;

  /// Benar saat memuat dari HP: tidak perlu disimpan ulang maupun dikirim.
  bool loading = false;

  /// Perubahan lokal satu baris (nilai lama → baru; null = baru dibuat / dihapus), untuk riwayat aktivitas
  /// ala Odoo (field tracking). Tidak dipanggil saat memuat dari HP atau menerima data dari Firestore.
  void Function(String table, Object? lama, Object? baru)? onUbah;

  void ubah(String table, Object? lama, Object? baru) {
    if (loading || fromRemote()) return;
    onUbah?.call(table, lama, baru);
  }

  void mark(String table, String key, {required bool remove}) {
    if (loading) return;
    tablesToSave.add(table);
    if (_tabelJurnal.contains(table)) {
      jurnalDirty.putIfAbsent(table, () => {}).add(key);
    }
    if (!fromRemote()) {
      (remove ? upsert : removed)[table]?.remove(key);
      (remove ? removed : upsert).putIfAbsent(table, () => {}).add(key);
    }
    onChange?.call();
  }

  void markTable(String table) {
    if (loading) return;
    tablesToSave.add(table);
    if (table == 'stockMovements') mutasiStokDirty = true;
    if (table == 'taskInvoiceRefs') {
      jurnalDirty.putIfAbsent(table, () => {}).add('*');
    }
    onChange?.call();
  }

  void bersihkanJurnalDirty() {
    jurnalDirty.clear();
    mutasiStokDirty = false;
  }
}

/// Map biasa yang melapor ke [ChangeLog] setiap kali isinya berubah.
class TrackedMap<V> extends MapBase<String, V> {
  TrackedMap(this.table, this.log, {this.lengkapi, this.saatTimpa});

  final String table;
  final ChangeLog log;

  /// Melengkapi baris buatan HP ini saat disimpan, misalnya siapa pencatatnya. Data dari cloud atau file tidak disentuh.
  final V Function(V)? lengkapi;

  /// Validasi & pembaruan nilai sebelum menimpa baris lokal yang sudah ada (mis. optimistic locking `versi`).
  final V Function(V lama, V baru)? saatTimpa;
  final Map<String, V> _m = {};

  @override
  V? operator [](Object? key) => _m[key];

  @override
  void operator []=(String key, V value) {
    final lama = _m[key];
    var baru = lengkapi == null || log.loading || log.fromRemote() ? value : lengkapi!(value);
    if (lama != null && saatTimpa != null && !log.loading && !log.fromRemote()) {
      baru = saatTimpa!(lama, baru);
    }
    _m[key] = baru;
    log.mark(table, key, remove: false);
    log.ubah(table, lama, baru);
  }

  @override
  V? remove(Object? key) {
    final had = _m.containsKey(key);
    final v = _m.remove(key);
    if (had) {
      log.mark(table, key as String, remove: true);
      log.ubah(table, v, null);
    }
    return v;
  }

  @override
  void clear() {
    final keys = _m.keys.toList();
    _m.clear();
    for (final k in keys) {
      log.mark(table, k, remove: true);
    }
  }

  @override
  Iterable<String> get keys => _m.keys;

  @override
  bool containsKey(Object? key) => _m.containsKey(key);

  @override
  int get length => _m.length;
}

/// List yang melapor ke [ChangeLog] (untuk tabel yang hanya disimpan di HP).
class TrackedList<E> extends ListBase<E> {
  TrackedList(this.table, this.log, {this.lengkapi});

  final String table;
  final ChangeLog log;

  /// Sama dengan [TrackedMap.lengkapi].
  final E Function(E)? lengkapi;
  final List<E> _l = [];

  E _lengkap(E v) => lengkapi == null || log.loading || log.fromRemote() ? v : lengkapi!(v);

  @override
  int get length => _l.length;

  @override
  set length(int n) {
    _l.length = n;
    log.markTable(table);
  }

  @override
  E operator [](int i) => _l[i];

  @override
  void operator []=(int i, E v) {
    _l[i] = _lengkap(v);
    log.markTable(table);
  }

  @override
  void add(E element) {
    _l.add(_lengkap(element));
    log.markTable(table);
  }

  @override
  void addAll(Iterable<E> iterable) {
    _l.addAll(iterable.map(_lengkap));
    log.markTable(table);
  }
}
