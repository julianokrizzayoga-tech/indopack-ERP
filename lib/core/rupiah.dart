// I5 (P3-5): Tipe integer [Rupiah] untuk aritmetika nominal rupiah bebas error floating-point.
// Konversi ke/dari double tetap disediakan agar kompatibel dengan schema Firestore yang sudah berjalan.
typedef Rupiah = int;

/// Membulatkan angka (double/int) menjadi [Rupiah] terdekat.
Rupiah keRupiah(num nilai) => nilai.round();

/// Mengurai nilai rupiah dari dokumen Firestore (`int`, `double`, `String`, atau `null`) secara aman.
Rupiah rupiahDariFirestore(Object? raw) {
  if (raw == null) return 0;
  if (raw is int) return raw;
  if (raw is num) return raw.round();
  if (raw is String) {
    final d = double.tryParse(raw.trim());
    return d == null ? 0 : d.round();
  }
  return 0;
}

/// Mengonversi [Rupiah] kembali ke `double` untuk antarmuka/ekspor yang masih memakai double.
double rupiahKeDouble(Rupiah r) => r.toDouble();
