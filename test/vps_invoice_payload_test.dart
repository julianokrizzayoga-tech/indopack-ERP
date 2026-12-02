import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/entities.dart';
import 'package:gudangku/core/vps_invoice_payload.dart';

void main() {
  test(
    'invoice.vpsPayload maps server contract and embeds stable item rows',
    () {
      const invoice = InvoiceEntity(
        id: 'INV-LOCAL-7',
        nomorInvoice: 'IPL/26/007',
        tanggal: '2026-11-30',
        customerId: 'CUST-1',
        subtotal: 625000,
        diskonNominal: 25000,
        downPayment: 100000,
        totalAkhir: 660000,
        remainingAmount: 560000,
        statusPesanan: 'Diproses',
        statusApproval: 'Disetujui',
        ppnPersen: 11,
        ppnTermasuk: false,
      );
      const customer = CustomerEntity(
        id: 'CUST-1',
        namaCustomer: 'Kedai Uji',
        namaBisnis: 'PT Kedai Uji',
        phone: '0812000001',
        alamat: 'Jakarta',
      );
      const item = InvoiceItemEntity(
        id: 'ITEM-7-1',
        invoiceId: 'INV-LOCAL-7',
        no: 1,
        kodeBarang: 'PP-12',
        namaBarang: 'PP Inject 12 oz',
        qty: 5000,
        unit: 'PCS',
        hargaSatuan: 125,
        subtotal: 625000,
        printSablon: '2 warna',
      );

      final payload = buatPayloadInvoiceVps(
        invoice: invoice,
        customer: customer,
        items: [item],
      );

      expect(payload['id'], 'INV-LOCAL-7');
      expect(payload['requestId'], 'INV-LOCAL-7');
      expect(payload['customerName'], 'Kedai Uji');
      expect(payload['customer'], containsPair('businessName', 'PT Kedai Uji'));
      expect(payload['status'], 'Diproses');
      expect(payload['ppnPct'], 11);
      expect(payload['ppnTermasuk'], isFalse);
      expect(payload['discount'], {'type': 'nominal', 'value': 25000});
      expect(payload['items'], [
        {
          'no': 1,
          'productId': 'PP-12',
          'itemType': 'body',
          'kode': 'PP-12',
          'keterangan': 'PP Inject 12 oz',
          'qty': 5000,
          'unit': 'PCS',
          'price': 125.0,
          'printSablon': '2 warna',
          'warnaSablon': '',
          'warnaSablon2': '',
          'warnaTutup': '',
          'qtyTutup': 0,
          'relatedBodyItemId': null,
        },
      ]);
    },
  );

  test(
    'invoice.vpsPayload menyimpan PPN termasuk tanpa mengubah harga baris',
    () {
      const invoice = InvoiceEntity(
        id: 'INV-INCLUDED',
        nomorInvoice: 'IPL/26/008',
        tanggal: '2026-11-30',
        customerId: 'CUST-1',
        subtotal: 111000,
        totalAkhir: 111000,
        ppnPersen: 11,
        ppnTermasuk: true,
      );
      const item = InvoiceItemEntity(
        invoiceId: 'INV-INCLUDED',
        kodeBarang: 'PP-12',
        namaBarang: 'PP Inject 12 oz',
        qty: 1000,
        hargaSatuan: 111,
        subtotal: 111000,
      );

      final payload = buatPayloadInvoiceVps(invoice: invoice, items: [item]);
      expect(payload['ppnTermasuk'], isTrue);
      expect((payload['items'] as List).single['price'], 111);
    },
  );
}
