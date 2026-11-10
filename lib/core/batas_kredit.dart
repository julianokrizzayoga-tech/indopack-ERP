// Batas kredit customer (audit 2026-11 M1; Odoo res.partner.credit_limit). Dulu disimpan tapi tidak pernah dicek.
import 'entities.dart';
import 'indopack_repository.dart';

extension BatasKredit on IndopackRepository {
  /// Piutang customer yang masih terbuka dari invoice disetujui (tanpa [kecuali]).
  double piutangCustomer(String customerId, {String? kecuali}) => db.store.invoices.values
      .where((i) => i.customerId == customerId && i.id != kecuali && i.statusApproval == 'Disetujui' && i.statusPesanan.toLowerCase() != 'batal')
      .fold(0.0, (a, i) => a + (i.remainingAmount > 0 ? i.remainingAmount : 0.0));

  /// Piutang terbuka + sisa [invoice] ini melewati batas kredit customer (0 = tanpa batas).
  bool melewatiBatasKredit(InvoiceEntity invoice, {double? sisaInvoice}) {
    final batas = db.store.customers[invoice.customerId]?.batasKredit ?? 0;
    if (batas <= 0) return false;
    return piutangCustomer(invoice.customerId, kecuali: invoice.id) + (sisaInvoice ?? invoice.remainingAmount) > batas + 0.5;
  }
}
