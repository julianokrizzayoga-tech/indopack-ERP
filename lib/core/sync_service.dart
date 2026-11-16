// I3 (P3-3): Abstraksi antarmuka sinkronisasi cloud tanpa ketergantungan Firebase
// agar lapisan domain mudah diuji secara independen lewat MockSyncService.
import 'entities.dart';

abstract class SyncService {
  Future<int?> ambilUrutanNomor(String kunci, int minimal);

  Future<void> syncProduct(ProductEntity product, int deltaStok);
  Future<void> syncInvoice(InvoiceEntity invoice);
  Future<void> syncInvoiceItem(InvoiceItemEntity item);
  Future<void> syncPayment(PaymentEntity payment);
  Future<void> syncSuratJalan(SuratJalanEntity sj);
  Future<void> syncCashflowTransaction(CashflowTransactionEntity tx);
  Future<void> syncCustomer(CustomerEntity customer);
  Future<void> syncHutangPiutang(HutangPiutangEntity item);
  Future<void> syncSupplier(SupplierEntity supplier);
  Future<void> syncProductionTask(ProductionTaskEntity task);
  Future<void> syncActivityLog(ActivityLogEntity log);
  Future<void> syncDoc(String koleksi, String id, Map<String, dynamic> data);
  Future<void> syncBatch(StockBatchEntity b, int? delta);
  Future<void> syncJurnal(JurnalEntity jurnal, List<JurnalBarisEntity> baris);
  Future<void> syncTutupBuku(String tanggalKunci);
  Future<void> syncProspek(ProspekEntity p);
  Future<void> syncKaryawan(KaryawanEntity k);
  Future<void> syncHppCustomer(HppCustomerEntity h);
  Future<void> syncHppStandar(ProductBomEntity b);
  Future<void> syncReturBarang(ReturBarangEntity retur);
  Future<void> syncPurchaseOrder(
    PurchaseOrderEntity po,
    List<PurchaseOrderItemEntity> items,
  );
  Future<void> syncCompanyProfile(CompanyProfileEntity profile);

  Future<void> commitBatch({
    List<ProductEntity> products = const [],
    List<StockBatchEntity> batches = const [],
    HutangPiutangEntity? hutang,
    CashflowTransactionEntity? cashflowBeli,
    CashflowTransactionEntity? cashflowOngkir,
    PurchaseOrderEntity? po,
    List<PurchaseOrderItemEntity> poItems = const [],
  });

  Future<bool> commitPaymentBatch({
    PaymentEntity? payment,
    required CashflowTransactionEntity cashflow,
    InvoiceEntity? invoice,
    HutangPiutangEntity? hutangPiutang,
    HutangPiutangEntity? hutangLebihBayar,
  });

  Future<void> deleteDocFromCloud(String collection, String id);
  Future<void> deleteProductFromCloud(String kodeBarang);
  Future<void> deleteInvoiceFromCloud(String invoiceId);
  Future<void> deleteCustomerFromCloud(String customerId);
  Future<void> deleteHutangPiutangFromCloud(String id);
  Future<void> deleteSupplierFromCloud(String id);
  Future<void> deleteProductionTaskFromCloud(String id);
  Future<void> deleteProspekFromCloud(String id);
  Future<void> deleteHppCustomerFromCloud(String id);
  Future<void> deleteHppStandarFromCloud(String kodeBarang);
  Future<void> deleteReturBarangFromCloud(String id);
}

class MockSyncService implements SyncService {
  final List<({String op, String collection, String id, Map<String, dynamic> data})>
      ops = [];
  final Map<String, int> _nomorUrut = {};
  bool hasilCommitPayment = true;

  void reset() {
    ops.clear();
    _nomorUrut.clear();
  }

  Future<void> _catat(
    String op,
    String col,
    String id, [
    Map<String, dynamic> data = const {},
  ]) async {
    ops.add((op: op, collection: col, id: id, data: Map<String, dynamic>.from(data)));
  }

  @override
  Future<int?> ambilUrutanNomor(String kunci, int minimal) async {
    final prev = _nomorUrut[kunci] ?? (minimal - 1);
    final next = (prev < minimal - 1 ? minimal - 1 : prev) + 1;
    _nomorUrut[kunci] = next;
    await _catat('ambilUrutanNomor', 'counters', kunci, {'nilai': next});
    return next;
  }

  @override
  Future<void> syncProduct(ProductEntity product, int deltaStok) => _catat(
        'syncProduct',
        'products',
        product.kodeBarang,
        {...product.toFirestoreMap(), 'deltaStok': deltaStok},
      );

  @override
  Future<void> syncInvoice(InvoiceEntity invoice) =>
      _catat('syncInvoice', 'invoices', invoice.id, invoice.toFirestoreMap());

  @override
  Future<void> syncInvoiceItem(InvoiceItemEntity item) =>
      _catat('syncInvoiceItem', 'invoice_items', item.id, item.toFirestoreMap());

  @override
  Future<void> syncPayment(PaymentEntity payment) =>
      _catat('syncPayment', 'payments', payment.id, payment.toFirestoreMap());

  @override
  Future<void> syncSuratJalan(SuratJalanEntity sj) =>
      _catat('syncSuratJalan', 'surat_jalan', sj.id, sj.toFirestoreMap());

  @override
  Future<void> syncCashflowTransaction(CashflowTransactionEntity tx) => _catat(
        'syncCashflowTransaction',
        'cashflow_transactions',
        tx.id,
        tx.toFirestoreMap(),
      );

  @override
  Future<void> syncCustomer(CustomerEntity customer) =>
      _catat('syncCustomer', 'customers', customer.id, customer.toFirestoreMap());

  @override
  Future<void> syncHutangPiutang(HutangPiutangEntity item) =>
      _catat('syncHutangPiutang', 'debts', item.id, item.toFirestoreMap());

  @override
  Future<void> syncSupplier(SupplierEntity supplier) =>
      _catat('syncSupplier', 'suppliers', supplier.id, supplier.toFirestoreMap());

  @override
  Future<void> syncProductionTask(ProductionTaskEntity task) =>
      _catat('syncProductionTask', 'production_tasks', task.id, task.toFirestoreMap());

  @override
  Future<void> syncActivityLog(ActivityLogEntity log) =>
      _catat('syncActivityLog', 'aktivitas', log.id, log.toFirestoreMap());

  @override
  Future<void> syncDoc(String koleksi, String id, Map<String, dynamic> data) =>
      _catat('syncDoc', koleksi, id, data);

  @override
  Future<void> syncBatch(StockBatchEntity b, int? delta) => _catat(
        'syncBatch',
        'stock_batches',
        b.id,
        {...b.toFirestoreMap(), 'deltaQty': ?delta},
      );

  @override
  Future<void> syncJurnal(JurnalEntity jurnal, List<JurnalBarisEntity> baris) =>
      _catat('syncJurnal', 'jurnal', jurnal.id, jurnal.toFirestoreMap(baris));

  @override
  Future<void> syncTutupBuku(String tanggalKunci) =>
      _catat('syncTutupBuku', 'system', 'tutup_buku', {'tanggalKunci': tanggalKunci});

  @override
  Future<void> syncProspek(ProspekEntity p) =>
      _catat('syncProspek', 'prospek', p.id, p.toFirestoreMap());

  @override
  Future<void> syncKaryawan(KaryawanEntity k) =>
      _catat('syncKaryawan', 'karyawan', k.id, k.toFirestoreMap());

  @override
  Future<void> syncHppCustomer(HppCustomerEntity h) =>
      _catat('syncHppCustomer', 'hpp_customer', h.id, h.toFirestoreMap());

  @override
  Future<void> syncHppStandar(ProductBomEntity b) =>
      _catat('syncHppStandar', 'hpp_standar', b.kodeBarang, b.toFirestoreMap());

  @override
  Future<void> syncReturBarang(ReturBarangEntity retur) =>
      _catat('syncReturBarang', 'retur_barang', retur.id, retur.toFirestoreMap());

  @override
  Future<void> syncPurchaseOrder(
    PurchaseOrderEntity po,
    List<PurchaseOrderItemEntity> items,
  ) =>
      _catat('syncPurchaseOrder', 'purchase_orders', po.id, po.toFirestoreMap(items));

  @override
  Future<void> syncCompanyProfile(CompanyProfileEntity profile) => _catat(
        'syncCompanyProfile',
        'company_profile',
        profile.id.toString(),
        profile.toFirestoreMap(),
      );

  @override
  Future<void> commitBatch({
    List<ProductEntity> products = const [],
    List<StockBatchEntity> batches = const [],
    HutangPiutangEntity? hutang,
    CashflowTransactionEntity? cashflowBeli,
    CashflowTransactionEntity? cashflowOngkir,
    PurchaseOrderEntity? po,
    List<PurchaseOrderItemEntity> poItems = const [],
  }) async {
    for (final p in products) {
      await _catat('commitBatch', 'products', p.kodeBarang, p.toFirestoreMap());
    }
    for (final b in batches) {
      await _catat('commitBatch', 'stock_batches', b.id, b.toFirestoreMap());
    }
    if (hutang != null) {
      await _catat('commitBatch', 'debts', hutang.id, hutang.toFirestoreMap());
    }
    if (cashflowBeli != null) {
      await _catat('commitBatch', 'cashflow_transactions', cashflowBeli.id,
          cashflowBeli.toFirestoreMap());
    }
    if (cashflowOngkir != null) {
      await _catat('commitBatch', 'cashflow_transactions', cashflowOngkir.id,
          cashflowOngkir.toFirestoreMap());
    }
    if (po != null) {
      await _catat('commitBatch', 'purchase_orders', po.id, po.toFirestoreMap(poItems));
    }
  }

  @override
  Future<bool> commitPaymentBatch({
    PaymentEntity? payment,
    required CashflowTransactionEntity cashflow,
    InvoiceEntity? invoice,
    HutangPiutangEntity? hutangPiutang,
    HutangPiutangEntity? hutangLebihBayar,
  }) async {
    if (payment != null) {
      await _catat('commitPaymentBatch', 'payments', payment.id, payment.toFirestoreMap());
    }
    if (hutangLebihBayar != null) {
      await _catat('commitPaymentBatch', 'debts', hutangLebihBayar.id,
          hutangLebihBayar.toFirestoreMap());
    }
    await _catat('commitPaymentBatch', 'cashflow_transactions', cashflow.id,
        cashflow.toFirestoreMap());
    if (invoice != null) {
      await _catat('commitPaymentBatch', 'invoices', invoice.id, invoice.toFirestoreMap());
    }
    if (hutangPiutang != null) {
      await _catat('commitPaymentBatch', 'debts', hutangPiutang.id,
          hutangPiutang.toFirestoreMap());
    }
    return hasilCommitPayment;
  }

  @override
  Future<void> deleteDocFromCloud(String collection, String id) =>
      _catat('deleteDoc', collection, id);

  @override
  Future<void> deleteProductFromCloud(String kodeBarang) =>
      _catat('deleteProduct', 'products', kodeBarang);

  @override
  Future<void> deleteInvoiceFromCloud(String invoiceId) =>
      _catat('deleteInvoice', 'invoices', invoiceId);

  @override
  Future<void> deleteCustomerFromCloud(String customerId) =>
      _catat('deleteCustomer', 'customers', customerId);

  @override
  Future<void> deleteHutangPiutangFromCloud(String id) =>
      _catat('deleteHutangPiutang', 'debts', id);

  @override
  Future<void> deleteSupplierFromCloud(String id) =>
      _catat('deleteSupplier', 'suppliers', id);

  @override
  Future<void> deleteProductionTaskFromCloud(String id) =>
      _catat('deleteProductionTask', 'production_tasks', id);

  @override
  Future<void> deleteProspekFromCloud(String id) =>
      _catat('deleteProspek', 'prospek', id);

  @override
  Future<void> deleteHppCustomerFromCloud(String id) =>
      _catat('deleteHppCustomer', 'hpp_customer', id);

  @override
  Future<void> deleteHppStandarFromCloud(String kodeBarang) =>
      _catat('deleteHppStandar', 'hpp_standar', kodeBarang);

  @override
  Future<void> deleteReturBarangFromCloud(String id) =>
      _catat('deleteReturBarang', 'retur_barang', id);
}
