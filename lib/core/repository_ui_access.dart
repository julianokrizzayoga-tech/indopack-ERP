import 'entities.dart';
import 'indopack_repository.dart';

/// Akses koleksi lokal melalui layer repository agar UI tidak menyentuh `db.store` secara langsung.
extension IndopackRepositoryUiAccess on IndopackRepository {
  CompanyProfileEntity? get companyProfile => db.store.companyProfile;
  set companyProfile(CompanyProfileEntity? value) => db.store.companyProfile = value;

  Map<String, ProductEntity> get storeProducts => db.store.products;
  Map<String, InvoiceEntity> get storeInvoices => db.store.invoices;
  Map<String, InvoiceItemEntity> get storeInvoiceItems => db.store.invoiceItems;
  Map<String, PaymentEntity> get storePayments => db.store.payments;
  Map<String, CustomerEntity> get storeCustomers => db.store.customers;
  Map<String, SupplierEntity> get storeSuppliers => db.store.suppliers;
  Map<String, HutangPiutangEntity> get storeHutangPiutangs => db.store.hutangPiutangs;
  Map<String, PurchaseOrderEntity> get storePurchaseOrders => db.store.purchaseOrders;
  Map<String, PurchaseOrderItemEntity> get storePurchaseOrderItems => db.store.purchaseOrderItems;
  Map<String, ProductionTaskEntity> get storeProductionTasks => db.store.productionTasks;
  Map<String, KaryawanEntity> get storeKaryawans => db.store.karyawans;
  Map<String, CashflowTransactionEntity> get storeCashflowTransactions => db.store.cashflowTransactions;
  Map<String, SuratJalanEntity> get storeSuratJalans => db.store.suratJalans;
  Map<String, HppCustomerEntity> get storeHppCustomers => db.store.hppCustomers;
  Map<String, ProductBomEntity> get storeProductBoms => db.store.productBoms;
  Map<String, PenawaranSupplierEntity> get storePenawaranSuppliers => db.store.penawaranSuppliers;
  Map<String, ProspekEntity> get storeProspeks => db.store.prospeks;
}
