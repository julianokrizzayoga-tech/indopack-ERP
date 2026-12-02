final _labelBundling = RegExp(
  r'\b(?:bundling(?:[\s-]+cup)?|bundle[\s-]+cup)\b',
  caseSensitive: false,
);

/// Rapikan label cetak tanpa mengubah nama barang yang tersimpan di invoice.
String labelBarangFaktur(String nama, {String kode = ''}) {
  if (nama.trim().isNotEmpty && !_labelBundling.hasMatch(nama)) return nama;
  final bersih = nama
      .replaceAll(_labelBundling, '')
      .replaceAll(RegExp(r'\(\s*\)|\[\s*\]'), '')
      .replaceAll(RegExp(r'\s{2,}'), ' ')
      .replaceAll(RegExp(r'^[\s:·/–—-]+|[\s:·/–—-]+$'), '');
  if (bersih.isNotEmpty) return bersih;
  return kode.trim().isEmpty || _labelBundling.hasMatch(kode) ? 'Barang' : kode.trim();
}
