part of '../main.dart';

// ───────────────────────── Supplier & PO ─────────────────────────

enum PoStage { draft, sent, received, invoiced }

extension PoStageX on PoStage {
  String get waiting => switch (this) {
        PoStage.draft => 'Belum dikirim ke vendor',
        PoStage.sent => 'Menunggu barang datang',
        PoStage.received => 'Menunggu faktur supplier',
        PoStage.invoiced => 'Faktur lengkap · utang berjalan',
      };
}

class VendorPrice {
  const VendorPrice({
    required this.name,
    required this.pricePcs,
    required this.minOrderDus,
    required this.leadDays,
    required this.updated,
  });
  final String name;
  final int pricePcs;
  final int minOrderDus;
  final int leadDays;
  final DateTime updated;
}

class Vendor {
  const Vendor({
    required this.name,
    required this.category,
    required this.termDays,
    required this.prices,
    this.pic = '[NAMA PIC]',
    this.phone = '[NO. WA]',
    this.address = '[ALAMAT VENDOR]',
    this.npwp = '[NPWP]',
    this.bank = '[BANK · NO. REK]',
  });
  final String name;
  final String category;
  final int termDays;
  final List<VendorPrice> prices;
  final String pic, phone, address, npwp, bank;

  String get initials {
    final words = name.replaceAll(RegExp(r'^(CV|PT|UD)\s+'), '').split(' ');
    return words.take(2).map((w) => w.isEmpty ? '' : w[0]).join().toUpperCase();
  }
}

class PoItem {
  PoItem({
    required this.name,
    required this.orderedDus,
    required this.pricePcs,
    this.pcsPerDus = 1000,
    int? received,
    this.reject = 0,
  }) : received = received ?? orderedDus;

  final String name;
  final int orderedDus;
  final int pcsPerDus;
  final int pricePcs;
  int received;
  int reject;

  int get acceptedDus => (received - reject) < 0 ? 0 : received - reject;
  int get acceptedPcs => acceptedDus * pcsPerDus;
  int get orderValue => orderedDus * pcsPerDus * pricePcs;
  int get acceptedValue => acceptedPcs * pricePcs;
}

class PurchaseOrder {
  PurchaseOrder({
    required this.code,
    required this.vendor,
    required this.created,
    required this.items,
    required this.stage,
    this.receivedAt,
    this.tempo = true,
  });

  final String code;
  final Vendor vendor;
  final DateTime created;
  final List<PoItem> items;
  PoStage stage;
  DateTime? receivedAt;
  bool tempo;
  String? invoiceNo;
  DateTime? invoiceDate;
  int extraCost = 0;
  int discount = 0;
  DateTime? paidAt;
  int paidSoFar = 0;
  String? paidVia;

  bool get paid => paidAt != null;

  int get totalDus => items.fold(0, (s, i) => s + i.orderedDus);
  int get orderTotal => items.fold(0, (s, i) => s + i.orderValue);
  int get receivedTotal => items.fold(0, (s, i) => s + i.acceptedValue);
  /// Total tagihan dari supplier (barang + biaya − diskon).
  int get billed => receivedTotal + extraCost - discount;

  /// Sisa yang belum dibayar.
  int get payable => billed - paidSoFar;
  DateTime? get dueDate => invoiceDate?.add(Duration(days: vendor.termDays));
}

// ───────────────────────── Stok & Invoice ─────────────────────────

class Lid {
  const Lid({required this.code, required this.name, required this.color, required this.stock, required this.price, required this.cost});
  final String code, name, color;
  final int stock, price, cost;
}

class StockItem {
  const StockItem({
    required this.code,
    required this.name,
    required this.material,
    required this.color,
    required this.size,
    required this.stock,
    required this.price,
    required this.cost,
    this.lidFits = false,
  });
  final String code, name, material, color, size;
  final int stock, price, cost;
  final bool lidFits;
}

class Customer {
  const Customer({required this.name, required this.business, required this.branch, required this.termDays});
  final String name, business, branch;
  final int termDays;
}

class InvoiceLine {
  InvoiceLine({required this.item, required this.qty, required this.price, this.lid, this.lidPrice = 0, this.useLid = false})
      : sablon = <String>{};

  final StockItem item;
  int qty;
  int price;
  bool useLid;
  Lid? lid;
  int lidPrice;
  final Set<String> sablon;

  bool get hasLid => useLid && lid != null;
  int get unitPrice => price + (hasLid ? lidPrice : 0);
  int get unitCost => item.cost + (hasLid ? lid!.cost : 0);
  int get total => qty * unitPrice;
  int get cost => qty * unitCost;
  bool get overStock => qty > item.stock || (hasLid && qty > lid!.stock);
}

// ───────────────────────── State aplikasi ─────────────────────────

class AppState extends ChangeNotifier {
  AppState() {
    final now = DateTime.now();
    pos.addAll([
      PurchaseOrder(
        code: 'PO/IPL/2610/004',
        vendor: plastikJaya,
        created: now.subtract(const Duration(days: 8)),
        stage: PoStage.sent,
        items: [
          PoItem(name: 'PP Inject Datar 14oz Bening', orderedDus: 20, pricePcs: 100),
          PoItem(name: 'Lid Flip 95mm Natural', orderedDus: 10, pricePcs: 95),
        ],
      ),
      PurchaseOrder(
        code: 'PO/IPL/2610/003',
        vendor: kemasPrima,
        created: now.subtract(const Duration(days: 7)),
        stage: PoStage.draft,
        items: [PoItem(name: 'Paper Bowl 500ml White', orderedDus: 10, pricePcs: 150)],
      ),
      PurchaseOrder(
        code: 'PO/IPL/2610/002',
        vendor: plastikJaya,
        created: now.subtract(const Duration(days: 12)),
        receivedAt: now.subtract(const Duration(days: 4)),
        stage: PoStage.received,
        items: [PoItem(name: 'PP Inject Datar 14oz Bening', orderedDus: 20, pricePcs: 100, reject: 1)],
      ),
      PurchaseOrder(
        code: 'PO/IPL/2609/011',
        vendor: plastikJaya,
        created: now.subtract(const Duration(days: 40)),
        receivedAt: now.subtract(const Duration(days: 35)),
        stage: PoStage.invoiced,
        items: [PoItem(name: 'Lid Flip 95mm Natural', orderedDus: 15, pricePcs: 95)],
      )
        ..invoiceNo = 'INV-PJ/2609/087'
        ..invoiceDate = now.subtract(const Duration(days: 34)),
    ]);
  }

  static final plastikJaya = Vendor(
    name: 'CV Plastik Jaya',
    category: 'Supplier cup & tutup',
    termDays: 30,
    prices: [
      VendorPrice(name: 'PP Inject Datar 14oz Bening', pricePcs: 100, minOrderDus: 10, leadDays: 3, updated: DateTime(2026, 10, 13)),
      VendorPrice(name: 'Lid Flip 95mm Natural', pricePcs: 95, minOrderDus: 5, leadDays: 3, updated: DateTime(2026, 10, 13)),
    ],
  );

  static final kemasPrima = Vendor(
    name: 'PT Kemas Prima',
    category: 'Supplier paper bowl & box',
    termDays: 14,
    prices: [
      VendorPrice(name: 'Paper Bowl 500ml White', pricePcs: 150, minOrderDus: 5, leadDays: 5, updated: DateTime(2026, 10, 9)),
    ],
  );

  final vendors = <Vendor>[plastikJaya, kemasPrima];
  final pos = <PurchaseOrder>[];

  final customers = const <Customer>[
    Customer(name: 'Toni Akbar', business: 'Toko Kopi Jowkowee', branch: 'Tangerang', termDays: 7),
    Customer(name: '[NAMA CUSTOMER]', business: 'Kedai Teh Senja', branch: 'Pamulang', termDays: 14),
    Customer(name: '[NAMA CUSTOMER]', business: 'Bakmi Rumahan', branch: 'BSD', termDays: 0),
  ];

  final lids = const <Lid>[
    Lid(code: 'CAP-FLIP-PPI-WHT', name: 'Cap Flip', color: 'White', stock: 9000, price: 150, cost: 100),
    Lid(code: 'CAP-DOME-PET-BNG', name: 'Cap Dome', color: 'Bening', stock: 4200, price: 200, cost: 135),
    Lid(code: 'CAP-SEAL-PPI-BNG', name: 'Cap Datar', color: 'Bening', stock: 0, price: 120, cost: 80),
  ];

  final stock = const <StockItem>[
    StockItem(code: 'PP-PPI12-F-BNG', name: 'PP Inject 12 oz', material: 'PPI', color: 'Bening', size: '12 oz', stock: 18000, price: 1300, cost: 1050, lidFits: true),
    StockItem(code: 'PP-PPI12-O-BNG', name: 'PP Inject 12 oz Oval', material: 'PPI', color: 'Bening', size: '12 oz', stock: 900, price: 1350, cost: 1080, lidFits: true),
    StockItem(code: 'PET-12-DT-BNG', name: 'PET 12 oz Datar', material: 'PET', color: 'Bening', size: '12 oz', stock: 0, price: 900, cost: 700, lidFits: true),
    StockItem(code: 'PP-PPI16-F-BNG', name: 'PP Inject 16 oz', material: 'PPI', color: 'Bening', size: '16 oz', stock: 12500, price: 1500, cost: 1190, lidFits: true),
    StockItem(code: 'PB-500-WHT', name: 'Paper Bowl 500ml', material: 'Paper', color: 'White', size: '500 ml', stock: 6000, price: 1200, cost: 950),
  ];

  /// Nomor PO berikutnya untuk bulan berjalan, mis. PO/IPL/2610/005.
  String nextPoCode() {
    final now = DateTime.now();
    final ym = '${(now.year % 100).toString().padLeft(2, '0')}${now.month.toString().padLeft(2, '0')}';
    var n = 0;
    for (final p in pos.where((p) => p.code.contains('/$ym/'))) {
      final last = int.tryParse(p.code.split('/').last) ?? 0;
      if (last > n) n = last;
    }
    n += 1;
    return 'PO/IPL/$ym/${n.toString().padLeft(3, '0')}';
  }

  void touch() => notifyListeners();
}

final app = AppState();
