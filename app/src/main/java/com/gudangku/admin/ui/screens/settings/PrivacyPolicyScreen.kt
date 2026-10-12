package com.gudangku.admin.ui.screens.settings

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Security
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavController
import com.gudangku.admin.ui.theme.*

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PrivacyPolicyScreen(navController: NavController) {
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f
    val cardBg = if (isDark) CardDark else Color.White
    val borderCol = if (isDark) BorderDark else BorderLight
    val textSecondaryCol = if (isDark) TextSecondary else TextSecondaryLight

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(
                            imageVector = Icons.Default.Security,
                            contentDescription = null,
                            tint = MaterialTheme.colorScheme.onBackground,
                            modifier = Modifier.size(20.dp)
                        )
                        Spacer(modifier = Modifier.width(8.dp))
                        Text(
                            text = "Privacy Policy",
                            style = StitchType.headlineSm.copy(
                                fontSize = 17.sp,
                                fontWeight = FontWeight.Bold,
                                color = MaterialTheme.colorScheme.onBackground
                            )
                        )
                    }
                },
                navigationIcon = {
                    IconButton(onClick = { navController.popBackStack() }) {
                        Icon(
                            imageVector = Icons.AutoMirrored.Filled.ArrowBack,
                            contentDescription = "Kembali",
                            tint = MaterialTheme.colorScheme.onBackground
                        )
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = MaterialTheme.colorScheme.background
                )
            )
        },
        containerColor = MaterialTheme.colorScheme.background
    ) { paddingValues ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(paddingValues)
                .padding(horizontal = 16.dp)
                .verticalScroll(rememberScrollState()),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Spacer(modifier = Modifier.height(2.dp))

            // 1. Pendahuluan
            PolicyCard(cardBg = cardBg, borderCol = borderCol) {
                PolicySectionTitle("Pendahuluan")
                Text(
                    text = "Kebijakan Privasi ini menjelaskan bagaimana aplikasi IndoPackTrack (\"Aplikasi\", \"kami\") mengumpulkan, menggunakan, dan melindungi informasi Anda saat menggunakan layanan kami.\n\nDengan menggunakan Aplikasi ini, Anda menyetujui pengumpulan dan penggunaan informasi sesuai dengan kebijakan ini.",
                    style = StitchType.bodyMd.copy(fontSize = 12.5.sp, color = textSecondaryCol, lineHeight = 19.sp)
                )
            }

            // 2. Informasi yang Dikumpulkan
            PolicyCard(cardBg = cardBg, borderCol = borderCol) {
                PolicySectionTitle("Informasi yang Dikumpulkan")
                Text(
                    text = "Aplikasi ini mengumpulkan dan menyimpan informasi operasional bisnis gudang berikut SECARA LOKAL di perangkat Anda:\n\n" +
                            "• Data Perusahaan: Nama perusahaan, alamat gudang/kantor, informasi rekening bank.\n" +
                            "• Data Pelanggan: Nama pelanggan/toko, alamat kirim, kontak WhatsApp/telepon PIC.\n" +
                            "• Data Invoice & Transaksi: Nomor invoice, tanggal, rincian produk, kuantiti pesanan, diskon, ongkir, termin pembayaran, dan bukti pembayaran.\n" +
                            "• Data Produk/Item: Kode barang, nama kemasan/cup, kategori, stok fisik, variasi sablon, dan skema harga bertingkat (B2B/retail).\n" +
                            "• Data Surat Jalan & Logistik: Nomor surat jalan, ekspedisi, nama supir, nopol armada, dan status pengiriman barang.\n\n" +
                            "PENTING: Seluruh data operasional disimpan pada database internal perangkat Anda (SQLite/Room) dan hanya disinkronkan ke Cloud Firestore proyek resmi internal Anda sesuai hak akses multi-peran (Super Admin, Akuntan, Operator). Data Anda TIDAK PERNAH dijual atau dikirimkan ke pihak ketiga manapun.",
                    style = StitchType.bodyMd.copy(fontSize = 12.5.sp, color = textSecondaryCol, lineHeight = 19.sp)
                )
            }

            // 3. Penggunaan Informasi
            PolicyCard(cardBg = cardBg, borderCol = borderCol) {
                PolicySectionTitle("Penggunaan Informasi")
                Text(
                    text = "Informasi yang Anda masukkan digunakan untuk keperluan operasional langsung:\n\n" +
                            "• Membuat dan menerbitkan invoice penjualan resmi serta tanda terima.\n" +
                            "• Menghasilkan dokumen cetak Surat Jalan dan Invoice dalam format PDF.\n" +
                            "• Menyimpan riwayat mutasi stok gudang dan arus kas (cashflow).\n" +
                            "• Export rekapitulasi data pesanan dan piutang ke format Excel (XLSX).\n" +
                            "• Menghitung perkiraan jadwal pengiriman dan antrean kapasitas sablon harian.\n\n" +
                            "Kami TIDAK menggunakan data Anda untuk:\n" +
                            "• Iklan atau marketing pihak luar\n" +
                            "• Dijual ke pihak ketiga manapun\n" +
                            "• Pelacakan (analytics / tracker) komersial\n" +
                            "• Tujuan apapun selain fungsi operasional pergudangan dan penjualan IndoPack",
                    style = StitchType.bodyMd.copy(fontSize = 12.5.sp, color = textSecondaryCol, lineHeight = 19.sp)
                )
            }

            // 4. Penyimpanan Data
            PolicyCard(cardBg = cardBg, borderCol = borderCol) {
                PolicySectionTitle("Penyimpanan Data")
                Text(
                    text = "• Data disimpan secara lokal menggunakan teknologi SQLite Database (Android Room).\n" +
                            "• Fitur Sinkronisasi Cloud terhubung langsung ke Firebase Firestore instance privat perusahaan untuk kolaborasi multi-perangkat tim internal.\n" +
                            "• Data lokal dapat dibersihkan saat aplikasi di-uninstall dari perangkat atau melalui menu reset pabrik.\n" +
                            "• Anda bertanggung jawab secara berkala membuat file Backup (.ZIP) melalui menu Export Backup di Pengaturan untuk mencegah kehilangan data akibat kerusakan fisik perangkat.\n\n" +
                            "Keamanan Data:\n" +
                            "• Data disimpan dalam folder penyimpanan internal privat aplikasi.\n" +
                            "• Aplikasi lain pada perangkat tidak dapat membaca basis data gudang ini secara langsung.\n" +
                            "• Akses ke data dilindungi oleh autentikasi akun Google / Firebase Auth dengan hierarki otorisasi peran.",
                    style = StitchType.bodyMd.copy(fontSize = 12.5.sp, color = textSecondaryCol, lineHeight = 19.sp)
                )
            }

            // 5. Izin Aplikasi (Permissions)
            PolicyCard(cardBg = cardBg, borderCol = borderCol) {
                PolicySectionTitle("Izin Aplikasi")
                Text(
                    text = "Aplikasi memerlukan izin berikut semata-mata untuk kelancaran fungsi kerja:\n\n" +
                            "• Penyimpanan (Storage): Untuk menyimpan dan membaca berkas invoice PDF, rekapan Excel, serta file arsip ZIP backup database.\n" +
                            "• Kamera (Opsional): Untuk memindai barcode / QR Code pada Surat Jalan dan nomor resi pengiriman.\n" +
                            "• Internet: Diperlukan untuk sinkronisasi realtime multi-device (Firestore) dan login akun. Aplikasi tetap dapat beroperasi secara OFFLINE penuh saat tidak ada jaringan internet.",
                    style = StitchType.bodyMd.copy(fontSize = 12.5.sp, color = textSecondaryCol, lineHeight = 19.sp)
                )
            }

            // 6. Hak Pengguna
            PolicyCard(cardBg = cardBg, borderCol = borderCol) {
                PolicySectionTitle("Hak Pengguna")
                Text(
                    text = "Anda memiliki hak penuh untuk:\n\n" +
                            "• Mengakses seluruh data stok, invoice, dan transaksi yang tersimpan di aplikasi.\n" +
                            "• Mengedit atau menghapus data master barang, pelanggan, maupun transaksi kapan saja sesuai kewenangan peran akun.\n" +
                            "• Menghapus seluruh data dari perangkat melalui menu Reset Total Mode Produksi.\n" +
                            "• Mengekspor seluruh data ke file format Excel dan arsip ZIP mandiri tanpa batasan (Vendor Lock-in Free).",
                    style = StitchType.bodyMd.copy(fontSize = 12.5.sp, color = textSecondaryCol, lineHeight = 19.sp)
                )
            }

            // 7. Perubahan Kebijakan
            PolicyCard(cardBg = cardBg, borderCol = borderCol) {
                PolicySectionTitle("Perubahan Kebijakan")
                Text(
                    text = "Kami dapat memperbarui Kebijakan Privasi ini dari waktu ke waktu seiring peningkatan versi aplikasi dan penambahan fitur operasional. Perubahan akan berlaku segera setelah pembaruan aplikasi dirilis. Penggunaan berkelanjutan atas Aplikasi setelah pembaruan merupakan persetujuan Anda terhadap perubahan kebijakan tersebut.",
                    style = StitchType.bodyMd.copy(fontSize = 12.5.sp, color = textSecondaryCol, lineHeight = 19.sp)
                )
            }

            Spacer(modifier = Modifier.height(24.dp))
        }
    }
}

@Composable
internal fun PolicyCard(
    cardBg: Color,
    borderCol: Color,
    content: @Composable ColumnScope.() -> Unit
) {
    Surface(
        shape = RoundedCornerShape(12.dp),
        color = cardBg,
        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
        modifier = Modifier.fillMaxWidth()
    ) {
        Column(
            modifier = Modifier.padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
            content = content
        )
    }
}

@Composable
internal fun PolicySectionTitle(text: String) {
    Text(
        text = text,
        style = StitchType.bodyMd.copy(
            fontSize = 14.sp,
            fontWeight = FontWeight.Bold,
            color = MaterialTheme.colorScheme.onBackground
        )
    )
}
