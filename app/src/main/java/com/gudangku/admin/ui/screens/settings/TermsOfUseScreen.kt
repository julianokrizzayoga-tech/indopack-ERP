package com.gudangku.admin.ui.screens.settings

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Description
import androidx.compose.material.icons.filled.Info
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
fun TermsOfUseScreen(navController: NavController) {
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
                            imageVector = Icons.Default.Description,
                            contentDescription = null,
                            tint = MaterialTheme.colorScheme.onBackground,
                            modifier = Modifier.size(20.dp)
                        )
                        Spacer(modifier = Modifier.width(8.dp))
                        Text(
                            text = "Terms of Use",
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

            // 1. Penerimaan Syarat
            PolicyCard(cardBg = cardBg, borderCol = borderCol) {
                PolicySectionTitle("Penerimaan Syarat")
                Text(
                    text = "Dengan mengunduh, menginstal, atau menggunakan aplikasi IndoPackTrack (\"Aplikasi\"), Anda menyetujui untuk terikat oleh syarat dan ketentuan penggunaan ini. Jika Anda tidak menyetujui syarat-syarat ini, mohon untuk tidak menggunakan aplikasi.",
                    style = StitchType.bodyMd.copy(fontSize = 12.5.sp, color = textSecondaryCol, lineHeight = 19.sp)
                )
            }

            // 2. Lisensi Penggunaan
            PolicyCard(cardBg = cardBg, borderCol = borderCol) {
                PolicySectionTitle("Lisensi Penggunaan")
                Text(
                    text = "Aplikasi ini dilisensikan kepada Anda, BUKAN dijual. Developer memberikan lisensi terbatas, non-eksklusif, tidak dapat dipindahtangankan untuk:\n\n" +
                            "• Menggunakan Aplikasi pada perangkat yang Anda miliki atau kontrol\n" +
                            "• Menggunakan Aplikasi untuk keperluan operasional bisnis internal Anda\n\n" +
                            "Anda TIDAK diperkenankan untuk:\n" +
                            "• Menyalin, memodifikasi, atau mendistribusikan Aplikasi secara komersial tanpa izin\n" +
                            "• Melakukan reverse engineering atau dekompilasi kode sumber\n" +
                            "• Menjual, menyewakan, atau meminjamkan Aplikasi kepada pihak ketiga\n" +
                            "• Menggunakan Aplikasi untuk tujuan ilegal atau manipulasi pembukuan pajak yang melanggar hukum",
                    style = StitchType.bodyMd.copy(fontSize = 12.5.sp, color = textSecondaryCol, lineHeight = 19.sp)
                )
            }

            // 3. Penggunaan yang Diperbolehkan
            PolicyCard(cardBg = cardBg, borderCol = borderCol) {
                PolicySectionTitle("Penggunaan yang Diperbolehkan")
                Text(
                    text = "Aplikasi ini dirancang untuk:\n\n" +
                            "• Membuat proforma invoice dan invoice penjualan resmi untuk keperluan bisnis kemasan & sablon\n" +
                            "• Menyimpan data pelanggan, rekanan, dan supplier\n" +
                            "• Menghasilkan dokumen PDF Invoice dan Surat Jalan\n" +
                            "• Mengelola stok gudang, mutasi bahan baku, dan antrean sablon cup\n" +
                            "• Mengelola mutasi kas operasional dan rekonsiliasi piutang\n\n" +
                            "Anda bertanggung jawab penuh atas:\n" +
                            "• Keakuratan data yang Anda masukkan (harga, kuantiti, diskon, dan nominal pembayaran)\n" +
                            "• Kepatuhan terhadap aturan perpajakan yang berlaku atas transaksi Anda\n" +
                            "• Legalitas penggunaan invoice yang diterbitkan\n" +
                            "• Backup dan keamanan data lokal Anda",
                    style = StitchType.bodyMd.copy(fontSize = 12.5.sp, color = textSecondaryCol, lineHeight = 19.sp)
                )
            }

            // 4. Batasan Tanggung Jawab
            PolicyCard(cardBg = cardBg, borderCol = borderCol) {
                PolicySectionTitle("Batasan Tanggung Jawab")
                Text(
                    text = "PENTING - HARAP BACA DENGAN SEKSAMA:\n\n" +
                            "Aplikasi ini disediakan \"SEBAGAIMANA ADANYA\" tanpa jaminan apapun, baik tersurat maupun tersirat.\n\n" +
                            "Developer TIDAK bertanggung jawab atas:\n" +
                            "• Kehilangan data akibat kerusakan pada sistem operasi perangkat, virus, atau penghapusan aplikasi tanpa backup\n" +
                            "• Kesalahan perhitungan yang disebabkan oleh input data pengguna yang keliru\n" +
                            "• Kerugian bisnis atau finansial dari penggunaan aplikasi\n" +
                            "• Masalah perpajakan atau hukum dari invoice yang diterbitkan\n" +
                            "• Ketidaksesuaian invoice dengan standar akuntansi tertentu yang berlaku di luar negeri\n\n" +
                            "BATASAN GANTI RUGI:\n" +
                            "Dalam keadaan apapun, total kewajiban Developer tidak akan melebihi jumlah yang Anda bayarkan untuk Aplikasi ini.",
                    style = StitchType.bodyMd.copy(fontSize = 12.5.sp, color = textSecondaryCol, lineHeight = 19.sp)
                )
            }

            // 5. Disclaimer Invoice & Faktur Pajak
            PolicyCard(cardBg = cardBg, borderCol = borderCol) {
                PolicySectionTitle("Disclaimer Invoice")
                Text(
                    text = "• Invoice yang dihasilkan adalah invoice bisnis internal/komersial\n" +
                            "• BUKAN merupakan faktur pajak resmi e-Faktur dari Direktorat Jenderal Pajak (DJP)\n" +
                            "• Tidak menggantikan invoice dari software akuntansi enterprise bersertifikasi pajak jika perusahaan Anda PKP dengan audit eksternal khusus\n" +
                            "• Pengguna wajib menyesuaikan invoice ini dengan peraturan perpajakan yang berlaku bagi badan usaha Anda\n" +
                            "• Developer tidak memberikan konsultasi perpajakan",
                    style = StitchType.bodyMd.copy(fontSize = 12.5.sp, color = textSecondaryCol, lineHeight = 19.sp)
                )
            }

            // 6. Hak Kekayaan Intelektual
            PolicyCard(cardBg = cardBg, borderCol = borderCol) {
                PolicySectionTitle("Hak Kekayaan Intelektual")
                Text(
                    text = "Seluruh hak cipta, merek dagang, kode sumber, dan hak kekayaan intelektual lainnya dalam Aplikasi adalah milik Developer dan pengembang sistem.\n\n" +
                            "• Logo, desain, antarmuka, dan kode adalah hak cipta yang dilindungi\n" +
                            "• Penggunaan tidak memberikan hak kepemilikan software kepada pengguna\n" +
                            "• Namun, seluruh data invoice, daftar pelanggan, dan rekapan keuangan yang Anda buat tetap sepenuhnya milik Anda",
                    style = StitchType.bodyMd.copy(fontSize = 12.5.sp, color = textSecondaryCol, lineHeight = 19.sp)
                )
            }

            // 7. Pembaruan Aplikasi
            PolicyCard(cardBg = cardBg, borderCol = borderCol) {
                PolicySectionTitle("Pembaruan Aplikasi")
                Text(
                    text = "Developer berhak untuk:\n\n" +
                            "• Memperbarui atau memodifikasi Aplikasi kapan saja untuk optimasi performa dan perbaikan bug\n" +
                            "• Menambah atau menghapus fitur sesuai arah pengembangan produk\n" +
                            "• Mengubah syarat & ketentuan ini dari waktu ke waktu\n\n" +
                            "Pengguna berkelanjutan setelah pembaruan berarti Anda menyetujui perubahan tersebut.",
                    style = StitchType.bodyMd.copy(fontSize = 12.5.sp, color = textSecondaryCol, lineHeight = 19.sp)
                )
            }

            // 8. Penghentian
            PolicyCard(cardBg = cardBg, borderCol = borderCol) {
                PolicySectionTitle("Penghentian")
                Text(
                    text = "Lisensi ini akan berakhir otomatis jika Anda:\n\n" +
                            "• Melanggar syarat dan ketentuan ini\n" +
                            "• Menghapus Aplikasi dari perangkat Anda\n" +
                            "• Menggunakan Aplikasi untuk tujuan penipuan atau kejahatan finansial\n\n" +
                            "Setelah penghentian, Anda harus menghapus seluruh salinan Aplikasi dari perangkat Anda.",
                    style = StitchType.bodyMd.copy(fontSize = 12.5.sp, color = textSecondaryCol, lineHeight = 19.sp)
                )
            }

            // 9. Hukum yang Berlaku
            PolicyCard(cardBg = cardBg, borderCol = borderCol) {
                PolicySectionTitle("Hukum yang Berlaku")
                Text(
                    text = "Syarat dan Ketentuan ini diatur oleh dan ditafsirkan sesuai dengan hukum Republik Indonesia, tanpa penerapan asas pertentangan hukum (conflict of laws). Setiap perselisihan yang timbul akan diselesaikan melalui musyawarah mufakat, dan jika tidak tercapai akan diselesaikan melalui pengadilan yang berwenang di Indonesia.",
                    style = StitchType.bodyMd.copy(fontSize = 12.5.sp, color = textSecondaryCol, lineHeight = 19.sp)
                )
            }

            // 10. Keterpisahan
            PolicyCard(cardBg = cardBg, borderCol = borderCol) {
                PolicySectionTitle("Keterpisahan")
                Text(
                    text = "Jika suatu ketentuan dalam Syarat dan Ketentuan ini yang dianggap tidak sah atau tidak dapat dilaksanakan berdasarkan hukum yang berlaku, ketentuan tersebut akan diubah dan ditafsirkan sedemikian rupa agar dapat dilaksanakan sebaik-baiknya, dan ketentuan lainnya akan tetap berlaku penuh.",
                    style = StitchType.bodyMd.copy(fontSize = 12.5.sp, color = textSecondaryCol, lineHeight = 19.sp)
                )
            }

            // 11. Hubungi Kami
            PolicyCard(cardBg = cardBg, borderCol = borderCol) {
                PolicySectionTitle("Hubungi Kami")
                Text(
                    text = "Untuk pertanyaan atau keluhan mengenai Syarat dan Ketentuan ini, silakan hubungi tim administrasi dan pengembang sistem IndoPack Lestari.",
                    style = StitchType.bodyMd.copy(fontSize = 12.5.sp, color = textSecondaryCol, lineHeight = 19.sp)
                )
            }

            // Banner Persetujuan Bawah (Sesuai Referensi Gambar)
            Surface(
                shape = RoundedCornerShape(12.dp),
                color = Color(0xFF2A1513),
                border = androidx.compose.foundation.BorderStroke(1.dp, ApexRed.copy(alpha = 0.5f)),
                modifier = Modifier.fillMaxWidth()
            ) {
                Row(
                    modifier = Modifier.padding(14.dp),
                    verticalAlignment = Alignment.Top
                ) {
                    Icon(
                        imageVector = Icons.Default.Info,
                        contentDescription = null,
                        tint = ApexRed,
                        modifier = Modifier.size(20.dp)
                    )
                    Spacer(modifier = Modifier.width(10.dp))
                    Text(
                        text = "Dengan menggunakan aplikasi ini, Anda menyatakan telah membaca, memahami, dan menyetujui semua syarat dan ketentuan di atas.",
                        style = StitchType.bodySm.copy(
                            fontSize = 11.5.sp,
                            color = Color(0xFFFFB4AB),
                            lineHeight = 17.sp,
                            fontWeight = FontWeight.Medium
                        )
                    )
                }
            }

            Spacer(modifier = Modifier.height(24.dp))
        }
    }
}
