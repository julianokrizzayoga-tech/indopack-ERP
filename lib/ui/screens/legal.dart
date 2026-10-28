// Kebijakan privasi & syarat penggunaan di dalam app = PrivacyPolicyScreen.kt / TermsOfUseScreen.kt Kotlin.
// Teks sama, fakta teknis disesuaikan ke app Flutter (Hive, tanpa scan barcode, nama Indopack Lestari).
import 'package:flutter/material.dart';

import '../kit.dart';

const _privasi = [
  ('Pendahuluan',
      'Kebijakan Privasi ini menjelaskan bagaimana aplikasi Indopack Lestari ("Aplikasi", "kami") mengumpulkan, menggunakan, dan melindungi informasi Anda saat menggunakan layanan kami.\n\nDengan menggunakan Aplikasi ini, Anda menyetujui pengumpulan dan penggunaan informasi sesuai dengan kebijakan ini.'),
  ('Informasi yang Dikumpulkan',
      'Aplikasi ini mengumpulkan dan menyimpan informasi operasional bisnis gudang berikut SECARA LOKAL di perangkat Anda:\n\n'
          '• Data Perusahaan: Nama perusahaan, alamat gudang/kantor, informasi rekening bank.\n'
          '• Data Pelanggan: Nama pelanggan/toko, alamat kirim, kontak WhatsApp/telepon PIC.\n'
          '• Data Invoice & Transaksi: Nomor invoice, tanggal, rincian produk, kuantiti pesanan, diskon, ongkir, termin pembayaran, dan bukti pembayaran.\n'
          '• Data Produk/Item: Kode barang, nama kemasan/cup, kategori, stok fisik, variasi sablon, dan skema harga bertingkat (B2B/retail).\n'
          '• Data Surat Jalan & Logistik: Nomor surat jalan, ekspedisi, nama supir, nopol armada, dan status pengiriman barang.\n\n'
          'PENTING: Seluruh data operasional disimpan pada database internal perangkat Anda dan hanya disinkronkan ke Cloud Firestore proyek resmi internal Anda sesuai hak akses multi-peran (Super Admin, Akuntan, Operator). Data Anda TIDAK PERNAH dijual atau dikirimkan ke pihak ketiga manapun.'),
  ('Penggunaan Informasi',
      'Informasi yang Anda masukkan digunakan untuk keperluan operasional langsung:\n\n'
          '• Membuat dan menerbitkan invoice penjualan resmi serta tanda terima.\n'
          '• Menghasilkan dokumen cetak Surat Jalan dan Invoice dalam format PDF.\n'
          '• Menyimpan riwayat mutasi stok gudang dan arus kas (cashflow).\n'
          '• Export rekapitulasi data pesanan dan piutang ke format Excel (XLSX).\n'
          '• Menghitung perkiraan jadwal pengiriman dan antrean kapasitas sablon harian.\n\n'
          'Kami TIDAK menggunakan data Anda untuk:\n'
          '• Iklan atau marketing pihak luar\n'
          '• Dijual ke pihak ketiga manapun\n'
          '• Pelacakan (analytics / tracker) komersial\n'
          '• Tujuan apapun selain fungsi operasional pergudangan dan penjualan IndoPack'),
  ('Penyimpanan Data',
      '• Data disimpan secara lokal di database internal aplikasi (Hive).\n'
          '• Fitur Sinkronisasi Cloud terhubung langsung ke Firebase Firestore instance privat perusahaan untuk kolaborasi multi-perangkat tim internal.\n'
          '• Data lokal dapat dibersihkan saat aplikasi di-uninstall dari perangkat atau melalui menu reset pabrik.\n'
          '• Anda bertanggung jawab secara berkala membuat file Backup melalui menu Backup di Pengaturan untuk mencegah kehilangan data akibat kerusakan fisik perangkat.\n\n'
          'Keamanan Data:\n'
          '• Data disimpan dalam folder penyimpanan internal privat aplikasi.\n'
          '• Aplikasi lain pada perangkat tidak dapat membaca basis data gudang ini secara langsung.\n'
          '• Akses ke data dilindungi oleh autentikasi akun Firebase Auth dengan hierarki otorisasi peran.'),
  ('Izin Aplikasi',
      'Aplikasi memerlukan izin berikut semata-mata untuk kelancaran fungsi kerja:\n\n'
          '• Penyimpanan (Storage): Untuk menyimpan dan membaca berkas invoice PDF, rekapan Excel, serta file backup database.\n'
          '• Kamera (Opsional): Untuk memotret bukti pembayaran, bukti kirim, dan foto produk.\n'
          '• Internet: Diperlukan untuk sinkronisasi realtime multi-device (Firestore) dan login akun. Aplikasi tetap dapat beroperasi secara OFFLINE penuh saat tidak ada jaringan internet.'),
  ('Hak Pengguna',
      'Anda memiliki hak penuh untuk:\n\n'
          '• Mengakses seluruh data stok, invoice, dan transaksi yang tersimpan di aplikasi.\n'
          '• Mengedit atau menghapus data master barang, pelanggan, maupun transaksi kapan saja sesuai kewenangan peran akun.\n'
          '• Menghapus seluruh data dari perangkat melalui menu Reset Total Mode Produksi.\n'
          '• Mengekspor seluruh data ke file format Excel dan arsip backup mandiri tanpa batasan (Vendor Lock-in Free).'),
  ('Perubahan Kebijakan',
      'Kami dapat memperbarui Kebijakan Privasi ini dari waktu ke waktu seiring peningkatan versi aplikasi dan penambahan fitur operasional. Perubahan akan berlaku segera setelah pembaruan aplikasi dirilis. Penggunaan berkelanjutan atas Aplikasi setelah pembaruan merupakan persetujuan Anda terhadap perubahan kebijakan tersebut.'),
];

const _syarat = [
  ('Penerimaan Syarat',
      'Dengan mengunduh, menginstal, atau menggunakan aplikasi Indopack Lestari ("Aplikasi"), Anda menyetujui untuk terikat oleh syarat dan ketentuan penggunaan ini. Jika Anda tidak menyetujui syarat-syarat ini, mohon untuk tidak menggunakan aplikasi.'),
  ('Lisensi Penggunaan',
      'Aplikasi ini dilisensikan kepada Anda, BUKAN dijual. Developer memberikan lisensi terbatas, non-eksklusif, tidak dapat dipindahtangankan untuk:\n\n'
          '• Menggunakan Aplikasi pada perangkat yang Anda miliki atau kontrol\n'
          '• Menggunakan Aplikasi untuk keperluan operasional bisnis internal Anda\n\n'
          'Anda TIDAK diperkenankan untuk:\n'
          '• Menyalin, memodifikasi, atau mendistribusikan Aplikasi secara komersial tanpa izin\n'
          '• Melakukan reverse engineering atau dekompilasi kode sumber\n'
          '• Menjual, menyewakan, atau meminjamkan Aplikasi kepada pihak ketiga\n'
          '• Menggunakan Aplikasi untuk tujuan ilegal atau manipulasi pembukuan pajak yang melanggar hukum'),
  ('Penggunaan yang Diperbolehkan',
      'Aplikasi ini dirancang untuk:\n\n'
          '• Membuat proforma invoice dan invoice penjualan resmi untuk keperluan bisnis kemasan & sablon\n'
          '• Menyimpan data pelanggan, rekanan, dan supplier\n'
          '• Menghasilkan dokumen PDF Invoice dan Surat Jalan\n'
          '• Mengelola stok gudang, mutasi bahan baku, dan antrean sablon cup\n'
          '• Mengelola mutasi kas operasional dan rekonsiliasi piutang\n\n'
          'Anda bertanggung jawab penuh atas:\n'
          '• Keakuratan data yang Anda masukkan (harga, kuantiti, diskon, dan nominal pembayaran)\n'
          '• Kepatuhan terhadap aturan perpajakan yang berlaku atas transaksi Anda\n'
          '• Legalitas penggunaan invoice yang diterbitkan\n'
          '• Backup dan keamanan data lokal Anda'),
  ('Batasan Tanggung Jawab',
      'PENTING - HARAP BACA DENGAN SEKSAMA:\n\n'
          'Aplikasi ini disediakan "SEBAGAIMANA ADANYA" tanpa jaminan apapun, baik tersurat maupun tersirat.\n\n'
          'Developer TIDAK bertanggung jawab atas:\n'
          '• Kehilangan data akibat kerusakan pada sistem operasi perangkat, virus, atau penghapusan aplikasi tanpa backup\n'
          '• Kesalahan perhitungan yang disebabkan oleh input data pengguna yang keliru\n'
          '• Kerugian bisnis atau finansial dari penggunaan aplikasi\n'
          '• Masalah perpajakan atau hukum dari invoice yang diterbitkan\n'
          '• Ketidaksesuaian invoice dengan standar akuntansi tertentu yang berlaku di luar negeri\n\n'
          'BATASAN GANTI RUGI:\n'
          'Dalam keadaan apapun, total kewajiban Developer tidak akan melebihi jumlah yang Anda bayarkan untuk Aplikasi ini.'),
  ('Disclaimer Invoice',
      '• Invoice yang dihasilkan adalah invoice bisnis internal/komersial\n'
          '• BUKAN merupakan faktur pajak resmi e-Faktur dari Direktorat Jenderal Pajak (DJP)\n'
          '• Tidak menggantikan invoice dari software akuntansi enterprise bersertifikasi pajak jika perusahaan Anda PKP dengan audit eksternal khusus\n'
          '• Pengguna wajib menyesuaikan invoice ini dengan peraturan perpajakan yang berlaku bagi badan usaha Anda\n'
          '• Developer tidak memberikan konsultasi perpajakan'),
  ('Hak Kekayaan Intelektual',
      'Seluruh hak cipta, merek dagang, kode sumber, dan hak kekayaan intelektual lainnya dalam Aplikasi adalah milik Developer dan pengembang sistem.\n\n'
          '• Logo, desain, antarmuka, dan kode adalah hak cipta yang dilindungi\n'
          '• Penggunaan tidak memberikan hak kepemilikan software kepada pengguna\n'
          '• Namun, seluruh data invoice, daftar pelanggan, dan rekapan keuangan yang Anda buat tetap sepenuhnya milik Anda'),
  ('Pembaruan Aplikasi',
      'Developer berhak untuk:\n\n'
          '• Memperbarui atau memodifikasi Aplikasi kapan saja untuk optimasi performa dan perbaikan bug\n'
          '• Menambah atau menghapus fitur sesuai arah pengembangan produk\n'
          '• Mengubah syarat & ketentuan ini dari waktu ke waktu\n\n'
          'Pengguna berkelanjutan setelah pembaruan berarti Anda menyetujui perubahan tersebut.'),
  ('Penghentian',
      'Lisensi ini akan berakhir otomatis jika Anda:\n\n'
          '• Melanggar syarat dan ketentuan ini\n'
          '• Menghapus Aplikasi dari perangkat Anda\n'
          '• Menggunakan Aplikasi untuk tujuan penipuan atau kejahatan finansial\n\n'
          'Setelah penghentian, Anda harus menghapus seluruh salinan Aplikasi dari perangkat Anda.'),
  ('Hukum yang Berlaku',
      'Syarat dan Ketentuan ini diatur oleh dan ditafsirkan sesuai dengan hukum Republik Indonesia, tanpa penerapan asas pertentangan hukum (conflict of laws). Setiap perselisihan yang timbul akan diselesaikan melalui musyawarah mufakat, dan jika tidak tercapai akan diselesaikan melalui pengadilan yang berwenang di Indonesia.'),
  ('Keterpisahan',
      'Jika suatu ketentuan dalam Syarat dan Ketentuan ini yang dianggap tidak sah atau tidak dapat dilaksanakan berdasarkan hukum yang berlaku, ketentuan tersebut akan diubah dan ditafsirkan sedemikian rupa agar dapat dilaksanakan sebaik-baiknya, dan ketentuan lainnya akan tetap berlaku penuh.'),
  ('Hubungi Kami',
      'Untuk pertanyaan atau keluhan mengenai Syarat dan Ketentuan ini, silakan hubungi tim administrasi dan pengembang sistem IndoPack Lestari.\n\n'
          'Dengan menggunakan aplikasi ini, Anda menyatakan telah membaca, memahami, dan menyetujui semua syarat dan ketentuan di atas.'),
];

class LegalScreen extends StatelessWidget {
  const LegalScreen(this.jenis, {super.key});

  /// 'privasi' atau 'syarat'
  final String jenis;

  @override
  Widget build(BuildContext context) {
    final privasi = jenis == 'privasi';
    return GkPage(
      title: privasi ? 'Kebijakan privasi' : 'Syarat & ketentuan',
      back: true,
      children: [
        for (final (judul, isi) in privasi ? _privasi : _syarat) ...[
          GkCard(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(judul, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Text(isi, style: const TextStyle(fontSize: 13.5, height: 1.5, color: GK.muted)),
            ]),
          ),
          gap14,
        ],
      ],
    );
  }
}
