package com.gudangku.admin.data.repository

import com.gudangku.admin.data.local.entities.CashflowTransactionEntity
import com.gudangku.admin.data.local.entities.HutangPiutangEntity
import com.gudangku.admin.data.local.entities.InvoiceEntity
import com.gudangku.admin.data.local.entities.InvoiceItemEntity
import com.gudangku.admin.data.local.entities.JurnalBarisEntity
import com.gudangku.admin.data.local.entities.JurnalEntity
import com.gudangku.admin.data.local.entities.StockMovementEntity
import kotlin.math.abs
import kotlin.math.roundToLong

/**
 * Jurnal double-entry ala Odoo. Setiap catatan sumber (invoice, kas, utang/piutang, mutasi stok) punya aturan jurnal.
 * Jurnal disimpan permanen; kalau sumbernya berubah atau dihapus, jurnal lama dibalik (jurnal balik) lalu dibuat versi baru.
 */
object Akun {
    const val KAS = "1100"
    const val PIUTANG_USAHA = "1200"
    const val PIUTANG_LAIN = "1210"
    const val PERSEDIAAN = "1300"
    const val ASET_TETAP = "1400"
    const val UTANG_USAHA = "2100"
    const val PEMBELIAN_BELUM_DITAGIH = "2150"
    const val KREDIT_CUSTOMER = "2200"
    const val MODAL_DISETOR = "3100"
    const val PRIVE = "3200"
    const val EKUITAS_SALDO_AWAL = "3300"
    const val PENJUALAN = "4100"
    const val PENDAPATAN_LAIN = "4200"
    const val HPP = "5100"
    const val JASA_SABLON = "5200"
    const val KERUGIAN_PERSEDIAAN = "5300"
    const val ONGKIR_KIRIM = "6100"
    const val FEE_MARKETING = "6200"
    const val BIAYA_OPERASIONAL = "6300"

    val NAMA = linkedMapOf(
        KAS to "Kas & Bank",
        PIUTANG_USAHA to "Piutang Usaha",
        PIUTANG_LAIN to "Piutang Lain-lain",
        PERSEDIAAN to "Persediaan",
        ASET_TETAP to "Aset Tetap",
        UTANG_USAHA to "Utang Usaha",
        PEMBELIAN_BELUM_DITAGIH to "Pembelian Belum Ditagih (kliring)",
        KREDIT_CUSTOMER to "Kredit / Titipan Customer",
        MODAL_DISETOR to "Modal Disetor",
        PRIVE to "Pengembalian Modal / Bagi Hasil",
        EKUITAS_SALDO_AWAL to "Ekuitas Saldo Awal",
        PENJUALAN to "Penjualan",
        PENDAPATAN_LAIN to "Pendapatan Lain-lain",
        HPP to "Harga Pokok Penjualan",
        JASA_SABLON to "Jasa Sablon",
        KERUGIAN_PERSEDIAAN to "Kerugian Persediaan (scrap/reject/opname)",
        ONGKIR_KIRIM to "Ongkir Pengiriman",
        FEE_MARKETING to "Fee Marketing",
        BIAYA_OPERASIONAL to "Biaya Operasional"
    )
}

data class BarisJurnal(val akun: String, val debit: Double, val kredit: Double)

/** Jurnal yang seharusnya ada untuk satu catatan sumber ([kunci] unik per sumber). */
data class RencanaJurnal(
    val kunci: String,
    val tanggal: String,
    val referensi: String,
    val keterangan: String,
    val baris: List<BarisJurnal>
)

private fun bulat(v: Double): Double = (v * 100).roundToLong() / 100.0

/** Jurnal dua baris: [akunDebit] bertambah [nilai]. Nilai negatif membalik sisi; nilai nol = tidak ada jurnal. */
fun jurnalDua(kunci: String, tanggal: String, referensi: String, keterangan: String, akunDebit: String, akunKredit: String, nilai: Double): RencanaJurnal? {
    val n = bulat(nilai)
    if (abs(n) < 0.01) return null
    val (d, k) = if (n > 0) akunDebit to akunKredit else akunKredit to akunDebit
    return RencanaJurnal(kunci, normalTanggal(tanggal), referensi, keterangan, listOf(BarisJurnal(d, abs(n), 0.0), BarisJurnal(k, 0.0, abs(n))))
}

/** "2026-10-05", "2026-10-05 14:30" dan "05/10/2026" -> "2026-10-05". */
fun normalTanggal(s: String): String {
    val t = s.trim()
    Regex("""^(\d{4})-(\d{2})-(\d{2})""").find(t)?.let { return it.value }
    Regex("""^(\d{1,2})/(\d{1,2})/(\d{4})""").find(t)?.let { m ->
        val (d, mo, y) = m.destructured
        return "$y-${mo.padStart(2, '0')}-${d.padStart(2, '0')}"
    }
    return t
}

private val STATUS_BELUM_SAH = setOf("Menunggu Persetujuan", "Ditolak", "PENDING", "REJECTED", "Draft")

/** Invoice sah: piutang & penjualan, lalu HPP barang (modal FIFO; sablon, fee & ongkir punya jurnal sendiri). */
fun jurnalInvoice(inv: InvoiceEntity, items: List<InvoiceItemEntity>, biayaTutupBundling: Double = 0.0, hargaBeli: (String) -> Double): List<RencanaJurnal> {
    if (inv.statusApproval != "Disetujui" || inv.statusPesanan.equals("Batal", ignoreCase = true)) return emptyList()
    // [biayaTutupBundling]: tutup yang menempel di baris cup (qtyTutup), nilainya dari mutasi stok tutup invoice ini
    val hpp = biayaTutupBundling + items.sumOf { it.qty * (it.hppFifoPerPcs.takeIf { h -> h > 0.0 } ?: it.modalCup.takeIf { m -> m > 0.0 } ?: hargaBeli(it.kodeBarang)) }
    return listOfNotNull(
        jurnalDua("INV-${inv.id}", inv.tanggal, inv.nomorInvoice, "Penjualan ${inv.nomorInvoice}", Akun.PIUTANG_USAHA, Akun.PENJUALAN, inv.totalAkhir),
        jurnalDua("HPP-${inv.id}", inv.tanggal, inv.nomorInvoice, "HPP ${inv.nomorInvoice}", Akun.HPP, Akun.PERSEDIAAN, hpp)
    )
}

/** Akun lawan untuk catatan utang/piutang. */
fun akunHutangPiutang(hp: HutangPiutangEntity): String = when {
    PREFIX_KREDIT_CUSTOMER.any { hp.id.startsWith(it) } -> Akun.KREDIT_CUSTOMER
    hp.tipe == "HUTANG" -> Akun.UTANG_USAHA
    else -> Akun.PIUTANG_LAIN
}

/** Terbentuknya utang/piutang (bukan pembayarannya; pembayaran lewat kas). */
fun jurnalHutangPiutang(hp: HutangPiutangEntity): RencanaJurnal? {
    val (debit, kredit) = when {
        hp.id.startsWith("HTG-SABLON-") -> Akun.JASA_SABLON to Akun.UTANG_USAHA
        hp.id.startsWith("HTG-FEE-") -> Akun.FEE_MARKETING to Akun.UTANG_USAHA
        hp.id.startsWith("PTG-FEE-") -> Akun.PIUTANG_LAIN to Akun.FEE_MARKETING
        // Kelebihan bayar, kredit retur, DP pesanan ditolak: uangnya sudah mengurangi piutang, sekarang jadi titipan customer
        PREFIX_KREDIT_CUSTOMER.any { hp.id.startsWith(it) } -> Akun.PIUTANG_USAHA to Akun.KREDIT_CUSTOMER
        hp.statusFaktur != null || hp.poId != null || hp.id.startsWith("HTG-PO-") -> Akun.PEMBELIAN_BELUM_DITAGIH to Akun.UTANG_USAHA
        // Catatan manual: tagihan biaya dari pihak lain / tagihan lain ke pihak lain
        hp.tipe == "HUTANG" -> Akun.BIAYA_OPERASIONAL to Akun.UTANG_USAHA
        else -> Akun.PIUTANG_LAIN to Akun.PENDAPATAN_LAIN
    }
    return jurnalDua("HP-${hp.id}", hp.tanggal, hp.id, "${hp.pihak}: ${hp.keterangan}".take(160), debit, kredit, hp.nominal)
}

/** Uang masuk/keluar. Transfer antar rekening tidak dijurnal (satu akun Kas & Bank). */
fun jurnalKas(tx: CashflowTransactionEntity, hp: HutangPiutangEntity?): RencanaJurnal? {
    if (tx.statusApproval in STATUS_BELUM_SAH || tx.kategori == KATEGORI_TRANSFER_INTERNAL) return null
    val masuk = tx.tipe == "MASUK"
    val lawan = when {
        hp != null -> akunHutangPiutang(hp)
        tx.hutangPiutangId != null -> if (tx.kategori == "Pembayaran Supplier") Akun.UTANG_USAHA else Akun.PIUTANG_LAIN
        tx.invoiceId != null -> Akun.PIUTANG_USAHA
        tx.kategori == "Setoran Modal" -> Akun.MODAL_DISETOR
        tx.kategori == "Pengembalian Modal / Dividen" -> Akun.PRIVE
        tx.kategori == "Ongkir Pembelian" -> Akun.PERSEDIAAN // ongkir pabrik ikut modal per pcs
        tx.kategori == KATEGORI_ONGKIR_KIRIM -> Akun.ONGKIR_KIRIM
        tx.kategori == "Pembelian Stok / Kulakan" -> Akun.PEMBELIAN_BELUM_DITAGIH
        tx.kategori.contains("Aset", ignoreCase = true) -> Akun.ASET_TETAP
        tx.kategori.startsWith("Penjualan") || tx.kategori == "Refund Penjualan" -> Akun.PENJUALAN
        masuk -> Akun.PENDAPATAN_LAIN
        else -> Akun.BIAYA_OPERASIONAL
    }
    val ket = "${tx.kategori}: ${tx.keterangan}".take(160)
    val ref = tx.referensiTransaksi ?: tx.id
    return if (masuk) jurnalDua("KAS-${tx.id}", tx.tanggal, ref, ket, Akun.KAS, lawan, tx.nominal)
    else jurnalDua("KAS-${tx.id}", tx.tanggal, ref, ket, lawan, Akun.KAS, tx.nominal)
}

/** Mutasi stok yang mengubah nilai persediaan. Penjualan & batal invoice dijurnal lewat invoice (HPP). */
fun jurnalMutasiStok(m: StockMovementEntity): RencanaJurnal? {
    val kunci = "STK-${m.id}"
    val ket = "${m.tipe} ${m.kodeBarang} ${m.qty} pcs: ${m.referensi}".take(160)
    fun j(debit: String, kredit: String, v: Double = m.qty * m.hargaSatuan) = jurnalDua(kunci, m.tanggal, m.referensi.take(60), ket, debit, kredit, v)
    return when (m.tipe) {
        "STOK_AWAL" -> j(Akun.PERSEDIAAN, Akun.EKUITAS_SALDO_AWAL)
        "MASUK" -> if (m.referensi.startsWith("Import Excel")) j(Akun.PERSEDIAAN, Akun.EKUITAS_SALDO_AWAL) else j(Akun.PERSEDIAAN, Akun.PEMBELIAN_BELUM_DITAGIH)
        "PRODUKSI" -> j(Akun.PERSEDIAAN, Akun.PEMBELIAN_BELUM_DITAGIH)
        "PRODUKSI_BATAL", "RETUR_KELUAR" -> j(Akun.PEMBELIAN_BELUM_DITAGIH, Akun.PERSEDIAAN)
        "KELUAR" -> when {
            m.invoiceId != null -> null
            m.kategoriKeluarManual == "RETUR_KE_SUPPLIER" -> j(Akun.PEMBELIAN_BELUM_DITAGIH, Akun.PERSEDIAAN)
            else -> j(Akun.KERUGIAN_PERSEDIAAN, Akun.PERSEDIAAN)
        }
        "RETUR_MASUK" -> j(Akun.PERSEDIAAN, Akun.HPP)
        "REJECT" -> j(Akun.KERUGIAN_PERSEDIAAN, Akun.PERSEDIAAN)
        // Scrap batal invoice: HPP-nya dibalik penuh, padahal cup yang sudah disablon tidak kembali ke gudang.
        // Scrap retur rusak: barang tidak kembali ke stok, rugi sudah ada di HPP penjualannya.
        "SCRAP" -> if (m.referensi.startsWith("Batal Invoice")) j(Akun.KERUGIAN_PERSEDIAAN, Akun.PERSEDIAAN) else null
        "OPNAME" -> {
            val selisih = Regex("""Selisih: (-?\d+)""").find(m.referensi)?.groupValues?.get(1)?.toIntOrNull() ?: 0
            j(Akun.PERSEDIAAN, Akun.KERUGIAN_PERSEDIAAN, selisih * m.hargaSatuan)
        }
        else -> null
    }
}

fun sidikJari(r: RencanaJurnal): String =
    r.tanggal + "|" + r.baris.map { "${it.akun}:${bulat(it.debit)}:${bulat(it.kredit)}" }.sorted().joinToString(",")

/** Satu jurnal yang akan disimpan beserta barisnya. */
data class JurnalBaru(val jurnal: JurnalEntity, val baris: List<JurnalBarisEntity>)

/**
 * Bandingkan rencana dengan jurnal yang sudah tersimpan. Sumber baru -> jurnal baru bertanggal sumber.
 * Sumber berubah -> jurnal lama dibalik + versi baru, keduanya bertanggal [hariIni] (koreksi dicatat saat diketahui).
 * Sumber hilang -> jurnal lama dibalik, kecuali [janganBalikKalauHilang] (sumbernya tidak tersinkron antar HP).
 */
fun rencanaPosting(
    rencana: List<RencanaJurnal>,
    ada: List<JurnalEntity>,
    barisAda: Map<String, List<JurnalBarisEntity>>,
    hariIni: String,
    janganBalikKalauHilang: (String) -> Boolean = { false }
): List<JurnalBaru> {
    val target = rencana.associateBy { it.kunci }
    val perKunci = ada.groupBy { it.kunci }
    val dibalik = ada.mapNotNull { it.dibalikDari }.toSet()
    val hasil = mutableListOf<JurnalBaru>()
    for (kunci in (target.keys + perKunci.keys)) {
        val riwayat = perKunci[kunci].orEmpty()
        val aktif = riwayat.filter { it.dibalikDari == null && it.id !in dibalik }.maxByOrNull { it.versi }
        val t = target[kunci]
        if (t == null && (aktif == null || janganBalikKalauHilang(kunci))) continue
        if (t != null && aktif != null && aktif.sidikJari == sidikJari(t)) continue
        if (aktif != null) {
            val id = "BLK-${aktif.id}"
            hasil += JurnalBaru(
                JurnalEntity(id, kunci, aktif.versi, hariIni, aktif.referensi, "Pembalik: ${aktif.keterangan}".take(160), aktif.id, ""),
                barisAda[aktif.id].orEmpty().mapIndexed { i, b -> JurnalBarisEntity("$id-$i", id, b.akun, b.kredit, b.debit) }
            )
        }
        if (t != null) {
            val versi = (riwayat.maxOfOrNull { it.versi } ?: 0) + 1
            val id = "JRN-$kunci-v$versi".replace("/", "_")
            hasil += JurnalBaru(
                JurnalEntity(id, kunci, versi, if (riwayat.isEmpty()) t.tanggal else hariIni, t.referensi, t.keterangan, null, sidikJari(t)),
                t.baris.mapIndexed { i, b -> JurnalBarisEntity("$id-$i", id, b.akun, b.debit, b.kredit) }
            )
        }
    }
    return hasil
}
