import 'entities.dart';

/// Mengubah model lokal invoice menjadi kontrak `POST/PUT /api/invoices` VPS.
/// Baris item disertakan di dokumen yang sama karena backend menyimpan items di invoice.
Map<String, dynamic> buatPayloadInvoiceVps({
  required InvoiceEntity invoice,
  CustomerEntity? customer,
  required List<InvoiceItemEntity> items,
}) => {
  'id': invoice.id,
  // ID invoice stabil juga menjadi idempotency key untuk retry setelah timeout.
  'requestId': invoice.id,
  'nomorInvoice': invoice.nomorInvoice,
  'tanggal': invoice.tanggal,
  'customerId': invoice.customerId,
  'customerName': customer?.namaCustomer ?? '',
  'customer': {
    'name': customer?.namaCustomer ?? '',
    'businessName': customer?.namaBisnis ?? '',
    'address': customer?.alamat ?? '',
    'location': customer?.lokasi ?? '',
    'phone': customer?.phone ?? '',
    'email': customer?.email ?? '',
  },
  'status': invoice.statusPesanan,
  'statusPesanan': invoice.statusPesanan,
  'statusApproval': invoice.statusApproval,
  'shippingMethod': 'SELF_DELIVERY',
  'items': [
    for (final item in [...items]..sort((a, b) => a.no.compareTo(b.no)))
      {
        'no': item.no,
        'productId': item.kodeBarang,
        'itemType': item.itemType.toLowerCase(),
        'kode': item.kodeBarang,
        'keterangan': item.namaBarang,
        'qty': item.qty,
        'unit': item.unit,
        'price': item.hargaSatuan,
        'printSablon': item.printSablon ?? 'Tidak',
        'warnaSablon': item.warnaSablon ?? '',
        'warnaSablon2': item.warnaSablon2 ?? '',
        'warnaTutup': item.warnaTutup ?? '',
        'qtyTutup': item.qtyTutup,
        'relatedBodyItemId': item.pairedKodeBarang,
      },
  ],
  'discount': {'type': 'nominal', 'value': invoice.diskonNominal},
  'ppnPct': invoice.ppnPersen,
  'pphPct': 0,
  'ppnTermasuk': invoice.ppnTermasuk,
  'downPayment': invoice.downPayment,
  'jumlahBayar': invoice.downPayment,
  'sisaTagihan': invoice.remainingAmount,
  'note': invoice.catatan ?? '',
  'catatan': invoice.catatan ?? '',
  'deadlineTanggal': invoice.deadlineTanggal,
  'jamDibutuhkan': invoice.jamDibutuhkan,
  'paymentTerms': invoice.paymentTerms,
  'remainingAmount': invoice.remainingAmount,
  'dueDate': invoice.dueDate,
  'isCreditLocked': invoice.isCreditLocked,
  'alamatKirim': invoice.alamatKirim,
  'marketing': invoice.marketing,
  'tanggalKirim': invoice.tanggalKirim,
  'accOwner': invoice.accOwner,
  'produksiTanpaDp': invoice.produksiTanpaDp,
  if (invoice.createdAt > 0)
    'createdAt': DateTime.fromMillisecondsSinceEpoch(invoice.createdAt)
        .toIso8601String(),
};
