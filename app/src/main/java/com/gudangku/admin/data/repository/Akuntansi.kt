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
    const val AKUMULASI_PENYUSUTAN = "1410"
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
    const val PENYUSUTAN = "6400"

    val NAMA = linkedMapOf(
        KAS to "Kas & Bank",
        PIUTANG_USAHA to "Piutang Usaha",
        PIUTANG_LAIN to "Piutang Lain-lain",
        PERSEDIAAN to "Persediaan",
        ASET_TETAP to "Aset Tetap",
        AKUMULASI_PENYUSUTAN to "Akumulasi Penyusutan",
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
        BIAYA_OPERASIONAL to "Biaya Operasional",
        PENYUSUTAN to "Beban Penyusutan"
    )
}

/** [pesanan] = id invoice untuk analitik per pesanan (seperti analytic account Odoo). */
data class BarisJurnal(val akun: String, val debit: Double, val kredit: Double, val pesanan: String? = null)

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
fun jurnalDua(kunci: String, tanggal: String, referensi: String, keterangan: String, akunDebit: String, akunKredit: String, nilai: Double, pesanan: String? = null): RencanaJurnal? {
    val n = bulat(nilai)
    if (abs(n) < 0.01) return null
    val (d, k) = if (n > 0) akunDebit to akunKredit else akunKredit to akunDebit
    return RencanaJurnal(kunci, normalTanggal(tanggal), referensi, keterangan, listOf(BarisJurnal(d, abs(n), 0.0, pesanan), BarisJurnal(k, 0.0, abs(n), pesanan)))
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

/**
 * Invoice sah: piutang & penjualan, lalu HPP barang (modal FIFO; sablon, fee & ongkir punya jurnal sendiri).
 * Odoo: penjualan & HPP diakui saat barang keluar (tanggal kirim). Sebelum dikirim, DP yang masuk = titipan customer.
 */
fun jurnalInvoice(inv: InvoiceEntity, items: List<InvoiceItemEntity>, biayaTutupBundling: Double = 0.0, hargaBeli: (String) -> Double): List<RencanaJurnal> {
    if (inv.statusApproval != "Disetujui" || inv.statusPesanan.equals("Batal", ignoreCase = true)) return emptyList()
    val tanggal = inv.tanggalKirim ?: return emptyList()
    // [biayaTutupBundling]: tutup yang menempel di baris cup (qtyTutup), nilainya dari mutasi stok tutup invoice ini
    val hpp = biayaTutupBundling + items.sumOf { it.qty * (it.hppFifoPerPcs.takeIf { h -> h > 0.0 } ?: it.modalCup.takeIf { m -> m > 0.0 } ?: hargaBeli(it.kodeBarang)) }
    return listOfNotNull(
        jurnalDua("INV-${inv.id}", tanggal, inv.nomorInvoice, "Penjualan ${inv.nomorInvoice}", Akun.PIUTANG_USAHA, Akun.PENJUALAN, inv.totalAkhir, inv.id),
        jurnalDua("HPP-${inv.id}", tanggal, inv.nomorInvoice, "HPP ${inv.nomorInvoice}", Akun.HPP, Akun.PERSEDIAAN, hpp, inv.id)
    )
}

/** Akun lawan untuk catatan utang/piutang. */
fun akunHutangPiutang(hp: HutangPiutangEntity): String = when {
    PREFIX_KREDIT_CUSTOMER.any { hp.id.startsWith(it) } -> Akun.KREDIT_CUSTOMER
    hp.tipe == "HUTANG" -> Akun.UTANG_USAHA
    else -> Akun.PIUTANG_LAIN
}

/** Terbentuknya utang/piutang (bukan pembayarannya; pembayaran lewat kas). */
fun jurnalHutangPiutang(hp: HutangPiutangEntity, pesanan: String? = null): RencanaJurnal? {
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
    return jurnalDua("HP-${hp.id}", hp.tanggal, hp.id, "${hp.pihak}: ${hp.keterangan}".take(160), debit, kredit, hp.nominal, pesanan)
}

/** Uang masuk/keluar. Transfer antar rekening tidak dijurnal (satu akun Kas & Bank). */
fun jurnalKas(tx: CashflowTransactionEntity, hp: HutangPiutangEntity?, pesanan: String? = null): RencanaJurnal? {
    if (tx.statusApproval in STATUS_BELUM_SAH || tx.kategori == KATEGORI_TRANSFER_INTERNAL) return null
    val masuk = tx.tipe == "MASUK"
    val lawan = when {
        hp != null -> akunHutangPiutang(hp)
        tx.hutangPiutangId != null -> if (tx.kategori == "Pembayaran Supplier") Akun.UTANG_USAHA else Akun.PIUTANG_LAIN
        tx.invoiceId != null -> Akun.PIUTANG_USAHA
        tx.kategori == KATEGORI_SALDO_AWAL -> Akun.EKUITAS_SALDO_AWAL
        tx.kategori == "Setoran Modal" -> Akun.MODAL_DISETOR
        tx.kategori == "Pengembalian Modal / Dividen" -> Akun.PRIVE
        tx.kategori == "Ongkir Pembelian" -> Akun.PERSEDIAAN // ongkir pabrik ikut modal per pcs
        tx.kategori == KATEGORI_ONGKIR_KIRIM -> Akun.ONGKIR_KIRIM
        tx.kategori == "Pembelian Stok / Kulakan" -> Akun.PEMBELIAN_BELUM_DITAGIH
        // Barang aset murah langsung jadi biaya (tidak disusutkan)
        tx.kategori.contains("Aset", ignoreCase = true) -> if (tx.nominal >= BATAS_ASET) Akun.ASET_TETAP else Akun.BIAYA_OPERASIONAL
        tx.kategori.startsWith("Penjualan") || tx.kategori == "Refund Penjualan" -> Akun.PENJUALAN
        masuk -> Akun.PENDAPATAN_LAIN
        else -> Akun.BIAYA_OPERASIONAL
    }
    val ket = "${tx.kategori}: ${tx.keterangan}".take(160)
    val ref = tx.referensiTransaksi ?: tx.id
    return if (masuk) jurnalDua("KAS-${tx.id}", tx.tanggal, ref, ket, Akun.KAS, lawan, tx.nominal, pesanan)
    else jurnalDua("KAS-${tx.id}", tx.tanggal, ref, ket, lawan, Akun.KAS, tx.nominal, pesanan)
}

/** Mutasi stok yang mengubah nilai persediaan. Penjualan & batal invoice dijurnal lewat invoice (HPP). */
fun jurnalMutasiStok(m: StockMovementEntity, pesanan: String? = null): RencanaJurnal? {
    val kunci = "STK-${m.id}"
    val ket = "${m.tipe} ${m.kodeBarang} ${m.qty} pcs: ${m.referensi}".take(160)
    fun j(debit: String, kredit: String, v: Double = m.qty * m.hargaSatuan) = jurnalDua(kunci, m.tanggal, m.referensi.take(60), ket, debit, kredit, v, pesanan)
    return when (m.tipe) {
        "STOK_AWAL" -> j(Akun.PERSEDIAAN, Akun.EKUITAS_SALDO_AWAL)
        "MASUK" -> if (m.referensi.startsWith("Import Excel")) j(Akun.PERSEDIAAN, Akun.EKUITAS_SALDO_AWAL) else j(Akun.PERSEDIAAN, Akun.PEMBELIAN_BELUM_DITAGIH)
        "PRODUKSI" -> j(Akun.PERSEDIAAN, Akun.PEMBELIAN_BELUM_DITAGIH)
        "PRODUKSI_BATAL", "RETUR_KELUAR" -> j(Akun.PEMBELIAN_BELUM_DITAGIH, Akun.PERSEDIAAN)
        "KELUAR" -> when {
            m.invoiceId != null -> null
            m.kategoriKeluarManual == "RETUR_KE_SUPPLIER" -> j(Akun.PEMBELIAN_BELUM_DITAGIH, Akun.PERSEDIAAN)
            // Bahan produksi (cat, lis) yang terpakai = biaya produksi -> HPP, bukan kerugian persediaan
            m.kategoriKeluarManual == "PEMAKAIAN_PRODUKSI" -> j(Akun.HPP, Akun.PERSEDIAAN)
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
    r.tanggal + "|" + r.baris.map { "${it.akun}:${bulat(it.debit)}:${bulat(it.kredit)}:${it.pesanan.orEmpty()}" }.sorted().joinToString(",")

/** Satu jurnal yang akan disimpan beserta barisnya. */
data class JurnalBaru(val jurnal: JurnalEntity, val baris: List<JurnalBarisEntity>)

/**
 * Bandingkan rencana dengan jurnal yang sudah tersimpan. Sumber baru -> jurnal baru bertanggal sumber.
 * Sumber berubah -> jurnal lama dibalik + versi baru, keduanya bertanggal [hariIni] (koreksi dicatat saat diketahui).
 * Sumber hilang -> jurnal lama dibalik, kecuali [janganBalikKalauHilang] (sumbernya tidak tersinkron antar HP).
 * [kunciSampai] = tanggal tutup buku: jurnal yang jatuh di periode tertutup dipindah ke hari sesudahnya (lock date Odoo).
 */
fun rencanaPosting(
    rencana: List<RencanaJurnal>,
    ada: List<JurnalEntity>,
    barisAda: Map<String, List<JurnalBarisEntity>>,
    hariIni: String,
    janganBalikKalauHilang: (String) -> Boolean = { false },
    kunciSampai: String? = null
): List<JurnalBaru> {
    fun bukaSetelahKunci(tgl: String) =
        if (kunciSampai != null && tgl <= kunciSampai) java.time.LocalDate.parse(kunciSampai).plusDays(1).toString() else tgl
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
                JurnalEntity(id, kunci, aktif.versi, bukaSetelahKunci(hariIni), aktif.referensi, "Pembalik: ${aktif.keterangan}".take(160), aktif.id, ""),
                barisAda[aktif.id].orEmpty().mapIndexed { i, b -> JurnalBarisEntity("$id-$i", id, b.akun, b.kredit, b.debit, b.pesanan) }
            )
        }
        if (t != null) {
            val versi = (riwayat.maxOfOrNull { it.versi } ?: 0) + 1
            val id = "JRN-$kunci-v$versi".replace("/", "_")
            val tanggalAsli = if (riwayat.isEmpty()) t.tanggal else hariIni
            val tanggal = bukaSetelahKunci(tanggalAsli)
            val ket = if (tanggal != tanggalAsli) "${t.keterangan} (tgl asli $tanggalAsli, periode sudah tutup buku)".take(160) else t.keterangan
            hasil += JurnalBaru(
                JurnalEntity(id, kunci, versi, tanggal, t.referensi, ket, null, sidikJari(t)),
                t.baris.mapIndexed { i, b -> JurnalBarisEntity("$id-$i", id, b.akun, b.debit, b.kredit, b.pesanan) }
            )
        }
    }
    return hasil
}

/** Biaya nyata per pcs untuk satu baris Master List (cup + tutup pasangannya). null = belum ada biaya nyata, pakai estimasi BOM. */
data class BiayaPerPcs(
    val cup: Double? = null,
    val tutup: Double? = null,
    val sablon: Double? = null,
    val marketing: Double? = null,
    val ongkir: Double? = null
)

/** Pasangan baris cup -> baris tutup (tutup dipilih di kartu cup). Satu tutup hanya untuk satu cup. */
fun pasanganTutup(items: List<InvoiceItemEntity>): Map<String, InvoiceItemEntity> {
    val hasil = linkedMapOf<String, InvoiceItemEntity>()
    for (lid in items.filter { it.itemType == "TUTUP" }) {
        val cup = items.firstOrNull { it.itemType != "TUTUP" && it.pairedKodeBarang == lid.kodeBarang && it.id !in hasil } ?: continue
        hasil[cup.id] = lid
    }
    return hasil
}

/** Satu baris = cup + tutupnya, seperti Master List Excel: harga jual & omset tutup digabung ke baris cup. */
fun gabungTutupKeCup(items: List<InvoiceItemEntity>): List<InvoiceItemEntity> {
    val pasangan = pasanganTutup(items)
    val tutupTerpasang = pasangan.values.map { it.id }.toSet()
    return items.filter { it.id !in tutupTerpasang }.map { c ->
        val lid = pasangan[c.id] ?: return@map c
        c.copy(hargaSatuan = c.hargaSatuan + (if (c.qty > 0) lid.subtotal / c.qty else 0.0), subtotal = c.subtotal + lid.subtotal)
    }
}

private fun modalBaris(it: InvoiceItemEntity): Double? = it.hppFifoPerPcs.takeIf { h -> h > 0.0 }

/**
 * Biaya nyata per baris cup dari jurnal pesanan (analitik): modal FIFO cup & tutup dari baris invoice,
 * sablon / fee / ongkir dari jurnal bertanda pesanan, dibagi ke baris cup menurut qty.
 * [biayaPesanan] = akun -> total debit-kredit jurnal bertanda pesanan ini.
 */
fun biayaPerBaris(items: List<InvoiceItemEntity>, biayaPesanan: Map<String, Double>, biayaTutupBundling: Double = 0.0): Map<String, BiayaPerPcs> {
    val pasangan = pasanganTutup(items)
    val tutupTerpasang = pasangan.values.map { it.id }.toSet()
    val cups = items.filter { it.id !in tutupTerpasang && it.itemType != "TUTUP" }
    val totalQty = cups.sumOf { it.qty }.toDouble()
    val totalTutupBundling = cups.sumOf { it.qtyTutup }.toDouble()
    // Biaya per pesanan dibagi rata per pcs cup
    fun perPcs(akun: String): Double? = biayaPesanan[akun]?.takeIf { kotlin.math.abs(it) >= 0.01 && totalQty > 0 }?.let { it / totalQty }
    return cups.associate { c ->
        val lid = pasangan[c.id]
        val tutup = when {
            lid != null -> modalBaris(lid)?.let { it * lid.qty / c.qty.coerceAtLeast(1) }
            c.qtyTutup > 0 && biayaTutupBundling > 0 -> biayaTutupBundling * (c.qtyTutup / totalTutupBundling) / c.qty.coerceAtLeast(1)
            else -> null
        }
        c.id to BiayaPerPcs(
            cup = modalBaris(c),
            tutup = tutup,
            sablon = perPcs(Akun.JASA_SABLON),
            marketing = perPcs(Akun.FEE_MARKETING),
            ongkir = perPcs(Akun.ONGKIR_KIRIM)
        )
    }
}

/** Penanda tutup buku disimpan sebagai jurnal tanpa baris (permanen & tersinkron seperti jurnal lain). */
const val KUNCI_TUTUP_BUKU = "TUTUP-BUKU"

data class SaldoAkun(val akun: String, val debit: Double, val kredit: Double) {
    val nama: String get() = Akun.NAMA[akun] ?: akun
    val saldo: Double get() = debit - kredit
}

/** Total debit/kredit per akun dari jurnal bertanggal sampai [sampai] (dan sejak [dari] kalau diisi). */
fun saldoPerAkun(jurnal: List<JurnalEntity>, baris: List<JurnalBarisEntity>, sampai: String, dari: String? = null): List<SaldoAkun> {
    val dipakai = jurnal.filter { it.tanggal <= sampai && (dari == null || it.tanggal >= dari) }.map { it.id }.toSet()
    return baris.filter { it.jurnalId in dipakai }.groupBy { it.akun }
        .map { (akun, b) -> SaldoAkun(akun, bulat(b.sumOf { it.debit }), bulat(b.sumOf { it.kredit })) }
        .sortedBy { it.akun }
}

private fun golongan(akun: String): Char = akun.firstOrNull() ?: '9'

/** Laba rugi periode [dari]..[sampai] dan neraca per [sampai], semuanya dari jurnal. */
data class LaporanKeuangan(
    val dari: String,
    val sampai: String,
    val neracaSaldo: List<SaldoAkun>,
    val labaRugi: List<SaldoAkun>
) {
    val pendapatan: Double get() = labaRugi.filter { golongan(it.akun) == '4' }.sumOf { -it.saldo }
    val beban: Double get() = labaRugi.filter { golongan(it.akun) in '5'..'9' }.sumOf { it.saldo }
    val labaPeriode: Double get() = pendapatan - beban
    val aset: Double get() = neracaSaldo.filter { golongan(it.akun) == '1' }.sumOf { it.saldo }
    val kewajiban: Double get() = neracaSaldo.filter { golongan(it.akun) == '2' }.sumOf { -it.saldo }
    val ekuitas: Double get() = neracaSaldo.filter { golongan(it.akun) == '3' }.sumOf { -it.saldo }
    /** Laba sejak awal sampai [sampai] (belum ditutup ke modal). */
    val labaDitahan: Double get() = neracaSaldo.filter { golongan(it.akun) in '4'..'9' }.sumOf { -it.saldo }
}

/** Pencocokan jurnal dengan data operasional (pengganti "neraca tidak seimbang" sebagai alarm data bolong). */
data class CekKonsistensi(val nama: String, val menurutJurnal: Double, val menurutData: Double, val catatan: String) {
    val selisih: Double get() = menurutJurnal - menurutData
    val cocok: Boolean get() = abs(selisih) < 1.0
}

/** Pembelian aset di bawah batas ini langsung dicatat sebagai biaya. */
const val BATAS_ASET = 500_000.0

/** Umur pakai (bulan): screen sablon cepat aus, alat lain 4 tahun. */
fun umurAsetBulan(keterangan: String): Int = if (keterangan.contains("screen", ignoreCase = true)) 12 else 48

/**
 * Penyusutan garis lurus (bawaan Odoo) untuk aset yang dibeli lewat kas kategori "...Aset...": satu jurnal per bulan
 * sejak bulan pembelian, dicatat di akhir bulan yang sudah lewat [hariIni]. Bulan terakhir menampung sisa pembulatan.
 */
fun jurnalPenyusutan(tx: CashflowTransactionEntity, hariIni: String): List<RencanaJurnal> {
    if (tx.tipe != "KELUAR" || !tx.kategori.contains("Aset", ignoreCase = true) || tx.nominal < BATAS_ASET) return emptyList()
    if (jurnalKas(tx, null) == null) return emptyList() // belum sah
    val umur = umurAsetBulan(tx.keterangan)
    val perBulan = bulat(tx.nominal / umur)
    val mulai = java.time.YearMonth.parse(normalTanggal(tx.tanggal).take(7))
    val hasil = mutableListOf<RencanaJurnal>()
    for (i in 0 until umur) {
        val akhir = mulai.plusMonths(i.toLong()).atEndOfMonth().toString()
        if (akhir > hariIni) break
        val nilai = if (i == umur - 1) tx.nominal - perBulan * (umur - 1) else perBulan
        jurnalDua("SUSUT-${tx.id}-${akhir.take(7)}", akhir, tx.id, "Penyusutan ${tx.keterangan} (${i + 1}/$umur)".take(160),
            Akun.PENYUSUTAN, Akun.AKUMULASI_PENYUSUTAN, nilai)?.let { hasil += it }
    }
    return hasil
}
