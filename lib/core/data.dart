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
    this.pic = 'Budi Santoso',
    this.phone = '0812-8899-7766',
    this.address = 'Kawasan Industri Jatake, Tangerang',
    this.npwp = '01.234.567.8-415.000',
    this.bank = 'BCA · 8820 4412 90',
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
    this.extraCost = 0,
    this.leadDaysLabel,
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
  int extraCost;
  int discount = 0;
  DateTime? paidAt;
  int paidSoFar = 0;
  String? paidVia;
  final String? leadDaysLabel;

  bool get paid => paidAt != null;

  int get totalDus => items.fold(0, (s, i) => s + i.orderedDus);
  int get orderTotal => items.fold(0, (s, i) => s + i.orderValue) + extraCost;
  int get receivedTotal => items.fold(0, (s, i) => s + i.acceptedValue);
  /// Total tagihan dari supplier (barang + biaya − diskon).
  int get billed => receivedTotal + extraCost - discount;

  /// Sisa yang belum dibayar.
  int get payable => billed - paidSoFar;
  DateTime? get dueDate => invoiceDate?.add(Duration(days: vendor.termDays));
}

// ───────────────────────── Stok & Invoice ─────────────────────────

class Lid {
  const Lid({
    required this.code,
    required this.name,
    required this.color,
    required this.stock,
    required this.price,
    required this.cost,
    this.reserved = 0,
    this.minStock = 1000,
  });
  final String code, name, color;
  final int stock, price, cost, reserved, minStock;
  int get available => (stock - reserved) < 0 ? 0 : stock - reserved;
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
    this.reserved = 0,
    this.minStock = 1000,
    this.inPo = 0,
    this.suggestedPoDus = 0,
    this.isLid = false,
  });
  final String code, name, material, color, size;
  final int stock, price, cost;
  final bool lidFits;
  final int reserved, minStock, inPo, suggestedPoDus;
  final bool isLid;

  int get available => (stock - reserved) < 0 ? 0 : stock - reserved;
}

class Customer {
  const Customer({
    required this.name,
    required this.business,
    required this.branch,
    required this.termDays,
    this.logoFile = 'logo-customer.png',
    this.isNewLogo = false,
    this.leftoverCups = 0,
    this.defaultColors = const ['Merah', 'Hitam'],
  });
  final String name, business, branch;
  final int termDays;
  final String logoFile;
  final bool isNewLogo;
  final int leftoverCups;
  final List<String> defaultColors;

  String get initials {
    final words = name.trim().split(RegExp(r'\s+'));
    if (words.length >= 2 && !name.startsWith('[')) {
      return '${words[0][0]}${words[1][0]}'.toUpperCase();
    }
    final bWords = business.trim().split(RegExp(r'\s+'));
    return bWords.take(2).map((w) => w.isEmpty ? '' : w[0]).join().toUpperCase();
  }
}

class InvoiceLine {
  InvoiceLine({
    required this.item,
    required this.qty,
    required this.price,
    this.lid,
    this.lidPrice = 0,
    int? lidQty,
    this.useLid = false,
    this.isNewLogo = false,
    Iterable<String>? initialSablon,
  })  : lidQty = lidQty ?? qty,
        sablon = initialSablon != null ? Set<String>.of(initialSablon) : <String>{};

  final StockItem item;
  int qty;
  int price;
  bool useLid;
  Lid? lid;
  int lidPrice;
  int lidQty;
  bool isNewLogo;
  final Set<String> sablon;

  bool get hasLid => useLid && lid != null;
  int get unitPrice => price + (hasLid ? lidPrice : 0);
  int get unitCost => item.cost + (hasLid ? lid!.cost : 0);
  int get total => qty * price + (hasLid ? lidQty * lidPrice : 0);
  int get cost => qty * item.cost + (hasLid ? lidQty * lid!.cost : 0);
  double get margin => total == 0 ? 0 : (total - cost) / total;
  bool get overStock => qty > item.available || (hasLid && lidQty > lid!.available);

  /// Jam produksi berdasarkan aturan: screen (logo baru 2j, lama 1j) + qty / kecepatan (bowl 500/j, cup 1000/j).
  double get screenHours => isNewLogo ? 2.0 : 1.0;
  double get printHours {
    final speed = item.name.toLowerCase().contains('bowl') ? 500.0 : 1000.0;
    return qty / speed;
  }

  double get totalHours => screenHours + printHours;
}

enum InvoiceStage { draft, waitingDp, processing, shipped, paid }

class SalesInvoice {
  SalesInvoice({
    required this.code,
    required this.customerName,
    required this.initials,
    required this.stage,
    required this.total,
    required this.paidAmount,
    required this.qtyPcs,
    this.colorCount = 1,
    this.deadlineLabel,
    this.shippedLabel,
    this.profit = 0,
    this.marginPct = 0.20,
    this.courier,
    this.needsOwnerApproval = false,
    this.approvalReason,
  });

  final String code;
  final String customerName;
  final String initials;
  InvoiceStage stage;
  final int total;
  int paidAmount;
  final int qtyPcs;
  final int colorCount;
  final String? deadlineLabel;
  String? shippedLabel;
  final int profit;
  final double marginPct;
  String? courier;
  bool needsOwnerApproval;
  final String? approvalReason;

  int get remaining => (total - paidAmount) < 0 ? 0 : total - paidAmount;

  int get doneSteps => switch (stage) {
        InvoiceStage.draft => 0,
        InvoiceStage.waitingDp => 1,
        InvoiceStage.processing => 2,
        InvoiceStage.shipped => 4,
        InvoiceStage.paid => 5,
      };
}

// ───────────────────────── Produksi (Kapasitas Jam) ─────────────────────────

enum ProdTaskStatus { done, inProgress, waitingDp, overflow }

class ProductionTaskItem {
  ProductionTaskItem({
    required this.code,
    required this.productLabel,
    required this.customerName,
    required this.qty,
    required this.status,
    required this.screenHours,
    required this.printHours,
    this.isNewLogo = false,
    this.operatorName = 'Rafka',
    this.timeRange,
    this.rejectCount = 0,
    this.extraPrinted = 0,
    this.lateReason,
    this.urgent = false,
  });

  final String code;
  final String productLabel;
  final String customerName;
  final int qty;
  ProdTaskStatus status;
  double screenHours;
  final double printHours;
  bool isNewLogo;
  final String operatorName;
  final String? timeRange;
  int rejectCount;
  int extraPrinted;
  String? lateReason;
  bool urgent;

  double get totalHours => screenHours + printHours;
}

class WorkDaySchedule {
  WorkDaySchedule({
    required this.shortDay,
    required this.dateLabel,
    required this.fullDateLabel,
    required this.usedHours,
    required this.capacityHours,
    this.isOvertime = false,
  });

  final String shortDay;
  String dateLabel;
  final String fullDateLabel;
  double usedHours;
  double capacityHours;
  bool isOvertime;

  double get ratio => capacityHours <= 0 ? 0 : (usedHours / capacityHours).clamp(0.0, 1.0);
  double get remainingHours => (capacityHours - usedHours) < 0 ? 0 : capacityHours - usedHours;
}

// ───────────────────────── Cashflow & Piutang ─────────────────────────

class CashEntry {
  CashEntry({
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.isIn,
    this.codeRef,
    this.isShipping = false,
  });

  final String title;
  final String subtitle;
  final int amount;
  final bool isIn;
  final String? codeRef;
  final bool isShipping;
}

class CustomerReceivable {
  CustomerReceivable({
    required this.customerName,
    required this.initials,
    required this.invoiceCode,
    required this.termLabel,
    required this.totalAmount,
    required this.paidAmount,
    this.phone = '0812-9000-1122',
  });

  final String customerName;
  final String initials;
  final String invoiceCode;
  final String termLabel;
  final int totalAmount;
  int paidAmount;
  final String phone;

  int get remaining => (totalAmount - paidAmount) < 0 ? 0 : totalAmount - paidAmount;
  double get paidRatio => totalAmount == 0 ? 0 : (paidAmount / totalAmount).clamp(0.0, 1.0);
}

// ───────────────────────── State aplikasi ─────────────────────────

class AppState extends ChangeNotifier {
  AppState() {
    final now = DateTime.now();
    pos.addAll([
      PurchaseOrder(
        code: 'PO/IPL/2610/004',
        vendor: plastikJaya,
        created: DateTime(2026, 10, 14),
        stage: PoStage.sent,
        leadDaysLabel: 'Lead time 3 hari',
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
        extraCost: 75000,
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

    invoices.addAll([
      SalesInvoice(
        code: 'IN/IPL/10/26/0012',
        customerName: 'Kumintang Coffee',
        initials: 'KC',
        stage: InvoiceStage.processing,
        total: 5550000,
        paidAmount: 2775000,
        qtyPcs: 5000,
        colorCount: 2,
        deadlineLabel: 'Deadline Sab 24 Okt',
        profit: 1080000,
        marginPct: 0.195,
      ),
      SalesInvoice(
        code: 'IN/IPL/10/26/0011',
        customerName: 'Kedai Teh Senja',
        initials: 'KS',
        stage: InvoiceStage.waitingDp,
        total: 960000,
        paidAmount: 0,
        qtyPcs: 2000,
        colorCount: 1,
        profit: 192000,
        marginPct: 0.20,
      ),
      SalesInvoice(
        code: 'IN/IPL/10/26/0010',
        customerName: 'Bakmi Rumahan',
        initials: 'BR',
        stage: InvoiceStage.paid,
        total: 2400000,
        paidAmount: 2400000,
        qtyPcs: 2000,
        colorCount: 1,
        shippedLabel: 'Dikirim 19 Okt',
        courier: 'Diambil sendiri',
        profit: 512000,
        marginPct: 0.213,
      ),
      SalesInvoice(
        code: 'IN/IPL/10/26/0009',
        customerName: 'Toko Kopi Jowkowee',
        initials: 'TJ',
        stage: InvoiceStage.draft,
        total: 7250000,
        paidAmount: 0,
        qtyPcs: 5000,
        colorCount: 2,
        deadlineLabel: 'Deadline Sen 26 Okt',
        profit: 1392000,
        marginPct: 0.192,
        needsOwnerApproval: true,
        approvalReason: 'Margin khusus & MOQ tutup',
      ),
    ]);

    productionTasks.addAll([
      ProductionTaskItem(
        code: 'PRD-118',
        productLabel: 'PET 12oz · 2.000 pcs',
        customerName: 'Bakmi Rumahan',
        qty: 2000,
        status: ProdTaskStatus.done,
        screenHours: 1,
        printHours: 2,
        timeRange: '08.00–11.00',
        operatorName: 'Rafka',
        rejectCount: 12,
      ),
      ProductionTaskItem(
        code: 'PRD-119',
        productLabel: 'PP Inject 14oz · 5.000 pcs',
        customerName: 'Kumintang Coffee',
        qty: 5000,
        status: ProdTaskStatus.inProgress,
        screenHours: 2,
        printHours: 5,
        isNewLogo: true,
        operatorName: 'Iqbal',
      ),
      ProductionTaskItem(
        code: 'PRD-120',
        productLabel: 'Paper Bowl 500ml · 1.000',
        customerName: 'Kedai Teh Senja',
        qty: 1000,
        status: ProdTaskStatus.waitingDp,
        screenHours: 1,
        printHours: 2,
      ),
      ProductionTaskItem(
        code: 'PRD-121',
        productLabel: 'PP Inject 16oz · 3.000',
        customerName: 'Toko Kopi Jowkowee',
        qty: 3000,
        status: ProdTaskStatus.overflow,
        screenHours: 1,
        printHours: 3,
      ),
    ]);

    workDays.addAll([
      WorkDaySchedule(shortDay: 'Kam', dateLabel: '22 Okt', fullDateLabel: 'Kamis, 22 Okt', usedHours: 6.5, capacityHours: 10),
      WorkDaySchedule(shortDay: 'Jum', dateLabel: '23 Okt', fullDateLabel: 'Jumat, 23 Okt', usedHours: 9.0, capacityHours: 10),
      WorkDaySchedule(shortDay: 'Sab', dateLabel: 'lembur 4j', fullDateLabel: 'Sabtu, 24 Okt (Lembur)', usedHours: 2.0, capacityHours: 4, isOvertime: true),
      WorkDaySchedule(shortDay: 'Sen', dateLabel: '26 Okt', fullDateLabel: 'Senin, 26 Okt', usedHours: 3.0, capacityHours: 10),
      WorkDaySchedule(shortDay: 'Sel', dateLabel: '27 Okt', fullDateLabel: 'Selasa, 27 Okt', usedHours: 0.0, capacityHours: 10),
    ]);

    cashEntries.addAll([
      CashEntry(
        title: 'DP Kumintang Coffee',
        subtitle: 'BCA Utama',
        codeRef: 'IN/IPL/10/26/0012',
        amount: 2775000,
        isIn: true,
      ),
      CashEntry(
        title: 'Jasa sablon Iqbal',
        subtitle: 'Otomatis dari tugas PRD-118',
        amount: 70000,
        isIn: false,
      ),
      CashEntry(
        title: 'Ongkir pesanan',
        subtitle: 'Bakmi Rumahan · Tunai',
        amount: 45000,
        isIn: false,
        isShipping: true,
      ),
    ]);

    receivables.addAll([
      CustomerReceivable(
        customerName: 'Kumintang Coffee',
        initials: 'KC',
        invoiceCode: 'IN/IPL/10/26/0012',
        termLabel: 'Tempo 7 hari · jatuh tempo 29 Okt',
        totalAmount: 5550000,
        paidAmount: 2775000,
      ),
      CustomerReceivable(
        customerName: 'Kedai Teh Senja',
        initials: 'KS',
        invoiceCode: 'IN/IPL/10/26/0011',
        termLabel: 'Menunggu DP 50% sebelum produksi',
        totalAmount: 960000,
        paidAmount: 0,
      ),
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
  final invoices = <SalesInvoice>[];
  final productionTasks = <ProductionTaskItem>[];
  final workDays = <WorkDaySchedule>[];
  final cashEntries = <CashEntry>[];
  final receivables = <CustomerReceivable>[];

  int cashBalance = 14210000;
  int cashInMonth = 31200000;
  int cashOutMonth = 22800000;
  int sablonTariffPcs = 35;

  // ── Firebase Auth & Cloud Firestore Sync State ──
  bool firebaseConnected = false;
  bool isSyncing = false;
  String syncStatusLabel = 'Offline-First (Lokal Aktif)';
  DateTime? lastSyncedAt;

  String get currentUserEmail => FirebaseAuthManager.getCurrentUserEmail();
  UserRole get currentUserRole => FirebaseAuthManager.currentCachedRole;
  bool get isOwnerAccount => FirebaseAuthManager.isOwner();

  Future<void> initFirebaseAndSync() async {
    try {
      await FirebaseAuthManager.getCurrentRole();
      firebaseConnected = true;
      syncStatusLabel = FirebaseAuthManager.isLoggedIn()
          ? 'Terhubung · ${FirebaseAuthManager.getCurrentUserEmail()}'
          : 'Siap Sinkron · Cloud indopack-lestari';
      lastSyncedAt = DateTime.now();
    } catch (_) {
      firebaseConnected = false;
      syncStatusLabel = 'Mode Lokal (Offline-First)';
    }
    notifyListeners();
  }

  Future<void> switchRole(UserRole role) async {
    await FirebaseAuthManager.setCurrentRole(role);
    notifyListeners();
  }

  Future<String> signInCloud(String email, String password) async {
    isSyncing = true;
    notifyListeners();
    try {
      await FirebaseAuthManager.signIn(email, password);
      firebaseConnected = true;
      lastSyncedAt = DateTime.now();
      syncStatusLabel = 'Tersinkron · ${FirebaseAuthManager.getCurrentUserEmail()}';
      return 'Login berhasil sebagai ${FirebaseAuthManager.getCurrentUserEmail()} (${currentUserRole.displayName})';
    } catch (e) {
      // Mode simulasi/offline bila kredensial diuji lokal
      FirebaseAuthManager.testEmailOverride = email.trim();
      await FirebaseAuthManager.setCurrentRole(
        FirebaseAuthManager.determineRoleForEmail(email.trim()),
      );
      lastSyncedAt = DateTime.now();
      syncStatusLabel = 'Sesi Lokal · ${email.trim()}';
      return 'Sesi aktif sebagai ${email.trim()} (${currentUserRole.displayName})';
    } finally {
      isSyncing = false;
      notifyListeners();
    }
  }

  Future<void> signOutCloud() async {
    await FirebaseAuthManager.signOut();
    syncStatusLabel = 'Mode Tamu (Guest)';
    notifyListeners();
  }

  /// Sinkronisasi perubahan stok secara delta atomik ke Firestore (`FieldValue.increment`).
  Future<void> syncStockDelta(StockItem item, int deltaQty) async {
    final entity = ProductEntity(
      kodeBarang: item.code,
      namaBarang: item.name,
      material: item.material,
      warna: item.color,
      ukuran: item.size,
      stockQty: item.stock + deltaQty,
      kategori: item.isLid ? 'TUTUP' : 'BODY',
      reorderPoint: item.minStock,
      hargaBeli: item.cost.toDouble(),
      hargaJual: item.price.toDouble(),
      harga: item.price.toDouble(),
    );
    await FirestoreSyncManager.syncProduct(entity, deltaQty);
    lastSyncedAt = DateTime.now();
    notifyListeners();
  }

  final customers = <Customer>[
    const Customer(
      name: 'Toni Akbar',
      business: 'Toko Kopi Jowkowee',
      branch: 'Tangerang',
      termDays: 7,
      logoFile: 'logo-jowkowee.png',
      isNewLogo: false,
      leftoverCups: 80,
      defaultColors: ['Merah', 'Hitam'],
    ),
    const Customer(
      name: 'Reza Pratama',
      business: 'Kumintang Coffee',
      branch: 'Serpong',
      termDays: 7,
      logoFile: 'logo-kumintang.png',
      isNewLogo: true,
      leftoverCups: 150,
      defaultColors: ['Hitam', 'Emas'],
    ),
    const Customer(
      name: 'Sari Wulandari',
      business: 'Kedai Teh Senja',
      branch: 'Pamulang',
      termDays: 14,
      logoFile: 'logo-senja.png',
      isNewLogo: false,
      leftoverCups: 40,
      defaultColors: ['Hitam'],
    ),
    const Customer(
      name: 'Hendra Wijaya',
      business: 'Bakmi Rumahan',
      branch: 'BSD',
      termDays: 0,
      logoFile: 'logo-bakmi.png',
      isNewLogo: false,
      leftoverCups: 0,
      defaultColors: ['Merah'],
    ),
  ];

  final lids = const <Lid>[
    Lid(code: 'CAP-FLIP-PPI-WHT', name: 'Cap Flip', color: 'White', stock: 9000, reserved: 5000, price: 150, cost: 100),
    Lid(code: 'CAP-DOME-PET-BNG', name: 'Cap Dome', color: 'Bening', stock: 4200, reserved: 0, price: 200, cost: 135),
    Lid(code: 'CAP-SEAL-PPI-BNG', name: 'Cap Datar', color: 'Bening', stock: 0, reserved: 0, price: 120, cost: 80),
  ];

  final stock = const <StockItem>[
    StockItem(
      code: 'PP-PPI12-F-BNG',
      name: 'PP Inject 12 oz Bening',
      material: 'PPI',
      color: 'Bening',
      size: '12 oz',
      stock: 18000,
      reserved: 900,
      minStock: 2000,
      price: 1300,
      cost: 1050,
      lidFits: true,
    ),
    StockItem(
      code: 'PP-PPI12-O-BNG',
      name: 'PP Inject 12 oz Oval',
      material: 'PPI',
      color: 'Bening',
      size: '12 oz',
      stock: 900,
      reserved: 0,
      minStock: 2000,
      suggestedPoDus: 3,
      price: 1350,
      cost: 1080,
      lidFits: true,
    ),
    StockItem(
      code: 'PET-12-DT-BNG',
      name: 'PET 12 oz Datar',
      material: 'PET',
      color: 'Bening',
      size: '12 oz',
      stock: 0,
      reserved: 0,
      inPo: 2000,
      minStock: 1000,
      suggestedPoDus: 2,
      price: 900,
      cost: 700,
      lidFits: true,
    ),
    StockItem(
      code: 'CAP-FLIP-PPI-WHT',
      name: 'Cap Flip 95mm White',
      material: 'Tutup',
      color: 'White',
      size: '95 mm',
      stock: 9000,
      reserved: 5000,
      minStock: 2000,
      price: 150,
      cost: 100,
      isLid: true,
    ),
    StockItem(
      code: 'PP-PPI16-F-BNG',
      name: 'PP Inject 16 oz',
      material: 'PPI',
      color: 'Bening',
      size: '16 oz',
      stock: 12500,
      reserved: 3000,
      minStock: 2000,
      price: 1500,
      cost: 1190,
      lidFits: true,
    ),
    StockItem(
      code: 'PB-500-WHT',
      name: 'Paper Bowl 500ml',
      material: 'Paper',
      color: 'White',
      size: '500 ml',
      stock: 6000,
      reserved: 1000,
      minStock: 1000,
      price: 1200,
      cost: 950,
    ),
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

  /// Nomor Invoice berikutnya, mis. IN/IPL/10/26/0013.
  String nextInvoiceCode() {
    var n = 12 + invoices.length;
    return 'IN/IPL/10/26/${n.toString().padLeft(4, '0')}';
  }

  void addCashEntry(CashEntry entry) {
    cashEntries.insert(0, entry);
    if (entry.isIn) {
      cashBalance += entry.amount;
      cashInMonth += entry.amount;
    } else {
      cashBalance -= entry.amount;
      cashOutMonth += entry.amount;
    }
    notifyListeners();
  }

  void touch() => notifyListeners();
}

final app = AppState();
