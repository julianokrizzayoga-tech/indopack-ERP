part of '../main.dart';

int _vendorDebt(Vendor v) => app.pos
    .where((p) => p.vendor == v && !p.paid && (p.stage == PoStage.received || p.stage == PoStage.invoiced))
    .fold(0, (s, p) => s + p.payable);

int _vendorActive(Vendor v) =>
    app.pos.where((p) => p.vendor == v && (p.stage == PoStage.draft || p.stage == PoStage.sent)).length;

// ═════════════════════════ Daftar supplier ═════════════════════════

class SupplierListScreen extends StatelessWidget {
  const SupplierListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: app,
      builder: (context, _) => SoftPage(
        title: 'Supplier',
        subtitle: '${app.vendors.length} vendor terdaftar',
        bottomInset: 130,
        actions: [
          IconButton(
            tooltip: 'Tambah supplier',
            icon: const Icon(Icons.person_add_alt_rounded),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const TambahSupplierScreen())),
          ),
        ],
        children: [
          for (var i = 0; i < app.vendors.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Entrance(index: i, child: _VendorCard(vendor: app.vendors[i])),
            ),
        ],
      ),
    );
  }
}

class _VendorCard extends StatelessWidget {
  const _VendorCard({required this.vendor});
  final Vendor vendor;

  @override
  Widget build(BuildContext context) {
    final debt = _vendorDebt(vendor);
    return Panel(
      padding: EdgeInsets.zero,
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => VendorDetailScreen(vendor: vendor))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // "Foto" kartu: blok gradien dengan inisial besar
          Container(
            height: 120,
            decoration: const BoxDecoration(gradient: GK.redGradient),
            child: Stack(
              children: [
                Positioned(
                  right: -10,
                  bottom: -34,
                  child: Text(vendor.initials,
                      style: const TextStyle(color: Color(0x26FFFFFF), fontSize: 120, fontWeight: FontWeight.w800, height: 1)),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                        alignment: Alignment.center,
                        child: Text(vendor.initials, style: const TextStyle(color: GK.brand, fontWeight: FontWeight.w800, fontSize: 16)),
                      ),
                      const Spacer(),
                      Text(vendor.category, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
                Positioned(
                  top: 12,
                  right: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(99)),
                    child: Text('${_vendorActive(vendor)} PO aktif',
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(vendor.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 6),
                      Wrap(spacing: 6, runSpacing: 6, children: [
                        Pill.sky('Tempo ${vendor.termDays} hr', icon: Icons.schedule_rounded),
                        Pill.gray('${vendor.prices.length} barang', icon: Icons.inventory_2_outlined),
                      ]),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(debt == 0 ? 'Rp 0' : rpRingkas(debt),
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: debt > 0 ? GK.brand : GK.ink)),
                    const Text('utang', style: TextStyle(fontSize: 12, color: GK.muted)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ═════════════════════════ Detail vendor ═════════════════════════

class VendorDetailScreen extends StatefulWidget {
  const VendorDetailScreen({super.key, required this.vendor});
  final Vendor vendor;

  @override
  State<VendorDetailScreen> createState() => _VendorDetailScreenState();
}

class _VendorDetailScreenState extends State<VendorDetailScreen> {
  int _tab = 1;

  @override
  Widget build(BuildContext context) {
    final v = widget.vendor;
    final top = MediaQuery.of(context).padding.top;
    final history = app.pos.where((p) => p.vendor == v).toList();
    final debt = _vendorDebt(v);

    Widget infoBox(String value, String label) => Expanded(
          child: Panel(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
            child: Column(children: [
              Text(value,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: GK.brand)),
              const SizedBox(height: 2),
              Text(label, style: const TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
            ]),
          ),
        );

    return Scaffold(
      backgroundColor: GK.ground,
      bottomNavigationBar: BottomBar(
        child: Row(
          children: [
            Tooltip(
              message: 'Chat WhatsApp',
              child: SizedBox(
                width: 54,
                height: 54,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(54, 54)),
                  onPressed: () => toast(context, 'Membuka WhatsApp ${v.phone}'),
                  child: const Icon(Icons.chat_outlined),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => BuatPoScreen(vendor: v))),
                icon: const Icon(Icons.add_shopping_cart_rounded),
                label: const Text('Buat PO'),
              ),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          // Header merah besar
          Container(
            height: 250 + top,
            decoration: const BoxDecoration(gradient: GK.redGradient),
            padding: EdgeInsets.fromLTRB(4, top + 4, 8, 48),
            child: Stack(
              children: [
                Positioned(
                  right: -6,
                  bottom: -40,
                  child: Text(v.initials,
                      style: const TextStyle(color: Color(0x1FFFFFFF), fontSize: 180, fontWeight: FontWeight.w800, height: 1)),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      IconButton(
                        tooltip: 'Kembali',
                        color: Colors.white,
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Ubah data vendor',
                        color: Colors.white,
                        onPressed: () => toast(context, 'Ubah vendor: [BELUM DIDESAIN]'),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                    ]),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.only(left: 16),
                      child: Container(
                        width: 64,
                        height: 64,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                        child: Text(v.initials, style: const TextStyle(color: GK.brand, fontSize: 24, fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // Lembar putih yang menimpa header
          Transform.translate(
            offset: const Offset(0, -32),
            child: Container(
              decoration: const BoxDecoration(
                color: GK.ground,
                borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
              ),
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Entrance(
                    index: 0,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(v.name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                                Text(v.category, style: const TextStyle(color: GK.muted)),
                              ],
                            ),
                          ),
                          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            Text(rpRingkas(debt), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: GK.brand)),
                            const Text('utang', style: TextStyle(fontSize: 12, color: GK.muted)),
                          ]),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Entrance(
                    index: 1,
                    child: Row(children: [
                      infoBox('${v.termDays} hari', 'Termin'),
                      const SizedBox(width: 10),
                      infoBox('${v.prices.isEmpty ? '-' : v.prices.first.leadDays} hari', 'Kirim'),
                      const SizedBox(width: 10),
                      infoBox('${_vendorActive(v)}', 'PO aktif'),
                    ]),
                  ),
                  const SizedBox(height: 20),
                  Entrance(
                    index: 2,
                    child: ChipToggle<int>(
                      value: _tab,
                      onChanged: (i) => setState(() => _tab = i),
                      items: const [(0, 'Kontak'), (1, 'Harga'), (2, 'Riwayat')],
                    ),
                  ),
                  const SizedBox(height: 16),
                  KeyedSubtree(
                    key: ValueKey(_tab),
                    child: switch (_tab) {
                      0 => _contact(v),
                      1 => _prices(v),
                      _ => _history(history),
                    },
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _contact(Vendor v) => Entrance(
        index: 0,
        child: Panel(
          leaf: 48,
          child: Column(children: [
            KV('PIC', v.pic, icon: Icons.person_outline_rounded),
            KV('WhatsApp', v.phone, icon: Icons.chat_outlined),
            KV('Alamat', v.address, icon: Icons.place_outlined),
            KV('NPWP', v.npwp, icon: Icons.badge_outlined),
            KV('Rekening', v.bank, icon: Icons.account_balance_outlined),
          ]),
        ),
      );

  Widget _prices(Vendor v) => Column(children: [
        for (var i = 0; i < v.prices.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Entrance(
              index: i,
              child: Panel(
                leaf: 40,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: Text(v.prices[i].name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800))),
                        Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: Text.rich(TextSpan(children: [
                            TextSpan(
                                text: rp(v.prices[i].pricePcs),
                                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: GK.brand)),
                            const TextSpan(text: ' /pcs', style: TextStyle(fontSize: 12, color: GK.muted)),
                          ])),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      Pill.sky('Min. ${v.prices[i].minOrderDus} dus', icon: Icons.inventory_2_outlined),
                      Pill.sky('Kirim ${v.prices[i].leadDays} hari', icon: Icons.local_shipping_outlined),
                      Pill.gray('Update ${tglPendek(v.prices[i].updated)}'),
                    ]),
                  ],
                ),
              ),
            ),
          ),
      ]);

  Widget _history(List<PurchaseOrder> history) {
    Widget status(PurchaseOrder p) => p.paid ? const Pill('Lunas', icon: Icons.check_rounded) : switch (p.stage) {
          PoStage.draft => const Pill.gray('Draft'),
          PoStage.sent => const Pill.brand('Di vendor'),
          PoStage.received => const Pill.amber('Menunggu faktur'),
          PoStage.invoiced => const Pill('Faktur lengkap'),
        };
    return Column(children: [
      for (var i = 0; i < history.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Entrance(
            index: i,
            child: Panel(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(history[i].code, style: mono(size: 13, color: GK.brandDeep)),
                        const SizedBox(height: 4),
                        Text(
                          '${tgl(history[i].created)} · ${rp(history[i].stage.index >= 2 ? history[i].payable : history[i].orderTotal)}',
                          style: const TextStyle(fontSize: 13, color: GK.muted),
                        ),
                      ],
                    ),
                  ),
                  status(history[i]),
                ],
              ),
            ),
          ),
        ),
    ]);
  }
}
