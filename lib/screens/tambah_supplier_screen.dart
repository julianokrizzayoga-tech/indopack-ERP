part of '../main.dart';

class TambahSupplierScreen extends StatefulWidget {
  const TambahSupplierScreen({super.key});

  @override
  State<TambahSupplierScreen> createState() => _TambahSupplierScreenState();
}

class _TambahSupplierScreenState extends State<TambahSupplierScreen> {
  final _name = TextEditingController();
  final _category = TextEditingController();
  final _pic = TextEditingController();
  final _wa = TextEditingController();
  final _address = TextEditingController();
  final _npwp = TextEditingController();
  final _bank = TextEditingController();
  int _term = 30;
  bool _tried = false;

  static const _terms = [(0, 'Tunai'), (7, '7 hari'), (14, '14 hari'), (30, '30 hari'), (45, '45 hari')];

  @override
  void dispose() {
    for (final c in [_name, _category, _pic, _wa, _address, _npwp, _bank]) {
      c.dispose();
    }
    super.dispose();
  }

  String _initials() {
    final v = Vendor(name: _name.text.trim().isEmpty ? 'Supplier Baru' : _name.text.trim(), category: '', termDays: 0, prices: const []);
    return v.initials.isEmpty ? 'SB' : v.initials;
  }

  void _save() {
    setState(() => _tried = true);
    if (_name.text.trim().isEmpty || _wa.text.trim().isEmpty) return;
    String or(TextEditingController c, String ph) => c.text.trim().isEmpty ? ph : c.text.trim();
    final v = Vendor(
      name: _name.text.trim(),
      category: or(_category, 'Supplier'),
      termDays: _term,
      prices: const [],
      pic: or(_pic, '[NAMA PIC]'),
      phone: '+62 ${_wa.text.trim()}',
      address: or(_address, '[ALAMAT VENDOR]'),
      npwp: or(_npwp, '[NPWP]'),
      bank: or(_bank, '[BANK · NO. REK]'),
    );
    app.vendors.add(v);
    app.touch();
    Navigator.of(context).pop();
    toast(context, '${v.name} ditambahkan');
  }

  Widget _field(TextEditingController c, String label,
      {IconData? icon, String? hint, String? prefix, TextInputType? type, int lines = 1, String? error}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        keyboardType: type,
        maxLines: lines,
        onChanged: (_) => setState(() {}),
        textCapitalization: type == null ? TextCapitalization.words : TextCapitalization.none,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          prefixText: prefix,
          prefixIcon: icon == null ? null : Icon(icon),
          errorText: error,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final nameErr = _tried && _name.text.trim().isEmpty ? 'Nama usaha wajib diisi' : null;
    final waErr = _tried && _wa.text.trim().isEmpty ? 'Nomor WhatsApp wajib, dipakai untuk kirim PO' : null;
    return SoftPage(
      title: 'Supplier baru',
      subtitle: 'Data vendor untuk PO & utang',
      leading: const BackBtn(),
      bottomBar: BottomBar(
        child: Row(
          children: [
            Expanded(child: OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Batal'))),
            const SizedBox(width: 12),
            Expanded(flex: 2, child: FilledButton(onPressed: _save, child: const Text('Simpan supplier'))),
          ],
        ),
      ),
      children: [
        // Kartu pratinjau yang ikut berubah saat mengetik
        Entrance(
          index: 0,
          child: Panel(
            gradient: GK.redGradient,
            leaf: 68,
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Container(
                  width: 60,
                  height: 60,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                  child: Text(_initials(), style: const TextStyle(color: GK.brand, fontSize: 22, fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_name.text.trim().isEmpty ? 'Nama supplier' : _name.text.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
                      Text(_category.text.trim().isEmpty ? 'Kategori barang' : _category.text.trim(),
                          style: const TextStyle(color: GK.onBrand, fontSize: 13)),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(color: const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(99)),
                        child: Text(_term == 0 ? 'Bayar tunai' : 'Tempo $_term hari',
                            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const Entrance(index: 1, child: TitleView('Identitas')),
        Entrance(
          index: 2,
          child: Panel(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Column(children: [
              _field(_name, 'Nama usaha', icon: Icons.storefront_outlined, hint: 'mis. CV Plastik Jaya', error: nameErr),
              _field(_category, 'Kategori barang', icon: Icons.category_outlined, hint: 'mis. Supplier cup & tutup'),
            ]),
          ),
        ),
        const Entrance(index: 3, child: TitleView('Kontak')),
        Entrance(
          index: 4,
          child: Panel(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Column(children: [
              _field(_pic, 'Nama PIC', icon: Icons.person_outline_rounded),
              _field(_wa, 'WhatsApp', icon: Icons.chat_outlined, prefix: '+62 ', type: TextInputType.phone, error: waErr),
              _field(_address, 'Alamat', icon: Icons.place_outlined, lines: 2),
            ]),
          ),
        ),
        const Entrance(index: 5, child: TitleView('Pembayaran')),
        Entrance(
          index: 6,
          child: Panel(
            leaf: 48,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Termin default', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                ChipToggle<int>(value: _term, onChanged: (v) => setState(() => _term = v), items: _terms),
                const SizedBox(height: 16),
                _field(_npwp, 'NPWP (opsional)', icon: Icons.badge_outlined, type: TextInputType.number),
                _field(_bank, 'Bank & nomor rekening', icon: Icons.account_balance_outlined, hint: 'mis. BCA 123 456 7890'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline_rounded, size: 18, color: GK.muted),
            SizedBox(width: 8),
            Expanded(
              child: Text('Daftar harga barang bisa ditambahkan setelah supplier tersimpan, dari halaman detail supplier.',
                  style: TextStyle(fontSize: 13, color: GK.muted, height: 1.45)),
            ),
          ],
        ),
      ],
    );
  }
}
