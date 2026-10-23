package com.gudangku.admin.data.repository

import kotlinx.coroutines.sync.withLock
import android.content.Context
import androidx.room.withTransaction
import com.gudangku.admin.data.local.AppDatabase
import com.gudangku.admin.data.local.entities.*
import com.gudangku.admin.utils.Formatters
import com.gudangku.admin.utils.JadwalProduksi
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.withContext
import java.text.SimpleDateFormat
import java.util.*

data class RestockResult(
    val totalProcessed: Int,
    val updatedCount: Int,
    val createdCount: Int,
    val errorList: List<String>
)

data class InvoiceWithDetails(
    val invoice: InvoiceEntity,
    val customer: CustomerEntity?,
    val items: List<InvoiceItemEntity>,
    val payments: List<PaymentEntity>,
    val suratJalan: SuratJalanEntity?,
    val totalPaid: Double,
    val remainingBalance: Double,
    val paymentStatus: String
)

data class DashboardMetrics(
    val totalOmset: Double,
    val omsetLunas: Double,
    val omsetBelumLunas: Double,
    val totalInvoices: Int,
    val totalInvoicesLunas: Int,
    val totalInvoicesBelumLunas: Int,
    val totalItemTerjual: Int,
    val totalCustomers: Int,
    val topProducts: List<Pair<String, Int>>,
    val topCustomers: List<Pair<String, Double>>,
    // 7 Metrik Keuangan Utama IndoPack Lestari
    val totalUangMasukInvoice: Double = 0.0,
    val totalDPRealMasuk: Double = 0.0,
    val totalUangKeluar: Double = 0.0,
    val labaCashBasis: Double = 0.0,
    val totalPiutang: Double = 0.0,
    val totalHutang: Double = 0.0,
    val nilaiStokGudang: Double = 0.0,
    val totalProfitAccrual: Double = 0.0,
    val cupInvoicesCount: Int = 0,
    val hpInvoicesCount: Int = 0,
    val cupInvoicesBelumLunas: Int = 0,
    val hpInvoicesBelumLunas: Int = 0
)

const val KATEGORI_TRANSFER_INTERNAL = "Transfer Internal"

data class HargaBarangVendor(
    val kodeBarang: String,
    val namaBarang: String,
    val hargaTerakhir: Double,
    val tanggal: String,
    val hargaSebelumnya: Double?
)

/** Laba satu pesanan dari biaya nyata (bukan estimasi BOM). */
data class LabaPesanan(
    val pendapatan: Double,
    val hppBarang: Double,
    val jasaSablon: Double,
    val ongkirKirim: Double,
    val feeMarketing: Double,
    val kerugian: Double
) {
    val laba: Double get() = pendapatan - hppBarang - jasaSablon - ongkirKirim - feeMarketing - kerugian
    val marginPersen: Double get() = if (pendapatan > 0.0) laba / pendapatan * 100.0 else 0.0
}

/** Neraca sederhana per hari ini: Aset = Utang + Ekuitas (modal disetor + laba ditahan). */
data class Neraca(
    val kas: Double,
    val piutang: Double,
    val persediaan: Double,
    val utang: Double,
    val modalDisetor: Double
) {
    val totalAset: Double get() = kas + piutang + persediaan
    val ekuitas: Double get() = totalAset - utang
    val labaDitahan: Double get() = ekuitas - modalDisetor
}

/** Urutan terbesar dari nomor berawalan [prefix]; akhiran kode user nomor offline ("0015-J") diabaikan. */
internal fun urutanTerbesar(nomor: List<String>, prefix: String): Int =
    nomor.filter { it.startsWith(prefix) }
        .mapNotNull { it.removePrefix(prefix).takeWhile(Char::isDigit).toIntOrNull() }
        .maxOrNull() ?: 0

/** Isi laporan keuangan dari jurnal untuk satu periode. */
data class LaporanJurnal(
    val laporan: LaporanKeuangan,
    val saldoAwal: Map<String, Double>,
    val jurnal: List<JurnalBaru>,
    val cek: List<CekKonsistensi>
)

/** Satu baris "Perlu Tindakan" di Beranda. [rute] = tujuan navigasi saat diketuk. */
data class Tindakan(val judul: String, val keterangan: String, val jumlah: Int, val rute: String)

/**
 * Rincian HPP per pcs untuk satu customer & barang (Odoo: cost produk dari stok + biaya/harga per customer).
 * [sumber]: "Customer" (resep khusus customer), "Standar" (resep standar barang), atau "Stok" (belum ada resep).
 */
data class RincianHpp(
    val sumber: String,
    val modalCup: Double,
    val modalTutup: Double,
    val modalSablon: Double,
    val feeMarketing: Double,
    val ongkirKirim: Double,
    val diskon: Double,
    val biayaLain: Double,
    val hargaJual: Double?,
    val bahan: Double = 0.0, // bahan produksi per pcs (cat, lis) dari resep x harga beli bahan di stok
    val targetMargin: Double = TARGET_MARGIN_BAWAAN
) {
    val total: Double get() = modalCup + modalTutup + modalSablon + feeMarketing + ongkirKirim + biayaLain + bahan - diskon
    val marginPersen: Double? get() = hargaJual?.takeIf { it > 0.0 }?.let { (it - total) / it * 100.0 }
    /** Odoo pricelist: harga yang memberi [targetMargin] dari HPP sekarang, dibulatkan ke atas per Rp 5. */
    val hargaSaran: Double get() = Math.ceil(total / (1 - targetMargin / 100.0) / 5.0) * 5.0
    val dibawahTarget: Boolean get() = marginPersen?.let { it < targetMargin - 0.05 } == true
}

/** Target margin bawaan untuk harga saran (tengah rentang margin "normal" 15-25%); bisa diganti per resep customer. */
const val TARGET_MARGIN_BAWAAN = 20.0

/** Analisis penjualan satu customer dalam satu periode (Odoo: sales analysis per customer). */
data class AnalisisCustomer(
    val customerId: String,
    val nama: String,
    val jumlahPesanan: Int,
    val omzet: Double,
    val laba: Double,
    val rataHariBayar: Double?,
    val piutang: Double
) {
    val marginPersen: Double? get() = omzet.takeIf { it > 0.0 }?.let { laba / it * 100.0 }
}

/**
 * Umur piutang per customer (aged receivable Odoo): sisa tagihan pesanan yang sudah dikirim, dikelompokkan menurut
 * lama lewat jatuh tempo. [tagihan] = (nomor invoice, tanggal, sisa), siap untuk pesan WA rekap.
 */
data class PiutangCustomer(
    val customerId: String,
    val nama: String,
    val phone: String?,
    val belumJatuhTempo: Double,
    val telat1sd30: Double,
    val telat31sd60: Double,
    val telatLebih60: Double,
    val hariTerlamaTelat: Int,
    val tagihan: List<Triple<String, String, Double>>
) {
    val total get() = belumJatuhTempo + telat1sd30 + telat31sd60 + telatLebih60
}

/** Saran order ke supplier (aturan min/max Odoo). [kodeBeli] = SKU supplier termurah untuk barang sejenis. */
data class SaranRestock(
    val kodeBarang: String,
    val namaBarang: String,
    val stok: Int,
    val masukPo: Int,
    val min: Int,
    val maks: Int,
    val qtySaran: Int,
    val supplier: String?,
    val kodeBeli: String,
    val hargaBeli: Double
)

/**
 * Qty saran restock: kalau perkiraan stok (stok + PO yang belum datang) <= minimal, order sampai maksimal,
 * dibulatkan ke atas per dus. Maksimal 0 = 2x minimal.
 */
fun qtyRestock(perkiraan: Int, min: Int, maks: Int, isiDus: Int): Int {
    if (min <= 0 || perkiraan > min) return 0
    val target = if (maks > min) maks else min * 2
    val dus = isiDus.coerceAtLeast(1)
    return ((target - perkiraan + dus - 1) / dus) * dus
}

/** "6x4", "6 x 4", "6,5×4" -> (6.0, 4.0) dalam cm; format lain = null. */
fun parseUkuranCm(s: String?): Pair<Double, Double>? {
    val m = Regex("""^\s*(\d+(?:[.,]\d+)?)\s*[xX×*]\s*(\d+(?:[.,]\d+)?)\s*$""").find(s ?: return null) ?: return null
    return m.groupValues[1].replace(',', '.').toDouble() to m.groupValues[2].replace(',', '.').toDouble()
}

/** Peringatan kalau logo lebih besar dari area cetak cup; null = muat / data belum lengkap. */
fun cekAreaCetak(ukuranLogo: String?, areaCetak: String?): String? {
    val (ll, lt) = parseUkuranCm(ukuranLogo) ?: return null
    val (al, at) = parseUkuranCm(areaCetak) ?: return null
    if (ll <= al && lt <= at) return null
    fun f(v: Double) = if (v % 1.0 == 0.0) v.toInt().toString() else v.toString()
    return "Logo ${f(ll)}x${f(lt)} cm lebih besar dari area cetak cup ${f(al)}x${f(at)} cm"
}

/** Tahap pipeline prospek (CRM Odoo versi sederhana). */
val TAHAP_PROSPEK = listOf("Baru", "Dihubungi", "Penawaran", "Deal", "Batal")

data class JatuhTempoRingkas(
    val hutangJumlah: Int,
    val hutangTotal: Double,
    val piutangJumlah: Int,
    val piutangTotal: Double
)

data class HargaSupplierBarang(
    val kodeBarang: String,
    val namaBarang: String,
    val supplier: String,
    val hargaBeli: Double,
    val ongkirPerPcs: Double,
    val tanggal: String,
    val rejectPersen: Double?
) {
    val hargaSampaiGudang: Double get() = hargaBeli + ongkirPerPcs
}

data class VendorSummary(
    val pos: List<PurchaseOrderEntity>,
    val hargaTerakhir: List<HargaBarangVendor>,
    val totalPembelian: Double,
    val utangBelumLunas: Double
)

/** [posTerbaruDulu] urut dari PO terbaru; per barang ambil harga PO terbaru dan PO sebelumnya (untuk naik/turun). */
fun hargaTerakhirPerBarang(posTerbaruDulu: List<Pair<PurchaseOrderEntity, List<PurchaseOrderItemEntity>>>): List<HargaBarangVendor> {
    val hasil = linkedMapOf<String, HargaBarangVendor>()
    for ((po, items) in posTerbaruDulu) {
        for (item in items) {
            val ada = hasil[item.kodeBarang]
            if (ada == null) {
                hasil[item.kodeBarang] = HargaBarangVendor(item.kodeBarang, item.namaBarang, item.hargaSatuan, po.tanggalPesan, null)
            } else if (ada.hargaSebelumnya == null) {
                hasil[item.kodeBarang] = ada.copy(hargaSebelumnya = item.hargaSatuan)
            }
        }
    }
    return hasil.values.toList()
}

/** Kategori modal pemilik/investor (mis. Andre): bukan pendapatan & bukan biaya, tidak dihitung di laba. */
val KATEGORI_EKUITAS = setOf("Setoran Modal", "Pengembalian Modal / Dividen")

/** Laba kas: tanpa pindah dana antar rekening sendiri dan tanpa transaksi modal. */
/** Saldo pembuka per rekening (jurnal pembuka Odoo: Kas lawan Ekuitas Saldo Awal), disimpan di cloud. Bukan pendapatan. */
const val KATEGORI_SALDO_AWAL = "Saldo Awal"
const val ID_SALDO_AWAL_KAS_TUNAI = "SALDO-AWAL-KAS-TUNAI"
fun dihitungDiLaba(kategori: String) = kategori != KATEGORI_TRANSFER_INTERNAL && kategori != KATEGORI_SALDO_AWAL && kategori !in KATEGORI_EKUITAS

/** Kategori kas keluar untuk ongkir kirim per pesanan (ditautkan lewat nomor invoice). */
const val KATEGORI_ONGKIR_KIRIM = "Ongkir Pengiriman"

/** Penanda mutasi stok tutup yang menempel di baris cup (bundling); nilainya masuk HPP pesanan. */
const val REF_TUTUP_BUNDLING = "(Bundling Tutup)"

/** Utang ke customer yang bisa dipotong ke pesanan berikutnya: kredit retur, kelebihan bayar, DP pesanan yang ditolak. */
val PREFIX_KREDIT_CUSTOMER = listOf("HTG-RETUR-", "HTG-LEBIH-", "HTG-REFUND-")

/**
 * Bahan produksi (cat sablon, lis, dll.): barang stok yang dibeli lewat PO/Barang Masuk seperti cup, tapi tidak dijual.
 * Odoo: consumable. Pemakaiannya dicatat sebagai KELUAR "PEMAKAIAN_PRODUKSI" dan dijurnal ke HPP, bukan kerugian.
 */
const val KATEGORI_BAHAN = "Bahan Produksi"
const val KELUAR_PEMAKAIAN_PRODUKSI = "PEMAKAIAN_PRODUKSI"
fun ProductEntity.isBahan(): Boolean = kategori.contains("bahan", ignoreCase = true)

/** Cup tersablon lebih: keluar dari stok polos, disimpan untuk order customer yang sama; SABLON_PAKAI = kembali dipakai. */
/** Modal sablon per pcs paling sering di Master List owner; dipakai kalau tarif mitra sablon belum diisi. */
const val MODAL_SABLON_BAWAAN = 40.0

const val TIPE_SABLON_LEBIH = "SABLON_LEBIH"
const val TIPE_SABLON_PAKAI = "SABLON_PAKAI"

/** Daftar alasan bawaan (Odoo: productivity loss / scrap reason); owner bisa mengubahnya di pengaturan produksi. */
val ALASAN_TELAT_BAWAAN = listOf(
    "Cup/bahan belum datang", "Desain belum ACC customer", "Screen rusak / buat ulang", "Tinta habis",
    "Mesin rusak", "Operator kurang", "Mati listrik", "Antrean penuh"
)
val ALASAN_REJECT_BAWAAN = listOf("Cup cacat dari pabrik", "Salah cetak", "Luntur / tidak rata", "Pecah / penyok")

/** Isian pengaturan (satu alasan per baris); kosong = daftar bawaan. */
fun daftarAlasan(teks: String?, bawaan: List<String>): List<String> =
    teks.orEmpty().lines().map { it.trim() }.filter { it.isNotBlank() }.ifEmpty { bawaan }

fun bobotUrgensi(urgency: String): Int = when (urgency.lowercase()) {
    "urgent" -> 4
    "tinggi" -> 3
    "rendah" -> 1
    else -> 2
}

/** Tanggal task "yyyy-MM-dd" atau "dd/MM/yyyy"; null kalau kosong/rusak. */
fun tanggalLokal(s: String): java.time.LocalDate? {
    val t = s.trim()
    if (t.isEmpty()) return null
    return runCatching {
        if (t.contains('/')) t.split('/').let { java.time.LocalDate.of(it[2].trim().toInt(), it[1].trim().toInt(), it[0].trim().toInt()) }
        else java.time.LocalDate.parse(t.take(10))
    }.getOrNull()
}

/** Ketidakcocokan PO vs barang diterima vs faktur supplier (Odoo: 3-way matching). */
data class SelisihPembelian(val poId: String, val nomorPO: String, val supplier: String, val masalah: List<String>)

/** Barang yang lama tidak keluar dari gudang. [hariDiam] null = belum pernah keluar sejak tercatat. */
data class StokLambat(val kodeBarang: String, val namaBarang: String, val stok: Int, val nilai: Double, val hariDiam: Int?)

/** Arah uang mutasi hasil impor rekening koran, disimpan di awal keterangan. */
const val PREFIX_MUTASI_MASUK = "[MASUK] "
const val PREFIX_MUTASI_KELUAR = "[KELUAR] "

/**
 * Kerugian persediaan ala akun Stock Loss Odoo: scrap & reject = rugi; selisih opname kurang = rugi, lebih = untung.
 * Selisih opname dibaca dari referensi "Stok Opname Gudang (Selisih: n)".
 */
fun kerugianPersediaan(movements: List<StockMovementEntity>): Double = movements.sumOf { m ->
    when (m.tipe) {
        "SCRAP", "REJECT" -> m.qty * m.hargaSatuan
        "OPNAME" -> -(Regex("""Selisih: (-?\d+)""").find(m.referensi)?.groupValues?.get(1)?.toIntOrNull() ?: 0) * m.hargaSatuan
        else -> 0.0
    }
}

/** Pembayaran non-tunai: kredit retur customer dipotong ke tagihan (tidak ada uang masuk/keluar). */
const val METODE_KREDIT_RETUR = "Kredit Retur"

/** Pembayaran invoice maksimal 3 kali: DP, cicilan, pelunasan. */
const val MAKS_PEMBAYARAN_INVOICE = 3

class IndopackRepository(private val db: AppDatabase) {

    private val productDao = db.productDao()
    private val stockMovementDao = db.stockMovementDao()
    private val customerDao = db.customerDao()
    private val customerSpecialPriceDao = db.customerSpecialPriceDao()
    private val invoiceDao = db.invoiceDao()
    private val invoiceItemDao = db.invoiceItemDao()
    private val paymentDao = db.paymentDao()
    private val suratJalanDao = db.suratJalanDao()
    private val expenseDao = db.expenseDao()
    private val initialBalanceDao = db.initialBalanceDao()
    private val cashflowTransactionDao = db.cashflowTransactionDao()
    private val cashflowCategoryDao = db.cashflowCategoryDao()
    private val hutangPiutangDao = db.hutangPiutangDao()
    private val productionTaskDao = db.productionTaskDao()
    private val supplierDao = db.supplierDao()
    private val purchaseOrderDao = db.purchaseOrderDao()
    private val masterLookupDao = db.masterLookupDao()
    private val companyProfileDao = db.companyProfileDao()
    private val activityLogDao = db.activityLogDao()
    private val returBarangDao = db.returBarangDao()
    private val bankMutationDao = db.bankMutationDao()
    private val priceHistoryDao = db.priceHistoryDao()
    private val productBomDao = db.productBomDao()
    private val stockBatchDao = db.stockBatchDao()
    private val jurnalDao = db.jurnalDao()
    private val prospekDao = db.prospekDao()
    private val hppCustomerDao = db.hppCustomerDao()
    private val postingMutex = kotlinx.coroutines.sync.Mutex()

    // ----------------------------------------------------
    // 1. MASTER DATA BARANG & STOK
    // ----------------------------------------------------
    fun getAllProductsFlow(): Flow<List<ProductEntity>> = productDao.getAllProductsFlow()
    suspend fun getAllProducts(): List<ProductEntity> = productDao.getAllProducts()
    fun getProductsByCategoryFlow(kategori: String): Flow<List<ProductEntity>> = productDao.getProductsByCategoryFlow(kategori)
    fun searchProductsFlow(query: String): Flow<List<ProductEntity>> = productDao.searchProductsFlow(query)
    fun getLowStockProductsFlow(): Flow<List<ProductEntity>> = productDao.getLowStockProductsFlow()
    suspend fun getLowStockProducts(): List<ProductEntity> = productDao.getLowStockProducts()

    suspend fun getProductByKode(kode: String): ProductEntity? = productDao.getProductByKode(kode)

    /**
     * Generates the next model number for a given material+ukuran+kategori combination.
     * Scans existing products, extracts the numeric suffix from model codes (e.g. C007 → 7),
     * finds the maximum, and returns the next sequential value (e.g. C008).
     * Prefix is "C" for BODY, "L" for TUTUP.
     * If no existing products match, starts from C001 or L001.
     */
    suspend fun generateNextModelNumber(material: String, ukuran: String, kategori: String): String = withContext(Dispatchers.IO) {
        val prefix = if (kategori.equals("TUTUP", ignoreCase = true)) "L" else "C"
        val existingModels = productDao.getModelsByMaterialUkuranKategori(material, ukuran, kategori)

        val maxNum = existingModels.mapNotNull { model ->
            // Extract numeric part: "C007" → 7, "L003" → 3, "C12" → 12
            model.trimStart { !it.isDigit() }
                .trimEnd { !it.isDigit() }
                .toIntOrNull()
                ?: model.filter { it.isDigit() }.toIntOrNull()
        }.maxOrNull() ?: 0

        val nextNum = maxNum + 1
        "$prefix${nextNum.toString().padStart(3, '0')}"
    }


    private val stokSyncMutex = kotlinx.coroutines.sync.Mutex()

    private suspend fun syncProductByKodeSafely(kodeBarang: String) {
        try {
            // Selisih dihitung & dicatat terkirim dulu (antri offline di Firestore), baru dikirim: tidak ada selisih yang terkirim dua kali
            val (prod, delta) = stokSyncMutex.withLock {
                val p = productDao.getProductByKode(kodeBarang) ?: return
                val d = p.stockQty - p.stokTersinkron
                if (d != 0) productDao.tambahStokTersinkron(kodeBarang, d)
                p to d
            }
            com.gudangku.admin.sync.FirestoreSyncManager.syncProduct(prod, delta)
        } catch (e: Exception) {
            android.util.Log.e("IndopackRepository", "Gagal sync product: ${e.message}")
        }
    }

    suspend fun saveProduct(product: ProductEntity, isNew: Boolean) = withContext(Dispatchers.IO) {
        db.withTransaction {
            if (isNew) {
                // Kode yang sudah dipakai tidak boleh menimpa barang lain (upsert akan menimpanya diam-diam)
                productDao.getProductByKode(product.kodeBarang)?.let { existing ->
                    throw IllegalStateException(
                        if (existing.isArchived) "Kode ${product.kodeBarang} dipakai barang yang diarsip (${existing.namaBarang}). Pulihkan dari kategori Barang Diarsip."
                        else "Kode ${product.kodeBarang} sudah dipakai oleh ${existing.namaBarang}."
                    )
                }
                productDao.insertProduct(product)
                if (product.stockQty > 0) {
                    val movement = StockMovementEntity(
                        tanggal = Formatters.getCurrentDateTimeStr(),
                        kodeBarang = product.kodeBarang,
                        tipe = "STOK_AWAL",
                        qty = product.stockQty,
                        referensi = "Stok Awal Master Barang",
                        saldoSetelah = product.stockQty,
                        catatan = "Barang baru dibuat",
                        hargaSatuan = product.hargaBeli
                    )
                    stockMovementDao.insertMovement(movement)
                    recordIncomingStockBatch(product.kodeBarang, product.stockQty, product.hargaBeli, "STOK AWAL")
                }
                logActivity(
                    tipe = "PRODUCT",
                    judul = "Barang Baru Ditambahkan",
                    deskripsi = "Kode: ${product.kodeBarang} - ${product.namaBarang} (Stok: ${product.stockQty})",
                    refId = product.kodeBarang
                )
            } else {
                val oldProd = productDao.getProductByKode(product.kodeBarang)
                if (oldProd != null) {
                    val today = Formatters.getCurrentDateStr()
                    if (product.hargaBeli != oldProd.hargaBeli) {
                        priceHistoryDao.insertHistory(
                            PriceHistoryEntity(
                                kodeBarang = product.kodeBarang,
                                jenis = "BELI",
                                hargaLama = oldProd.hargaBeli,
                                hargaBaru = product.hargaBeli,
                                tanggal = today,
                                sumber = "MANUAL"
                            )
                        )
                    }
                    val oldJual = oldProd.hargaJual.takeIf { it > 0 } ?: oldProd.harga
                    val newJual = product.hargaJual.takeIf { it > 0 } ?: product.harga
                    if (newJual != oldJual) {
                        priceHistoryDao.insertHistory(
                            PriceHistoryEntity(
                                kodeBarang = product.kodeBarang,
                                jenis = "JUAL",
                                hargaLama = oldJual,
                                hargaBaru = newJual,
                                tanggal = today,
                                sumber = "MANUAL"
                            )
                        )
                    }
                }
                // Stok hanya berubah lewat mutasi (barang masuk, opname, penjualan), bukan lewat edit master
                productDao.updateProduct(product.copy(stockQty = oldProd?.stockQty ?: product.stockQty, isArchived = oldProd?.isArchived ?: false))
                logActivity(
                    tipe = "PRODUCT",
                    judul = "Barang Diperbarui",
                    deskripsi = "Kode: ${product.kodeBarang} - ${product.namaBarang}",
                    refId = product.kodeBarang
                )
            }
        }
        syncProductByKodeSafely(product.kodeBarang)
    }

    fun getPriceHistoryByProductFlow(kodeBarang: String): Flow<List<PriceHistoryEntity>> =
        priceHistoryDao.getHistoryByProductFlow(kodeBarang)

    suspend fun countCustomerSpecialPricesForProduct(kodeBarang: String): Int = withContext(Dispatchers.IO) {
        customerSpecialPriceDao.countSpecialPricesByProduct(kodeBarang)
    }

    suspend fun updateProductPricesQuick(
        kodeBarang: String,
        newHargaBeli: Double,
        newHargaJual: Double,
        sumber: String = "MANUAL"
    ) = withContext(Dispatchers.IO) {
        db.withTransaction {
            val prod = productDao.getProductByKode(kodeBarang) ?: return@withTransaction
            val oldBeli = prod.hargaBeli
            val oldJual = prod.hargaJual.takeIf { it > 0 } ?: prod.harga
            val today = Formatters.getCurrentDateStr()

            if (newHargaBeli != oldBeli) {
                priceHistoryDao.insertHistory(
                    PriceHistoryEntity(
                        kodeBarang = kodeBarang,
                        jenis = "BELI",
                        hargaLama = oldBeli,
                        hargaBaru = newHargaBeli,
                        tanggal = today,
                        sumber = sumber
                    )
                )
            }

            if (newHargaJual != oldJual) {
                priceHistoryDao.insertHistory(
                    PriceHistoryEntity(
                        kodeBarang = kodeBarang,
                        jenis = "JUAL",
                        hargaLama = oldJual,
                        hargaBaru = newHargaJual,
                        tanggal = today,
                        sumber = sumber
                    )
                )
            }

            productDao.updatePrices(
                kode = kodeBarang,
                hargaBeli = newHargaBeli,
                hargaJual = newHargaJual,
                updatedAt = System.currentTimeMillis()
            )

            logActivity(
                tipe = "HARGA",
                judul = "Ubah Harga ($sumber)",
                deskripsi = "$kodeBarang (${prod.namaBarang}): Beli ${Formatters.formatRupiah(oldBeli)} -> ${Formatters.formatRupiah(newHargaBeli)}, Jual ${Formatters.formatRupiah(oldJual)} -> ${Formatters.formatRupiah(newHargaJual)}",
                refId = kodeBarang
            )
        }
        syncProductByKodeSafely(kodeBarang)
    }

    suspend fun batchUpdatePricesFromExcel(
        items: List<com.gudangku.admin.utils.PriceUpdateItemPreview>
    ): Int = withContext(Dispatchers.IO) {
        db.withTransaction {
            var count = 0
            val today = Formatters.getCurrentDateStr()
            for (item in items) {
                if (!item.isSelected) continue
                val prod = productDao.getProductByKode(item.kodeBarang) ?: continue
                val oldBeli = prod.hargaBeli
                val oldJual = prod.hargaJual.takeIf { it > 0 } ?: prod.harga

                val finalBeli = if (item.isBeliChanged) item.hargaBeliBaru else oldBeli
                val finalJual = if (item.isJualChanged) item.hargaJualBaru else oldJual

                if (item.isBeliChanged && finalBeli != oldBeli) {
                    priceHistoryDao.insertHistory(
                        PriceHistoryEntity(
                            kodeBarang = item.kodeBarang,
                            jenis = "BELI",
                            hargaLama = oldBeli,
                            hargaBaru = finalBeli,
                            tanggal = today,
                            sumber = "IMPORT"
                        )
                    )
                }

                if (item.isJualChanged && finalJual != oldJual) {
                    priceHistoryDao.insertHistory(
                        PriceHistoryEntity(
                            kodeBarang = item.kodeBarang,
                            jenis = "JUAL",
                            hargaLama = oldJual,
                            hargaBaru = finalJual,
                            tanggal = today,
                            sumber = "IMPORT"
                        )
                    )
                }

                productDao.updatePrices(
                    kode = item.kodeBarang,
                    hargaBeli = finalBeli,
                    hargaJual = finalJual,
                    updatedAt = System.currentTimeMillis()
                )
                count++
            }

            logActivity(
                tipe = "HARGA",
                judul = "Update Harga Massal (IMPORT)",
                deskripsi = "Berhasil mengupdate harga untuk $count barang dari file Excel Master",
                refId = "IMPORT-EXCEL"
            )
            count
        }
    }

    /**
     * Barang yang sudah punya riwayat (mutasi stok / pesanan) diarsip, bukan dihapus, supaya riwayatnya utuh.
     * Barang tanpa riwayat (salah input) benar-benar dihapus. Return true jika diarsip.
     */
    suspend fun deleteProduct(product: ProductEntity): Boolean = withContext(Dispatchers.IO) {
        val archived = db.withTransaction {
            val current = productDao.getProductByKode(product.kodeBarang) ?: return@withTransaction false
            val hasHistory = stockMovementDao.countByProduct(current.kodeBarang) > 0 ||
                invoiceItemDao.countByProduct(current.kodeBarang) > 0
            if (!hasHistory) {
                productDao.deleteProduct(current)
                logActivity("PRODUCT", "Barang Dihapus", "Kode: ${current.kodeBarang} - ${current.namaBarang}", current.kodeBarang)
                return@withTransaction false
            }
            if (current.stockQty != 0) {
                throw IllegalStateException("Stok ${current.namaBarang} masih ${current.stockQty}. Nolkan dulu lewat Stok Opname sebelum diarsip.")
            }
            productDao.setArchived(current.kodeBarang, true)
            logActivity("PRODUCT", "Barang Diarsip", "Kode: ${current.kodeBarang} - ${current.namaBarang} (riwayat tetap tersimpan)", current.kodeBarang)
            true
        }
        if (archived) syncProductByKodeSafely(product.kodeBarang)
        else try { com.gudangku.admin.sync.FirestoreSyncManager.deleteProductFromCloud(product.kodeBarang) } catch (_: Exception) {}
        archived
    }

    fun getArchivedProductsFlow(): Flow<List<ProductEntity>> = productDao.getArchivedProductsFlow()

    suspend fun restoreProduct(kodeBarang: String) = withContext(Dispatchers.IO) {
        productDao.setArchived(kodeBarang, false)
        logActivity("PRODUCT", "Barang Dipulihkan", "Kode: $kodeBarang", kodeBarang)
        syncProductByKodeSafely(kodeBarang)
    }

    // Auto-generate Kode Barang
    suspend fun generateNextProductCode(material: String, ukuran: String, bottomType: String, warna: String): String = withContext(Dispatchers.IO) {
        val cleanMat = material.uppercase().trim().ifEmpty { "PP" }
        val cleanUkuran = ukuran.uppercase().replace(" ", "").trim().ifEmpty { "16OZ" }
        val count = productDao.countByMaterialAndUkuran(material, ukuran) + 1
        val codeSeq = String.format("%03d", count)
        val typeCode = when {
            bottomType.contains("Oval", ignoreCase = true) -> "O"
            bottomType.contains("Flat", ignoreCase = true) -> "F"
            bottomType.contains("U-Cup", ignoreCase = true) -> "U"
            else -> "X"
        }
        val colorCode = when {
            warna.contains("Bening", ignoreCase = true) -> "BNG"
            warna.contains("Hitam", ignoreCase = true) -> "HTM"
            warna.contains("Putih", ignoreCase = true) -> "PTE"
            warna.contains("Frosted", ignoreCase = true) -> "FROST"
            else -> "STD"
        }
        "$cleanMat-$cleanMat$cleanUkuran-C$codeSeq-$typeCode-$colorCode"
    }

    // ----------------------------------------------------
    // 1B. BILL OF MATERIALS (BOM) & HPP MODULAR
    // ----------------------------------------------------
    fun getBomByProductFlow(kodeBarang: String): Flow<ProductBomEntity?> = productBomDao.getBomByProductFlow(kodeBarang)
    suspend fun getBomByProduct(kodeBarang: String): ProductBomEntity? = productBomDao.getBomByProduct(kodeBarang)

    /** Estimasi modal per pcs untuk badge margin: (total, porsi tutup). Sama dengan snapshot saat konfirmasi. */
    suspend fun estimateModal(kodeBarang: String, customerId: String? = null): Pair<Double, Double> = withContext(Dispatchers.IO) {
        rincianHpp(customerId, kodeBarang).let { it.total to it.modalTutup }
    }

    /**
     * HPP per pcs: resep khusus customer, kalau tidak ada resep standar barang, kalau tidak ada modal stok saja.
     * Modal cup & tutup SELALU dari harga beli di stok (Odoo: cost produk), bukan diketik di resep.
     */
    suspend fun rincianHpp(customerId: String?, kodeBarang: String): RincianHpp {
        val cup = productDao.getProductByKode(kodeBarang)?.hargaBeli ?: 0.0
        fun biayaKustom(catatan: String?) = com.gudangku.admin.utils.BomPillarHelper.parseCustomPillars(catatan).second.sumOf { it.amount }
        suspend fun biayaBahan(catatan: String?) = com.gudangku.admin.utils.BomPillarHelper.parseBahan(catatan)
            .sumOf { b -> b.perPcs * (productDao.getProductByKode(b.kode)?.hargaBeli ?: 0.0) }
        customerId?.let { hppCustomerDao.get(it, kodeBarang) }?.let { h ->
            val tutup = h.kodeTutup?.let { productDao.getProductByKode(it)?.hargaBeli } ?: 0.0
            return RincianHpp("Customer", cup, tutup, h.modalSablon, h.feeMarketing, h.ongkirKirim, h.diskon, biayaKustom(h.catatan), h.hargaJual.takeIf { it > 0.0 },
                biayaBahan(h.catatan), h.targetMargin.takeIf { it > 0.0 } ?: TARGET_MARGIN_BAWAAN)
        }
        productBomDao.getBomByProduct(kodeBarang)?.let { b ->
            return RincianHpp("Standar", cup, b.modalTutup, b.modalSablon, b.feeMarketing, b.ongkirEst, b.diskon, biayaKustom(b.catatan), null, biayaBahan(b.catatan))
        }
        return RincianHpp("Stok", cup, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, null)
    }

    fun hppCustomerFlow(customerId: String): Flow<List<HppCustomerEntity>> = hppCustomerDao.getByCustomerFlow(customerId)
    fun customerDenganHppFlow(): Flow<List<String>> = hppCustomerDao.customerIdsFlow()

    /** Simpan resep HPP customer. Harga jualnya juga jadi harga khusus customer (dipakai otomatis di form invoice). */
    suspend fun simpanHppCustomer(h: HppCustomerEntity) = withContext(Dispatchers.IO) {
        val bersih = h.copy(id = "${h.customerId}|${h.kodeBarang}", updatedAt = System.currentTimeMillis())
        hppCustomerDao.upsert(bersih)
        if (bersih.hargaJual > 0.0) saveCustomerSpecialPrice(bersih.customerId, bersih.kodeBarang, bersih.hargaJual)
        try { com.gudangku.admin.sync.FirestoreSyncManager.syncHppCustomer(bersih) } catch (_: Exception) {}
        logActivity("PRODUCT", "HPP Customer Disimpan", "${bersih.kodeBarang} untuk customer ${bersih.customerId}", bersih.id)
    }

    suspend fun hapusHppCustomer(id: String) = withContext(Dispatchers.IO) {
        hppCustomerDao.deleteById(id)
        try { com.gudangku.admin.sync.FirestoreSyncManager.deleteHppCustomerFromCloud(id) } catch (_: Exception) {}
    }

    /** Salin semua resep HPP dari satu customer ke customer lain (yang sudah ada di tujuan ditimpa). */
    suspend fun salinHppCustomer(dariCustomerId: String, keCustomerId: String): Int = withContext(Dispatchers.IO) {
        val sumber = hppCustomerDao.getByCustomer(dariCustomerId)
        sumber.forEach { simpanHppCustomer(it.copy(customerId = keCustomerId)) }
        sumber.size
    }

    /** Resep standar (dipakai customer yang belum punya resep sendiri). Modal cup tetap dari stok, harga beli tidak diubah. */
    suspend fun simpanHppStandar(kodeBarang: String, modalTutup: Double, modalSablon: Double, feeMarketing: Double, ongkir: Double, diskon: Double, catatan: String?) {
        val cup = productDao.getProductByKode(kodeBarang)?.hargaBeli ?: 0.0
        val kustom = com.gudangku.admin.utils.BomPillarHelper.parseCustomPillars(catatan).second.sumOf { it.amount }
        saveProductBom(
            ProductBomEntity(
                kodeBarang = kodeBarang, modalCup = cup, modalTutup = modalTutup, modalSablon = modalSablon, feeMarketing = feeMarketing,
                ongkirEst = ongkir, diskon = diskon, totalHpp = cup + modalTutup + modalSablon + feeMarketing + ongkir + kustom - diskon, catatan = catatan
            )
        )
    }

    /**
     * Perbaikan data lama: dulu menyimpan Resep HPP menimpa harga beli stok dengan total HPP (sudah termasuk marketing,
     * ongkir, dll). Kembalikan harga beli ke modal cup resepnya. Aman dipanggil berulang (hanya yang masih tercampur).
     */
    suspend fun perbaikiModalTercampur(): Int = withContext(Dispatchers.IO) {
        var n = 0
        for (b in productBomDao.getAllBoms()) {
            val p = productDao.getProductByKode(b.kodeBarang) ?: continue
            if (b.modalCup <= 0.0 || Math.abs(b.totalHpp - b.modalCup) < 0.5 || Math.abs(p.hargaBeli - b.totalHpp) >= 0.5) continue
            productDao.updatePrices(p.kodeBarang, hargaBeli = b.modalCup, hargaJual = p.hargaJual)
            priceHistoryDao.insertHistory(
                PriceHistoryEntity(kodeBarang = p.kodeBarang, jenis = "BELI", hargaLama = p.hargaBeli, hargaBaru = b.modalCup,
                    tanggal = Formatters.getCurrentDateStr(), sumber = "PERBAIKAN_HPP")
            )
            syncProductByKodeSafely(p.kodeBarang)
            n++
        }
        n
    }
    fun getAllBomsFlow(): Flow<List<ProductBomEntity>> = productBomDao.getAllBomsFlow()
    suspend fun getAllBoms(): List<ProductBomEntity> = productBomDao.getAllBoms()

    suspend fun saveProductBom(bom: ProductBomEntity) = withContext(Dispatchers.IO) {
        db.withTransaction {
            // Odoo: resep HPP tidak mengubah harga beli stok (modal persediaan hanya harga beli + ongkir pabrik)
            productBomDao.insertOrUpdateBom(bom)
            try { com.gudangku.admin.sync.FirestoreSyncManager.syncHppStandar(bom) } catch (_: Exception) {}
            logActivity(
                tipe = "PRODUCT",
                judul = "Update Resep BOM / HPP",
                deskripsi = "BOM ${bom.kodeBarang} diatur: Total HPP Rp ${bom.totalHpp}/pcs",
                refId = bom.kodeBarang
            )
        }
    }

    suspend fun deleteProductBom(kodeBarang: String) = withContext(Dispatchers.IO) {
        productBomDao.deleteBomByKode(kodeBarang)
        try { com.gudangku.admin.sync.FirestoreSyncManager.deleteHppStandarFromCloud(kodeBarang) } catch (_: Exception) {}
    }

    /** Resep standar lama yang hanya ada di HP ini diunggah supaya HP lain ikut punya (aman diulang). */
    suspend fun unggahResepStandar() = withContext(Dispatchers.IO) {
        productBomDao.getAllBoms().forEach { com.gudangku.admin.sync.FirestoreSyncManager.syncHppStandar(it) }
    }

    // ----------------------------------------------------
    // 2. MANAJEMEN STOCK & MUTASI
    // ----------------------------------------------------
    fun getAllStockMovementsFlow(): Flow<List<StockMovementEntity>> = stockMovementDao.getAllMovementsFlow()
    fun getStockMovementsByProduct(kode: String): Flow<List<StockMovementEntity>> = stockMovementDao.getMovementsByProduct(kode)

    suspend fun recordManualStockMovement(
        kodeBarang: String,
        qty: Int,
        tipe: String, // MASUK, KELUAR, RETUR
        referensi: String,
        catatan: String? = null,
        supplierId: String? = null,
        kategoriKeluarManual: String? = null,
        tujuanManual: String? = null,
        hargaSatuan: Double? = null,
        fotoLampiranPath: String? = null
    ) = withContext(Dispatchers.IO) {
        db.withTransaction {
            val prod = productDao.getProductByKode(kodeBarang)
                ?: throw IllegalArgumentException("Barang dengan kode $kodeBarang tidak ditemukan!")

            val newStock = when (tipe) {
                "MASUK", "RETUR" -> prod.stockQty + qty
                "KELUAR" -> prod.stockQty - qty
                else -> prod.stockQty
            }
            productDao.updateStock(kodeBarang, newStock)

            val finalHarga = hargaSatuan ?: prod.hargaBeli
            val movement = StockMovementEntity(
                tanggal = Formatters.getCurrentDateTimeStr(),
                kodeBarang = kodeBarang,
                tipe = tipe,
                qty = qty,
                referensi = referensi,
                saldoSetelah = newStock,
                catatan = catatan,
                supplierId = supplierId,
                kategoriKeluarManual = kategoriKeluarManual,
                tujuanManual = tujuanManual,
                hargaSatuan = finalHarga,
                fotoLampiranPath = fotoLampiranPath
            )
            stockMovementDao.insertMovement(movement)

            if (tipe == "MASUK" && qty > 0) {
                recordIncomingStockBatch(
                    kodeBarang = kodeBarang,
                    qty = qty,
                    hppSatuan = finalHarga,
                    noPoOrRef = referensi
                )
            }

            logActivity(
                tipe = "STOCK",
                judul = "Pergerakan Stok ($tipe)",
                deskripsi = "$kodeBarang (${prod.namaBarang}) sejumlah $qty PCS. Saldo: $newStock PCS. Ref: $referensi",
                refId = kodeBarang
            )
        }
        syncProductByKodeSafely(kodeBarang)
    }

    suspend fun recordIncomingStockBatch(
        kodeBarang: String,
        qty: Int,
        hppSatuan: Double,
        noPoOrRef: String,
        tanggalMillis: Long = System.currentTimeMillis()
    ) = withContext(Dispatchers.IO) {
        if (qty <= 0) return@withContext
        val batch = StockBatchEntity(
            id = "BATCH-${System.currentTimeMillis()}-${(100..999).random()}",
            kodeBarang = kodeBarang,
            noPoPabrik = noPoOrRef,
            tanggalMasuk = tanggalMillis,
            qtyMasuk = qty,
            qtyTersisa = qty,
            hargaBeliPabrik = hppSatuan
        )
        stockBatchDao.insertBatch(batch)
    }

    suspend fun consumeStockFifo(kodeBarang: String, qtyNeeded: Int): Double = withContext(Dispatchers.IO) {
        if (qtyNeeded <= 0) return@withContext 0.0
        val batches = stockBatchDao.getAvailableBatchesFifo(kodeBarang)
        var remainingToConsume = qtyNeeded
        var totalCost = 0.0
        var consumedCount = 0

        for (batch in batches) {
            if (remainingToConsume <= 0) break
            val take = Math.min(batch.qtyTersisa, remainingToConsume)
            val newQtyTersisa = batch.qtyTersisa - take
            stockBatchDao.updateRemainingQty(batch.id, newQtyTersisa)
            totalCost += take * batch.hargaBeliPabrik
            consumedCount += take
            remainingToConsume -= take
        }

        // Fallback jika batch tidak mencukupi (stok awal atau defisit make-to-order)
        if (remainingToConsume > 0) {
            val prod = productDao.getProductByKode(kodeBarang)
            val fallbackHpp = prod?.hargaBeli ?: 0.0
            totalCost += remainingToConsume * fallbackHpp
            consumedCount += remainingToConsume
        }

        if (consumedCount > 0) totalCost / consumedCount else 0.0
    }

    fun getBatchesForProductFlow(kodeBarang: String): Flow<List<StockBatchEntity>> =
        stockBatchDao.getBatchesForProductFlow(kodeBarang)

    suspend fun performStockOpname(kodeBarang: String, stokFisik: Int, catatan: String? = null) = withContext(Dispatchers.IO) {
        db.withTransaction {
            val prod = productDao.getProductByKode(kodeBarang)
                ?: throw IllegalArgumentException("Barang tidak ditemukan!")
            val selisih = stokFisik - prod.stockQty
            if (selisih == 0) return@withTransaction

            productDao.updateStock(kodeBarang, stokFisik)
            // Batch FIFO ikut disesuaikan (ala Inventory Adjustment Odoo): kurang -> keluar FIFO, lebih -> batch baru
            val nilaiPerPcs = if (selisih < 0) {
                consumeStockFifo(kodeBarang, -selisih)
            } else {
                recordIncomingStockBatch(kodeBarang, selisih, prod.hargaBeli, "OPNAME")
                prod.hargaBeli
            }

            // Bahan produksi yang berkurang saat opname = terpakai untuk produksi (masuk HPP), bukan barang hilang
            val pemakaian = prod.isBahan() && selisih < 0
            val movement = StockMovementEntity(
                tanggal = Formatters.getCurrentDateTimeStr(),
                kodeBarang = kodeBarang,
                tipe = if (pemakaian) "KELUAR" else "OPNAME",
                qty = Math.abs(selisih),
                referensi = if (pemakaian) "Pemakaian produksi (opname)" else "Stok Opname Gudang (Selisih: $selisih)",
                saldoSetelah = stokFisik,
                catatan = catatan ?: "Penyesuaian stok sistem ke fisik",
                kategoriKeluarManual = if (pemakaian) KELUAR_PEMAKAIAN_PRODUKSI else null,
                hargaSatuan = nilaiPerPcs
            )
            stockMovementDao.insertMovement(movement)

            logActivity(
                tipe = "OPNAME",
                judul = "Stok Opname: $kodeBarang",
                deskripsi = "Sistem: ${prod.stockQty} -> Fisik: $stokFisik (Selisih: $selisih)",
                refId = kodeBarang
            )
        }
        syncProductByKodeSafely(kodeBarang)
    }

    /** Sesi opname (inventory adjustment Odoo): hitungan banyak barang diterapkan sekaligus; yang sama dengan sistem dilewati. */
    /** Catat pemakaian bahan produksi (cat, lis, dll.) dengan modal FIFO; dijurnal ke HPP. */
    suspend fun catatPemakaianBahan(kodeBarang: String, qty: Int, catatan: String?) = withContext(Dispatchers.IO) {
        require(qty > 0) { "Jumlah pemakaian harus lebih dari 0" }
        db.withTransaction {
            val prod = productDao.getProductByKode(kodeBarang) ?: throw IllegalArgumentException("Barang tidak ditemukan")
            require(prod.isBahan()) { "${prod.namaBarang} bukan bahan produksi" }
            val sisa = prod.stockQty - qty
            productDao.updateStock(kodeBarang, sisa)
            val modal = consumeStockFifo(kodeBarang, qty).takeIf { it > 0.0 } ?: prod.hargaBeli
            stockMovementDao.insertMovement(
                StockMovementEntity(
                    tanggal = Formatters.getCurrentDateTimeStr(),
                    kodeBarang = kodeBarang,
                    tipe = "KELUAR",
                    qty = qty,
                    referensi = "Pemakaian produksi",
                    saldoSetelah = sisa,
                    catatan = catatan?.ifBlank { null },
                    kategoriKeluarManual = KELUAR_PEMAKAIAN_PRODUKSI,
                    hargaSatuan = modal
                )
            )
        }
        syncProductByKodeSafely(kodeBarang)
    }

    /**
     * Odoo 3-way matching untuk PO yang sudah diterima (90 hari terakhir): jumlah & harga yang diterima dibanding PO,
     * dan total faktur supplier dibanding nilai barang yang diterima (harga PO). Penerimaan dikenali dari "Ref: <nomor PO>".
     */
    suspend fun cocokPembelian(): List<SelisihPembelian> = withContext(Dispatchers.IO) {
        val batas = System.currentTimeMillis() - 90L * 24 * 60 * 60 * 1000
        val masuk = stockMovementDao.getAllMovements().filter { it.tipe == "MASUK" }
        val utangPerPo = hutangPiutangDao.getAllHutangPiutangFlow().first().filter { it.poId != null }.groupBy { it.poId }
        purchaseOrderDao.getAllPurchaseOrders().filter { it.status == "Diterima" && it.createdAt >= batas }.mapNotNull { po ->
            val items = purchaseOrderDao.getPOItems(po.id)
            val terima = masuk.filter { it.catatan?.contains("Ref: ${po.nomorPO}") == true }
            val qtyTerima = items.sumOf { i -> terima.filter { it.kodeBarang == i.kodeBarang }.sumOf { it.qty } }
            val ongkirPerPcs = if (qtyTerima > 0) po.ongkir / qtyTerima else 0.0
            val masalah = mutableListOf<String>()
            for (i in items) {
                val t = terima.filter { it.kodeBarang == i.kodeBarang }
                val q = t.sumOf { it.qty }
                if (q != i.qty) masalah += "${i.namaBarang}: dipesan ${Formatters.formatNumber(i.qty)}, diterima ${Formatters.formatNumber(q)}"
                if (q > 0 && i.hargaSatuan > 0.0) {
                    val hargaTerima = t.sumOf { it.qty * it.hargaSatuan } / q - ongkirPerPcs
                    if (Math.abs(hargaTerima - i.hargaSatuan) > maxOf(0.5, i.hargaSatuan * 0.01))
                        masalah += "${i.namaBarang}: harga PO ${Formatters.formatRupiah(i.hargaSatuan)}, dicatat ${Formatters.formatRupiah(hargaTerima)}"
                }
            }
            val nilaiTerima = items.sumOf { i -> terima.filter { it.kodeBarang == i.kodeBarang }.sumOf { it.qty } * i.hargaSatuan }
            utangPerPo[po.id].orEmpty().filter { it.statusFaktur == "TERBIT" }.sumOf { it.nominal }.takeIf { it > 0.0 }?.let { faktur ->
                if (Math.abs(faktur - nilaiTerima) > maxOf(1000.0, nilaiTerima * 0.01))
                    masalah += "Faktur ${Formatters.formatRupiah(faktur)}, nilai barang diterima ${Formatters.formatRupiah(nilaiTerima)} (selisih ${Formatters.formatRupiah(faktur - nilaiTerima)})"
            }
            masalah.takeIf { it.isNotEmpty() }?.let { SelisihPembelian(po.id, po.nomorPO, po.supplierId, it) }
        }
    }

    /** Barang ber-stok yang tidak keluar (terjual/terpakai) selama [hari] hari: modal yang mengendap. Urut dari nilai terbesar. */
    suspend fun stokLambatLaku(hari: Int, hariIni: String = Formatters.getCurrentDateStr()): List<StokLambat> = withContext(Dispatchers.IO) {
        val acuan = java.time.LocalDate.parse(normalTanggal(hariIni))
        val terakhirKeluar = stockMovementDao.getAllMovements().filter { it.tipe == "KELUAR" }
            .groupBy { it.kodeBarang }.mapValues { e -> e.value.maxOf { normalTanggal(it.tanggal).take(10) } }
        productDao.getAllProducts().filter { !it.isArchived && it.stockQty > 0 }.mapNotNull { p ->
            val diam = terakhirKeluar[p.kodeBarang]?.let { runCatching { java.time.temporal.ChronoUnit.DAYS.between(java.time.LocalDate.parse(it), acuan).toInt() }.getOrNull() }
            if (diam != null && diam < hari) return@mapNotNull null
            StokLambat(p.kodeBarang, p.namaBarang, p.stockQty, p.stockQty * p.hargaBeli, diam)
        }.sortedByDescending { it.nilai }
    }

    suspend fun terapkanSesiOpname(hitungan: Map<String, Int>, catatan: String): Int = withContext(Dispatchers.IO) {
        var berubah = 0
        for ((kode, fisik) in hitungan) {
            val p = productDao.getProductByKode(kode) ?: continue
            if (p.stockQty == fisik) continue
            performStockOpname(kode, fisik, catatan)
            berubah++
        }
        // Dicatat walau semua cocok, supaya pengingat opname bulanan tahu sesi sudah dilakukan
        logActivity("OPNAME_SESI", "Sesi Stok Opname", "${hitungan.size} barang dihitung, $berubah disesuaikan")
        berubah
    }

    suspend fun recordReturBarang(
        kodeBarang: String,
        qty: Int,
        isCustomerRetur: Boolean,
        alasan: String,
        referensiDoc: String
    ) = withContext(Dispatchers.IO) {
        db.withTransaction {
            val prod = productDao.getProductByKode(kodeBarang)
                ?: throw IllegalArgumentException("Barang dengan kode $kodeBarang tidak ditemukan!")

            val newStock = if (isCustomerRetur) prod.stockQty + qty else prod.stockQty - qty
            if (newStock < 0) throw IllegalArgumentException("Stok tidak mencukupi untuk retur ke supplier!")

            productDao.updateStock(kodeBarang, newStock)

            val tipeStr = if (isCustomerRetur) "RETUR_MASUK" else "RETUR_KELUAR"
            val refStr = referensiDoc.ifBlank { if (isCustomerRetur) "Retur Customer" else "Retur Supplier" }

            val movement = StockMovementEntity(
                tanggal = Formatters.getCurrentDateTimeStr(),
                kodeBarang = kodeBarang,
                tipe = tipeStr,
                qty = qty,
                referensi = refStr,
                saldoSetelah = newStock,
                catatan = alasan,
                kategoriKeluarManual = if (!isCustomerRetur) "RETUR_KE_SUPPLIER" else null,
                hargaSatuan = prod.hargaBeli
            )
            stockMovementDao.insertMovement(movement)

            logActivity(
                tipe = "RETUR",
                judul = if (isCustomerRetur) "Retur Masuk Customer" else "Retur Keluar Supplier",
                deskripsi = "$kodeBarang (${prod.namaBarang}) sejumlah $qty PCS. Saldo: $newStock PCS. Alasan: $alasan",
                refId = kodeBarang
            )
        }
        syncProductByKodeSafely(kodeBarang)
    }

    // ----------------------------------------------------
    // 3. CUSTOMER MASTER DATA & RIWAYAT
    // ----------------------------------------------------
    fun getAllCustomersFlow(): Flow<List<CustomerEntity>> = customerDao.getAllCustomersFlow()
    suspend fun getCustomerById(id: String): CustomerEntity? = customerDao.getCustomerById(id)
    fun getInvoicesByCustomerIdFlow(customerId: String): Flow<List<InvoiceEntity>> = invoiceDao.getInvoicesByCustomerIdFlow(customerId)

    suspend fun saveCustomer(customer: CustomerEntity) = withContext(Dispatchers.IO) {
        customerDao.insertCustomer(customer)
        logActivity(
            tipe = "CUSTOMER",
            judul = "Customer Disimpan",
            deskripsi = "${customer.namaCustomer} (${customer.namaBisnis ?: "-"})",
            refId = customer.id
        )
        try {
            com.gudangku.admin.sync.FirestoreSyncManager.syncCustomer(customer)
        } catch (e: Exception) {
            android.util.Log.e("IndopackRepository", "Gagal sync customer: ${e.message}")
        }
    }

    /** Tambah customer dari Master List lama; nama yang sudah ada (tanpa beda huruf besar/kecil) dilewati. */
    suspend fun imporCustomerLama(daftar: List<com.gudangku.admin.utils.ImporMasterList.CustomerLama>): Int = withContext(Dispatchers.IO) {
        val ada = customerDao.getAllCustomers().map { it.namaCustomer.trim().lowercase() }.toMutableSet()
        var baru = 0
        for ((i, c) in daftar.withIndex()) {
            if (!ada.add(c.nama.trim().lowercase())) continue
            saveCustomer(CustomerEntity(id = "CUST-${System.currentTimeMillis()}-$i", namaCustomer = c.nama.trim(), lokasi = c.lokasi))
            baru++
        }
        baru
    }

    // ---------- CRM: prospek ----------
    fun getProspekFlow(): Flow<List<ProspekEntity>> = prospekDao.getAllFlow()

    suspend fun simpanProspek(p: ProspekEntity) = withContext(Dispatchers.IO) {
        val baru = p.copy(updatedAt = System.currentTimeMillis())
        prospekDao.insert(baru)
        try { com.gudangku.admin.sync.FirestoreSyncManager.syncProspek(baru) } catch (_: Exception) {}
    }

    suspend fun hapusProspek(p: ProspekEntity) = withContext(Dispatchers.IO) {
        prospekDao.deleteById(p.id)
        try { com.gudangku.admin.sync.FirestoreSyncManager.deleteProspekFromCloud(p.id) } catch (_: Exception) {}
    }

    /** Prospek deal -> dibuatkan customer (nama, WA, lokasi terbawa). Mengembalikan id customer. */
    suspend fun jadikanCustomer(p: ProspekEntity): String = withContext(Dispatchers.IO) {
        p.customerId?.let { return@withContext it }
        val customer = CustomerEntity(id = "CUST-${System.currentTimeMillis()}", namaCustomer = p.nama, phone = p.wa, lokasi = p.lokasi)
        saveCustomer(customer)
        simpanProspek(p.copy(tahap = "Deal", customerId = customer.id))
        customer.id
    }

    // Harga Khusus Customer
    fun getSpecialPricesFlow(customerId: String): Flow<List<CustomerSpecialPriceEntity>> =
        customerSpecialPriceDao.getSpecialPricesFlow(customerId)

    suspend fun getCustomerPriceForProduct(customerId: String, kodeBarang: String): Double? = withContext(Dispatchers.IO) {
        hppCustomerDao.get(customerId, kodeBarang)?.hargaJual?.takeIf { it > 0.0 }
            ?: customerSpecialPriceDao.getSpecialPrice(customerId, kodeBarang)?.hargaKhusus
    }

    /** Isian bawaan form invoice dari riwayat customer (Odoo: last sale price, produk yang pernah dibeli). */
    data class KebiasaanCustomer(
        val printSablon: String?,
        val warnaSablon: String?,
        val hargaTerakhir: Map<String, Double>, // kode barang -> harga jual terakhir ke customer ini
        val barang: List<String> // kode barang yang pernah dipesan, terbaru dulu
    )

    suspend fun kebiasaanCustomer(customerId: String): KebiasaanCustomer = withContext(Dispatchers.IO) {
        val items = invoiceDao.getInvoicesByCustomerId(customerId) // terbaru dulu
            .filter { !it.statusPesanan.equals("Batal", ignoreCase = true) }
            .flatMap { invoiceItemDao.getItemsForInvoice(it.id) }
            .filter { !it.itemType.equals("TUTUP", ignoreCase = true) }
        val cetak = items.firstOrNull { !it.printSablon.isNullOrBlank() && it.printSablon != "Polos" }
        KebiasaanCustomer(
            printSablon = cetak?.printSablon,
            warnaSablon = cetak?.warnaSablon?.takeIf { it.isNotBlank() && it != "-" },
            hargaTerakhir = items.filter { it.hargaSatuan > 0.0 }.distinctBy { it.kodeBarang }.associate { it.kodeBarang to it.hargaSatuan },
            barang = items.map { it.kodeBarang }.distinct()
        )
    }

    /**
     * Isian bawaan HPP customer: modal sablon = tarif mitra sablon (kalau diisi) atau Rp40 (paling sering di Master List owner);
     * ongkir = rata-rata ongkir per pcs customer lain di kota yang sama.
     */
    suspend fun bawaanHpp(customerId: String?): Pair<Double, Double?> = withContext(Dispatchers.IO) {
        val sablon = supplierDao.getAllSuppliers().firstOrNull { it.tarifSablonPerPcs > 0 }?.tarifSablonPerPcs ?: MODAL_SABLON_BAWAAN
        val kota = customerId?.let { customerDao.getCustomerById(it)?.lokasi }?.trim()?.lowercase()?.takeIf { it.isNotBlank() }
        val ongkir = kota?.let { k ->
            val sekota = customerDao.getAllCustomers().filter { it.lokasi?.trim()?.lowercase() == k }.map { it.id }.toSet()
            hppCustomerDao.getAll().filter { it.customerId in sekota && it.ongkirKirim > 0.0 }.map { it.ongkirKirim }.takeIf { it.isNotEmpty() }?.average()
        }
        sablon to ongkir
    }

    /** Simpan alamat kirim baru ke customer (dipakai lagi di pesanan berikutnya). */
    suspend fun addCustomerAddress(customerId: String, alamat: String): CustomerEntity? = withContext(Dispatchers.IO) {
        val cust = customerDao.getCustomerById(customerId) ?: return@withContext null
        val bersih = alamat.trim()
        if (bersih.isEmpty() || bersih in cust.semuaAlamat()) return@withContext cust
        val updated = cust.copy(alamatLain = (cust.alamatLain.orEmpty().lines() + bersih).filter { it.isNotBlank() }.joinToString("\n"))
        customerDao.insertCustomer(updated)
        try { com.gudangku.admin.sync.FirestoreSyncManager.syncCustomer(updated) } catch (_: Exception) {}
        updated
    }

    suspend fun saveCustomerSpecialPrice(customerId: String, kodeBarang: String, harga: Double) = withContext(Dispatchers.IO) {
        val entity = CustomerSpecialPriceEntity(
            id = "SP-$customerId-$kodeBarang",
            customerId = customerId,
            kodeBarang = kodeBarang,
            hargaKhusus = harga
        )
        customerSpecialPriceDao.insertSpecialPrice(entity)
    }

    // ----------------------------------------------------
    // 4. INVOICE & MAKE-TO-ORDER ATOMIC CREATION
    // ----------------------------------------------------
    fun getAllInvoicesFlow(): Flow<List<InvoiceEntity>> = invoiceDao.getAllInvoicesFlow()
    suspend fun getAllInvoices(): List<InvoiceEntity> = invoiceDao.getAllInvoices()

    suspend fun generateNextInvoiceNumber(): String = withContext(Dispatchers.IO) {
        val calendar = Calendar.getInstance()
        val mm = String.format("%02d", calendar.get(Calendar.MONTH) + 1)
        val yy = String.format("%02d", calendar.get(Calendar.YEAR) % 100)
        val prefix = "INV/IPL/$mm/$yy/"

        // Perkiraan untuk tampilan form; nomor resmi diambil saat simpan (ambilNomorInvoiceResmi)
        "$prefix${String.format("%04d", urutanTerbesar(invoiceDao.getInvoiceNumbersWithPrefix(prefix), prefix) + 1)}"
    }

    private fun prefixInvoice(): String {
        val calendar = Calendar.getInstance()
        return "INV/IPL/${String.format("%02d", calendar.get(Calendar.MONTH) + 1)}/${String.format("%02d", calendar.get(Calendar.YEAR) % 100)}/"
    }

    private fun prefixPO() = "PO/IPL/${SimpleDateFormat("yyMM", Locale.getDefault()).format(Date())}/"

    /** Nomor invoice resmi saat disimpan (lihat nomorResmi). */
    suspend fun ambilNomorInvoiceResmi(): String = withContext(Dispatchers.IO) {
        val prefix = prefixInvoice()
        nomorResmi(prefix, 4, urutanTerbesar(invoiceDao.getInvoiceNumbersWithPrefix(prefix), prefix))
    }

    /** Nomor PO resmi saat disimpan (lihat nomorResmi). */
    suspend fun ambilNomorPOResmi(): String = withContext(Dispatchers.IO) {
        val prefix = prefixPO()
        nomorResmi(prefix, 3, urutanTerbesar(purchaseOrderDao.getAllPurchaseOrders().map { it.nomorPO }, prefix))
    }

    /**
     * Online: urutan dari server, sama untuk semua HP (seperti sequence Odoo).
     * Offline: urutan lokal + kode user (mis. "0015-J") supaya tidak bentrok dengan HP lain. Nomor tidak pernah diganti,
     * karena nomor invoice dipakai sebagai referensi di kas, mutasi stok & ongkir.
     */
    private suspend fun nomorResmi(prefix: String, digit: Int, lokalMax: Int): String {
        val server = com.gudangku.admin.sync.FirestoreSyncManager.ambilUrutanNomor(prefix.replace("/", "_").trimEnd('_'), lokalMax)
        val urut = String.format("%0${digit}d", server ?: (lokalMax + 1))
        return if (server != null) "$prefix$urut" else "$prefix$urut${kodeUserOffline()}"
    }

    // shortcut: kode = huruf depan email; dua HP dengan akun yang sama & sama-sama offline masih bisa bentrok
    // Nomor offline: inisial user + kode HP (2 karakter acak per instalasi), supaya dua HP dengan akun yang sama
    // tidak menghasilkan nomor kembar. Nomornya langsung sah dicetak, tidak perlu diganti saat online.
    private fun kodeUserOffline(): String = try {
        val inisial = com.gudangku.admin.auth.FirebaseAuthManager.getCurrentUser()?.email?.firstOrNull()?.uppercaseChar() ?: 'X'
        val prefs = com.gudangku.admin.GudangKuApp.instance.getSharedPreferences("perangkat", android.content.Context.MODE_PRIVATE)
        val kodeHp = prefs.getString("kode_hp", null) ?: (1..2).map { "ABCDEFGHJKLMNPQRSTUVWXYZ23456789".random() }
            .joinToString("").also { prefs.edit().putString("kode_hp", it).apply() }
        "-$inisial$kodeHp"
    } catch (_: Exception) {
        ""
    }

    suspend fun resolveMatchingLid(cupProduct: ProductEntity, warnaTutup: String): ProductEntity? = withContext(Dispatchers.IO) {
        if (warnaTutup.isBlank() || warnaTutup == "-") return@withContext null
        val allProducts = productDao.getAllProducts().filterNot { it.isArchived }
        val lidProducts = allProducts.filter {
            it.kategori.equals("TUTUP", ignoreCase = true) ||
            it.kategori.equals("Tutup Lid", ignoreCase = true) ||
            it.kodeBarang.startsWith("LID-", ignoreCase = true) ||
            it.kodeBarang.startsWith("CAP-", ignoreCase = true) ||
            it.namaBarang.contains("Tutup", ignoreCase = true) ||
            it.namaBarang.contains("Lid", ignoreCase = true)
        }

        if (lidProducts.isEmpty()) return@withContext null

        // 1. Filter yang cocok warna
        val colorMatches = lidProducts.filter {
            it.warna.contains(warnaTutup, ignoreCase = true) ||
            it.namaBarang.contains(warnaTutup, ignoreCase = true) ||
            it.kodeBarang.contains(warnaTutup, ignoreCase = true)
        }
        val candidates = if (colorMatches.isNotEmpty()) colorMatches else lidProducts

        // 2. Cocokkan ukuran cup (diameter/leher atau oz)
        val cupUkuran = cupProduct.ukuran.trim()
        if (cupUkuran.isNotBlank() && cupUkuran != "-") {
            val sizeMatch = candidates.find {
                it.ukuran.contains(cupUkuran, ignoreCase = true) ||
                it.namaBarang.contains(cupUkuran, ignoreCase = true)
            }
            if (sizeMatch != null) return@withContext sizeMatch
        }

        // 3. Fallback: ambil kandidat pertama
        candidates.firstOrNull()
    }

    suspend fun createInvoiceAtomic(
        invoice: InvoiceEntity,
        items: List<InvoiceItemEntity>,
        buktiDpPath: String? = null,
        catatKeCashflow: Boolean = false,
        rekeningSumber: String = "BCA"
    ) = withContext(Dispatchers.IO) {
        validateMoq(items)
        db.withTransaction {
            confirmInvoiceInTransaction(invoice, items, buktiDpPath, catatKeCashflow, rekeningSumber)
        }
        syncInvoiceAndItems(invoice.id, items)
    }

    private fun validateMoq(items: List<InvoiceItemEntity>) {
        require(items.isNotEmpty()) { "Pilih minimal 1 barang untuk pesanan ini!" }
        // MOQ per barang tidak memblokir: pesanan di bawah MOQ masuk Persetujuan Owner (lihat confirmInvoiceInTransaction)
        for (it in items) {
            require(it.qty > 0) { "Qty ${it.namaBarang} harus lebih dari 0." }
        }
    }

    /** Simpan pesanan sebagai Draft: tidak memotong stok, tidak membuat produksi/surat jalan/pembayaran. */
    suspend fun saveDraftInvoice(invoice: InvoiceEntity, items: List<InvoiceItemEntity>) = withContext(Dispatchers.IO) {
        validateMoq(items)
        db.withTransaction {
            invoiceDao.insertInvoice(
                invoice.copy(statusApproval = "Draft", statusPesanan = "Draft", remainingAmount = invoice.totalAkhir)
            )
            invoiceItemDao.insertItems(items)
            logActivity(
                tipe = "INVOICE",
                judul = "Draft Pesanan: ${invoice.nomorInvoice}",
                deskripsi = "Total ${Formatters.formatRupiah(invoice.totalAkhir)} • belum memotong stok",
                refId = invoice.id
            )
        }
        syncInvoiceAndItems(invoice.id, items)
    }

    /** Konfirmasi draft: menjalankan semua efek pesanan (approval, stok, DP, produksi, surat jalan). */
    suspend fun confirmDraftInvoice(
        invoiceId: String,
        dpDiterima: Boolean,
        rekeningSumber: String = "BCA",
        buktiDpPath: String? = null
    ) = withContext(Dispatchers.IO) {
        var items: List<InvoiceItemEntity> = emptyList()
        db.withTransaction {
            val inv = invoiceDao.getInvoiceById(invoiceId) ?: throw IllegalArgumentException("Pesanan tidak ditemukan")
            if (inv.statusApproval != "Draft") throw IllegalStateException("Pesanan ${inv.nomorInvoice} sudah dikonfirmasi.")
            items = invoiceItemDao.getItemsForInvoice(invoiceId)
            validateMoq(items)
            confirmInvoiceInTransaction(inv.copy(statusPesanan = "Diproses"), items, buktiDpPath, dpDiterima, rekeningSumber)
        }
        syncInvoiceAndItems(invoiceId, items)
    }

    suspend fun deleteDraftInvoice(invoiceId: String) = withContext(Dispatchers.IO) {
        db.withTransaction {
            val inv = invoiceDao.getInvoiceById(invoiceId) ?: return@withTransaction
            if (inv.statusApproval != "Draft") throw IllegalStateException("Hanya pesanan Draft yang boleh dihapus. Gunakan Batalkan Pesanan.")
            invoiceItemDao.deleteItemsByInvoice(invoiceId)
            invoiceDao.deleteInvoice(inv)
            logActivity(tipe = "INVOICE", judul = "Draft Dihapus", deskripsi = "Draft ${inv.nomorInvoice} dihapus", refId = invoiceId)
        }
        try { com.gudangku.admin.sync.FirestoreSyncManager.deleteInvoiceFromCloud(invoiceId) } catch (_: Exception) {}
    }

    private suspend fun syncInvoiceAndItems(invoiceId: String, items: List<InvoiceItemEntity>) {
        try {
            invoiceDao.getInvoiceById(invoiceId)?.let { com.gudangku.admin.sync.FirestoreSyncManager.syncInvoice(it) }
            hutangPiutangDao.getHutangPiutangById(idFeeMarketing(invoiceId))?.let { com.gudangku.admin.sync.FirestoreSyncManager.syncHutangPiutang(it) }
            // Ambil dari DB supaya snapshot modal hasil konfirmasi ikut terkirim
            for (it in invoiceItemDao.getItemsForInvoice(invoiceId)) {
                com.gudangku.admin.sync.FirestoreSyncManager.syncInvoiceItem(it)
            }
            // Termasuk tutup bundling yang stoknya ikut terpotong
            (items.map { it.kodeBarang } + stockMovementDao.getMovementsByInvoice(invoiceId).map { it.kodeBarang })
                .distinct().forEach { syncProductByKodeSafely(it) }
        } catch (e: Exception) {
            // Abaikan kesalahan koneksi offline
        }
    }

    /** Aturan ACC Owner: diskon di atas ambang, margin di bawah minimum, atau di bawah MOQ. Dipakai saat konfirmasi & pemeriksaan ulang. */
    private suspend fun perluAccOwner(invoice: InvoiceEntity, items: List<InvoiceItemEntity>): Boolean {
        val thresholdDiskon = companyProfileDao.getCompanyProfile()?.thresholdApprovalDiskonPersen ?: 15.0
        val pendapatan = items.sumOf { it.subtotal } * (1 - invoice.diskonPersen / 100.0)
        val margin = Formatters.marginPersen(pendapatan, items.sumOf { it.totalModalPerPcs * it.qty })
        val marginRendah = margin != null && margin < Formatters.MARGIN_MIN_PERSEN
        val dibawahMoq = items.any { item -> productDao.getProductByKode(item.kodeBarang)?.let { it.moq > 0 && item.qty < it.moq } == true }
        return invoice.diskonPersen >= thresholdDiskon || marginRendah || dibawahMoq
    }

    /** Dipanggil di dalam transaksi. catatKeCashflow = DP benar-benar sudah diterima. */
    private suspend fun confirmInvoiceInTransaction(
        invoice: InvoiceEntity,
        items: List<InvoiceItemEntity>,
        buktiDpPath: String?,
        catatKeCashflow: Boolean,
        rekeningSumber: String
    ) {
        run {
            // Snapshot HPP (resep customer -> resep standar -> modal stok) jika belum terisi
            val enrichedItems = items.map { it ->
                if (it.totalModalPerPcs <= 0.0) {
                    val h = rincianHpp(invoice.customerId, it.kodeBarang)
                    // Tutup dipasang sebagai baris sendiri -> modal tutup di resep tidak dihitung dua kali
                    val tutupTerpisah = it.pairedKodeBarang != null &&
                        items.any { l -> l.kodeBarang == it.pairedKodeBarang && l.itemType.equals("TUTUP", ignoreCase = true) }
                    it.copy(
                        modalCup = h.modalCup,
                        modalTutup = if (tutupTerpisah) 0.0 else h.modalTutup,
                        modalSablon = h.modalSablon,
                        feeMarketing = h.feeMarketing,
                        ongkirKirim = h.ongkirKirim,
                        diskonItem = h.diskon,
                        totalModalPerPcs = if (tutupTerpisah) h.total - h.modalTutup else h.total
                    )
                } else {
                    it
                }
            }

            val approvalStatus = if (perluAccOwner(invoice, enrichedItems)) "Menunggu Persetujuan" else "Disetujui"
            if (catatKeCashflow && invoice.downPayment > 0) requireBuktiTransfer(rekeningSumber, buktiDpPath)
            // DP yang belum dikonfirmasi diterima tidak dihitung sebagai pembayaran
            val dpDiterima = if (catatKeCashflow) invoice.downPayment else 0.0
            val calculatedRemaining = (invoice.totalAkhir - dpDiterima).coerceAtLeast(0.0)
            val initialStatusPesanan = if (calculatedRemaining <= 0.0) "Lunas" else if (dpDiterima > 0) "DP" else "Diproses"
            val invoiceToSave = invoice.copy(
                statusApproval = approvalStatus,
                remainingAmount = calculatedRemaining,
                statusPesanan = initialStatusPesanan
            )

            invoiceDao.insertInvoice(invoiceToSave)
            invoiceItemDao.insertItems(enrichedItems)

            if (approvalStatus == "Disetujui") {
                // Stok tidak dipotong di sini: pesanan hanya memesan stok, keluar saat surat jalan berangkat (keluarkanStokTerkirim)

                // Jika DP sudah diterima, catat Payment & Cashflow
                if (invoice.downPayment > 0 && catatKeCashflow) {
                    val paymentMethodStr = if (rekeningSumber.contains("Tunai", ignoreCase = true)) "Kas Tunai" else "Transfer Bank $rekeningSumber"
                    val payment = PaymentEntity(
                        id = "PAY-${invoice.id}-DP",
                        invoiceId = invoice.id,
                        tanggal = invoice.tanggal,
                        jumlah = invoice.downPayment,
                        metode = paymentMethodStr,
                        catatan = "Down Payment (DP) Invoice ${invoice.nomorInvoice}" + (if (!buktiDpPath.isNullOrBlank()) " (Bukti Terlampir)" else ""),
                        buktiPath = buktiDpPath
                    )
                    paymentDao.insertPayment(payment)

                    if (catatKeCashflow) {
                        val cashflow = CashflowTransactionEntity(
                            id = "CSH-${System.currentTimeMillis()}-${(100..999).random()}",
                            tanggal = invoice.tanggal,
                            nominal = invoice.downPayment,
                            kategori = "Penjualan",
                            tipe = "MASUK",
                            metodePembayaran = if (rekeningSumber.contains("Tunai", ignoreCase = true)) "Kas Tunai" else "Transfer Bank",
                            sumberDana = rekeningSumber,
                            keterangan = "DP Invoice ${invoice.nomorInvoice}" + (if (!buktiDpPath.isNullOrBlank()) " (Terverifikasi Bukti)" else ""),
                            buktiPath = buktiDpPath,
                            invoiceId = invoice.id,
                            statusApproval = "Disetujui",
                            referensiTransaksi = invoice.nomorInvoice
                        )
                        cashflowTransactionDao.insertTransaction(cashflow)
                        logActivity(
                            tipe = "CASHFLOW",
                            judul = "Uang Muka (DP) Invoice: ${Formatters.formatRupiah(invoice.downPayment)}",
                            deskripsi = "Penerimaan DP Invoice ${invoice.nomorInvoice} ke Rekening $rekeningSumber",
                            refId = cashflow.id
                        )
                        try {
                            com.gudangku.admin.sync.FirestoreSyncManager.syncCashflowTransaction(cashflow)
                        } catch (e: Exception) {
                            android.util.Log.e("IndopackRepository", "Gagal sync DP cashflow: ${e.message}")
                        }
                    }
                }
            } else {
                // Menunggu ACC: uang DP sudah nyata di rekening -> tetap masuk kas (ACC hanya menahan stok & produksi).
                // Kalau nanti ditolak, DP ini jadi kredit customer (refund / potong ke pesanan lain).
                if (invoice.downPayment > 0 && catatKeCashflow) {
                    val payment = PaymentEntity(
                        id = "PAY-${invoice.id}-DP",
                        invoiceId = invoice.id,
                        tanggal = invoice.tanggal,
                        jumlah = invoice.downPayment,
                        metode = if (rekeningSumber.contains("Tunai", ignoreCase = true)) "Kas Tunai" else "Transfer Bank $rekeningSumber",
                        catatan = "Down Payment (DP) Invoice ${invoice.nomorInvoice} (Menunggu Approval)",
                        buktiPath = buktiDpPath
                    )
                    paymentDao.insertPayment(payment)
                    cashflowTransactionDao.insertTransaction(
                        CashflowTransactionEntity(
                            id = "CSH-${System.currentTimeMillis()}-${(100..999).random()}",
                            tanggal = invoice.tanggal,
                            nominal = invoice.downPayment,
                            kategori = "Penjualan",
                            tipe = "MASUK",
                            metodePembayaran = if (rekeningSumber.contains("Tunai", ignoreCase = true)) "Kas Tunai" else "Transfer Bank",
                            sumberDana = rekeningSumber,
                            keterangan = "DP Invoice ${invoice.nomorInvoice} (menunggu ACC)",
                            buktiPath = buktiDpPath,
                            invoiceId = invoice.id,
                            statusApproval = "Disetujui",
                            referensiTransaksi = invoice.nomorInvoice
                        )
                    )
                }
            }

            // 3. Antrean produksi: hanya kalau DP sudah masuk / customer boleh tanpa DP (lihat mulaiProduksiJikaSiap)
            mulaiProduksiJikaSiap(invoice.id)
            catatFeeMarketing(invoice.id)

            // 4. Auto-generate Surat Jalan untuk Invoice ini (1 Invoice = 1 Surat Jalan)
            val existingSj = suratJalanDao.getSuratJalanByInvoiceId(invoice.id)
            if (existingSj == null) {
                val sjNomor = generateNextSuratJalanNumber()
                val autoSj = SuratJalanEntity(
                    id = java.util.UUID.randomUUID().toString(),
                    nomorSuratJalan = sjNomor,
                    invoiceId = invoice.id,
                    tanggal = invoice.tanggal,
                    namaKurir = null,
                    catatan = "Kurir Belum Diisi",
                    namaKepalaGudang = "Kepala Gudang Indopack"
                )
                suratJalanDao.insertSuratJalan(autoSj)
                logActivity(
                    tipe = "DELIVERY",
                    judul = "Surat Jalan Otomatis: $sjNomor",
                    deskripsi = "Dibuat otomatis untuk Invoice ${invoice.nomorInvoice}. Kurir belum diisi.",
                    refId = autoSj.id
                )
            }

            logActivity(
                tipe = "INVOICE",
                judul = "Invoice Dibuat: ${invoice.nomorInvoice}",
                deskripsi = "Total: ${Formatters.formatRupiah(invoice.totalAkhir)} (DP: ${Formatters.formatRupiah(invoice.downPayment)}) - Status: $approvalStatus",
                refId = invoice.id
            )
        }
    }

    /**
     * Produksi baru masuk antrean kalau pesanan sudah disetujui DAN (sudah ada pembayaran/DP, atau customer
     * diizinkan Owner produksi tanpa DP). Dipanggil saat konfirmasi, ACC Owner, dan pembayaran; aman dipanggil berulang.
     */
    private suspend fun mulaiProduksiJikaSiap(invoiceId: String) {
        val invoice = invoiceDao.getInvoiceById(invoiceId) ?: return
        if (invoice.statusApproval != "Disetujui" || invoice.statusPesanan.equals("Batal", ignoreCase = true)) return
        if (productionTaskDao.getTasksForInvoice(invoiceId).isNotEmpty()) return
        val sudahBayar = paymentDao.getPaymentsForInvoice(invoiceId).sumOf { it.jumlah } > 0.0
        val bolehTanpaDp = customerDao.getCustomerById(invoice.customerId)?.bolehTanpaDp == true
        if (!sudahBayar && !bolehTanpaDp) return
        val items = invoiceItemDao.getItemsForInvoice(invoiceId)
        // Stok untuk pesanan ini = stok fisik - pesanan lain yang belum dikirim (+ qty sendiri kalau sudah terlanjur keluar)
        val dipesanLain = stokDipesan(kecuali = invoiceId)
        val logoBaru = logoBaruBawaan(invoice.customerId)
        val sudahKeluar = invoice.tanggalKirim != null
        val availableStock = items.groupBy { it.kodeBarang }
            .mapValues { (kode, list) ->
                (productDao.getProductByKode(kode)?.stockQty ?: 0) - (dipesanLain[kode] ?: 0) + (if (sudahKeluar) list.sumOf { it.qty } else 0)
            }
            .toMutableMap()
            for (it in items) {
                val available = availableStock[it.kodeBarang] ?: 0
                val defisitQty = (it.qty - Math.max(0, available)).coerceAtLeast(0)
                val isDefisit = defisitQty > 0
                availableStock[it.kodeBarang] = available - it.qty
                // tutup tidak disablon & dibeli jadi, jadi tidak masuk antrean produksi
                if (it.itemType.equals("TUTUP", ignoreCase = true)) continue

                val taskId = "TASK-${System.currentTimeMillis()}-${(100..999).random()}-${it.no}"
                val taskNumber = "PRD-${SimpleDateFormat("yyMMdd-HHmm", Locale.getDefault()).format(Date())}-${it.no}"
                val urgencyLevel = when {
                    isDefisit -> "Urgent"
                    invoice.deadlineTanggal != null && invoice.deadlineTanggal == invoice.tanggal -> "Tinggi"
                    else -> "Sedang"
                }

                val spekNotes = buildString {
                    append("Pesanan Inv ${invoice.nomorInvoice} • ${it.qty} ${it.unit}")
                    if (!it.warnaSablon.isNullOrBlank()) append(" • Sablon: ${it.warnaSablon}")
                    if (!it.printSablon.isNullOrBlank()) append(" • ${it.printSablon}")
                    if (!it.ukuranLogo.isNullOrBlank()) append(" • Logo ${it.ukuranLogo} cm")
                    if (isDefisit) append(" • (Defisit Stok: $defisitQty PCS)")
                }

                val newTask = ProductionTaskEntity(
                    id = taskId,
                    nomorTask = taskNumber,
                    kodeBarang = it.kodeBarang,
                    namaBarang = it.namaBarang,
                    qtyTarget = it.qty,
                    deadlineTanggal = invoice.deadlineTanggal ?: invoice.tanggal.ifBlank { Formatters.getCurrentDateStr() },
                    deadlineJam = invoice.jamDibutuhkan ?: "17:00",
                    urgency = urgencyLevel,
                    isAutoMTO = isDefisit,
                    status = "Menunggu",
                    catatan = spekNotes,
                    desainPath = invoice.desainPath,
                    logoBaru = logoBaru
                )
                productionTaskDao.insertTask(newTask)
                productionTaskDao.insertTaskInvoiceRef(
                    ProductionTaskInvoiceCrossRef(
                        taskId = taskId,
                        invoiceId = invoice.id,
                        qtyDefisit = if (isDefisit) defisitQty else it.qty
                    )
                )
            }
    }

    /** Izin Owner per customer: produksi tanpa menunggu DP. Pesanan customer ini yang sedang menunggu ikut masuk antrean. */
    suspend fun setBolehTanpaDp(customerId: String, boleh: Boolean) = withContext(Dispatchers.IO) {
        val cust = customerDao.getCustomerById(customerId) ?: return@withContext
        val updated = cust.copy(bolehTanpaDp = boleh)
        db.withTransaction {
            customerDao.insertCustomer(updated)
            if (boleh) invoiceDao.getInvoicesByCustomerId(customerId).forEach { mulaiProduksiJikaSiap(it.id) }
        }
        try { com.gudangku.admin.sync.FirestoreSyncManager.syncCustomer(updated) } catch (_: Exception) {}
        logActivity(
            tipe = "CUSTOMER",
            judul = if (boleh) "Izin Produksi Tanpa DP" else "Izin Produksi Tanpa DP Dicabut",
            deskripsi = cust.namaCustomer,
            refId = customerId
        )
    }

    /** Potong stok barang + tutup bundling, konsumsi batch FIFO, catat mutasi KELUAR. Dipanggil di dalam transaksi. */
    private suspend fun deductStockForInvoice(invoice: InvoiceEntity, items: List<InvoiceItemEntity>) {
        val nowStr = Formatters.getCurrentDateTimeStr()
        for (it in items) {
            val prod = productDao.getProductByKode(it.kodeBarang)
                ?: throw IllegalArgumentException("Barang dengan kode ${it.kodeBarang} tidak ditemukan di master!")

            val newStock = prod.stockQty - it.qty
            productDao.updateStock(it.kodeBarang, newStock)
            invoiceItemDao.updateHppFifo(it.id, consumeStockFifo(it.kodeBarang, it.qty))

            stockMovementDao.insertMovement(
                StockMovementEntity(
                    tanggal = nowStr,
                    kodeBarang = it.kodeBarang,
                    tipe = "KELUAR",
                    qty = it.qty,
                    referensi = "Invoice ${invoice.nomorInvoice}",
                    saldoSetelah = newStock,
                    catatan = if (newStock < 0) "MINUS! Make-to-Order dipicu untuk menutupi defisit" else "Penjualan Invoice (FIFO)",
                    invoiceId = invoice.id,
                    hargaSatuan = it.hargaSatuan
                )
            )

            // Auto-Deduct Stok Tutup (HANYA JIKA ADA TUTUP & qtyTutup > 0)
            val lidColor = it.warnaTutup?.trim() ?: "-"
            if (lidColor.isBlank() || lidColor == "-" || it.qtyTutup <= 0) continue
            val lidProduct = resolveMatchingLid(prod, lidColor) ?: continue
            val newLidStock = lidProduct.stockQty - it.qtyTutup
            productDao.updateStock(lidProduct.kodeBarang, newLidStock)
            consumeStockFifo(lidProduct.kodeBarang, it.qtyTutup)

            stockMovementDao.insertMovement(
                StockMovementEntity(
                    tanggal = nowStr,
                    kodeBarang = lidProduct.kodeBarang,
                    tipe = "KELUAR",
                    qty = it.qtyTutup,
                    referensi = "Invoice ${invoice.nomorInvoice} $REF_TUTUP_BUNDLING",
                    saldoSetelah = newLidStock,
                    catatan = if (newLidStock < 0) "MINUS! Pemotongan Bundling Tutup $lidColor (${it.qtyTutup} pcs) untuk ${it.namaBarang}" else "Penjualan Bundling Tutup (${it.qtyTutup} pcs)",
                    invoiceId = invoice.id,
                    hargaSatuan = lidProduct.hargaBeli
                )
            )
        }
    }

    /** Odoo: qty yang dipesan pesanan disetujui tapi belum dikirim (termasuk tutup bundling). Stok tersedia = stok - dipesan. */
    suspend fun stokDipesan(kecuali: String? = null): Map<String, Int> {
        val hasil = mutableMapOf<String, Int>()
        for (inv in invoiceDao.getAllInvoices()) {
            if (inv.id == kecuali || inv.statusApproval != "Disetujui" || inv.tanggalKirim != null ||
                inv.statusPesanan.equals("Batal", ignoreCase = true)) continue
            for (it in invoiceItemDao.getItemsForInvoice(inv.id)) {
                hasil.merge(it.kodeBarang, it.qty, Int::plus)
                val lidColor = it.warnaTutup?.trim() ?: "-"
                if (lidColor.isBlank() || lidColor == "-" || it.qtyTutup <= 0) continue
                val prod = productDao.getProductByKode(it.kodeBarang) ?: continue
                resolveMatchingLid(prod, lidColor)?.let { lid -> hasil.merge(lid.kodeBarang, it.qtyTutup, Int::plus) }
            }
        }
        return hasil
    }

    /** Surat jalan dianggap berangkat setelah kurir diisi (termasuk "Diambil sendiri") atau barang sudah diterima. */
    private fun sudahBerangkat(sj: SuratJalanEntity) =
        (!sj.namaKurir.isNullOrBlank() && sj.catatan != "Kurir Belum Diisi") || !sj.namaPenerima.isNullOrBlank()

    /**
     * Mesin (HP Owner yang memegang batch FIFO, lewat PencatatJurnal): pesanan yang surat jalannya sudah berangkat
     * dipotong stoknya (FIFO) dan diberi tanggal kirim. Surat jalan dari HP mana pun ikut diproses. Aman dipanggil berulang.
     */
    suspend fun keluarkanStokTerkirim(hariIni: String = Formatters.getCurrentDateStr()): Int = withContext(Dispatchers.IO) {
        val siap = invoiceDao.getAllInvoices().filter {
            it.statusApproval == "Disetujui" && it.tanggalKirim == null && !it.statusPesanan.equals("Batal", ignoreCase = true) &&
                suratJalanDao.getSuratJalanByInvoiceId(it.id)?.let(::sudahBerangkat) == true
        }
        for (inv in siap) {
            db.withTransaction {
                val segar = invoiceDao.getInvoiceById(inv.id) ?: return@withTransaction
                if (segar.tanggalKirim != null) return@withTransaction
                deductStockForInvoice(segar, invoiceItemDao.getItemsForInvoice(segar.id))
                invoiceDao.setTanggalKirim(segar.id, hariIni)
            }
            syncInvoiceAndItems(inv.id, emptyList()) // tanggal kirim, modal FIFO & stok ke HP lain
        }
        siap.size
    }

    suspend fun getInvoiceWithDetails(invoiceId: String): InvoiceWithDetails? = withContext(Dispatchers.IO) {
        val invoice = invoiceDao.getInvoiceById(invoiceId)
            ?: invoiceDao.getInvoiceByNomor(invoiceId)
            ?: return@withContext null
        val customer = customerDao.getCustomerById(invoice.customerId)
        val items = invoiceItemDao.getItemsForInvoice(invoice.id)
        val payments = paymentDao.getPaymentsForInvoice(invoice.id)
        val suratJalan = suratJalanDao.getSuratJalanByInvoiceId(invoice.id)

        val totalPaid = payments.sumOf { it.jumlah }
        val remaining = (invoice.totalAkhir - totalPaid).coerceAtLeast(0.0)

        val status = when {
            totalPaid >= invoice.totalAkhir && invoice.totalAkhir > 0 -> "Lunas"
            totalPaid > 0 -> "DP"
            else -> "Belum Bayar"
        }

        InvoiceWithDetails(
            invoice = invoice,
            customer = customer,
            items = items,
            payments = payments,
            suratJalan = suratJalan,
            totalPaid = totalPaid,
            remainingBalance = remaining,
            paymentStatus = status
        )
    }

    suspend fun getAllInvoicesWithDetailsInRange(startDate: String, endDate: String): List<InvoiceWithDetails> = withContext(Dispatchers.IO) {
        val invoices = invoiceDao.getInvoicesInRange(startDate, endDate)
        invoices.mapNotNull { inv -> getInvoiceWithDetails(inv.id) }
    }

    suspend fun getAllInvoicesWithDetails(): List<InvoiceWithDetails> = withContext(Dispatchers.IO) {
        val invoices = invoiceDao.getAllInvoices()
        invoices.mapNotNull { inv -> getInvoiceWithDetails(inv.id) }
    }

    suspend fun recordInvoicePaymentWithProof(
        invoiceId: String,
        jumlah: Double,
        tanggal: String,
        metode: String,
        buktiPath: String?,
        sumberDana: String? = "BCA",
        catatan: String? = null
    ) = withContext(Dispatchers.IO) {
        var savedPayment: PaymentEntity? = null
        var savedCashflow: CashflowTransactionEntity? = null
        var kreditLebihId: String? = null
        db.withTransaction {
            val inv = invoiceDao.getInvoiceById(invoiceId)
                ?: throw IllegalArgumentException("Invoice tidak ditemukan!")
            require(jumlah > 0.0) { "Nominal pembayaran harus lebih dari 0" }
            if (inv.statusApproval == "Draft") {
                throw IllegalStateException("Pesanan ${inv.nomorInvoice} masih Draft. Konfirmasi pesanan dulu sebelum mencatat pembayaran.")
            }
            if (inv.statusPesanan.equals("Batal", ignoreCase = true)) {
                throw IllegalStateException("Pesanan ${inv.nomorInvoice} sudah dibatalkan.")
            }
            if (inv.statusApproval.equals("Menunggu Persetujuan", ignoreCase = true)) {
                throw IllegalStateException("Invoice ${inv.nomorInvoice} masih Menunggu Persetujuan Owner! Pembayaran & Cashflow tidak dapat dicatat sebelum disetujui.")
            }
            requireBuktiTransfer(metode, buktiPath)
            val sudahBayar = paymentDao.getPaymentsForInvoice(invoiceId)
            val slotTerpakai = sudahBayar.count { it.metode != METODE_KREDIT_RETUR }
            if (slotTerpakai >= MAKS_PEMBAYARAN_INVOICE) {
                throw IllegalStateException("Invoice ${inv.nomorInvoice} sudah ${MAKS_PEMBAYARAN_INVOICE}x dibayar (maksimal ${MAKS_PEMBAYARAN_INVOICE}).")
            }
            val sisa = inv.totalAkhir - sudahBayar.sumOf { it.jumlah }
            if (slotTerpakai == MAKS_PEMBAYARAN_INVOICE - 1 && jumlah < sisa - 0.5) {
                throw IllegalStateException("Pembayaran ke-${MAKS_PEMBAYARAN_INVOICE} harus melunasi sisa ${Formatters.formatRupiah(sisa)}.")
            }

            // Kelebihan bayar tidak hilang: yang dipakai hanya sebesar sisa, sisanya jadi kredit customer (ala Odoo outstanding credit)
            val dipakaiTagihan = minOf(jumlah, sisa.coerceAtLeast(0.0))
            val kelebihan = jumlah - dipakaiTagihan
            val payment = PaymentEntity(
                id = "PAY-${System.currentTimeMillis()}-${(100..999).random()}",
                invoiceId = invoiceId,
                tanggal = tanggal,
                jumlah = dipakaiTagihan,
                metode = metode,
                catatan = catatan,
                buktiPath = buktiPath
            )
            if (dipakaiTagihan > 0.0) paymentDao.insertPayment(payment)
            savedPayment = payment.takeIf { dipakaiTagihan > 0.0 }
            if (kelebihan > 0.5) {
                hutangPiutangDao.insertHutangPiutang(
                    HutangPiutangEntity(
                        id = "HTG-LEBIH-${payment.id}",
                        tipe = "HUTANG",
                        pihak = customerDao.getCustomerById(inv.customerId)?.namaCustomer ?: "Customer",
                        keterangan = "Kelebihan bayar ${inv.nomorInvoice} (refund atau potong ke pesanan berikutnya)",
                        nominal = kelebihan,
                        tanggal = tanggal
                    )
                ).also { kreditLebihId = "HTG-LEBIH-${payment.id}" }
            }
            mulaiProduksiJikaSiap(invoiceId) // DP masuk -> produksi otomatis masuk antrean

            // Sinkronisasi otomatis ke Cashflow
            val cashflow = CashflowTransactionEntity(
                id = "CSH-${System.currentTimeMillis()}-${(100..999).random()}",
                tanggal = tanggal,
                nominal = jumlah,
                kategori = "Penjualan",
                tipe = "MASUK",
                metodePembayaran = metode,
                sumberDana = sumberDana,
                keterangan = "Pelunasan/Pembayaran Invoice ${inv.nomorInvoice}" + (catatan?.let { " ($it)" } ?: ""),
                buktiPath = buktiPath,
                invoiceId = invoiceId,
                statusApproval = "Disetujui",
                referensiTransaksi = inv.nomorInvoice
            )
            cashflowTransactionDao.insertTransaction(cashflow)
            savedCashflow = cashflow

            // Hitung sisa tagihan untuk update status
            val allPayments = paymentDao.getPaymentsForInvoice(invoiceId)
            val totalPaid = allPayments.sumOf { it.jumlah }
            val newRemaining = (inv.totalAkhir - totalPaid).coerceAtLeast(0.0)
            val newStatus = if (newRemaining <= 0.0) "Lunas" else if (totalPaid > 0) "DP" else "Diproses"
            invoiceDao.updateRemainingAmount(invoiceId, newRemaining)
            invoiceDao.updateOrderStatus(invoiceId, newStatus)
            catatFeeMarketing(invoiceId) // lunas -> fee marketing

            // Cek apakah customer masih memiliki tagihan overdue lainnya untuk credit lock
            val remainingOverdue = invoiceDao.getOverdueInvoicesByCustomer(inv.customerId)
            if (remainingOverdue.isEmpty()) {
                invoiceDao.updateCustomerCreditLock(inv.customerId, false)
            }

            logActivity(
                tipe = "PAYMENT",
                judul = "Pembayaran Invoice Tercatat",
                deskripsi = "Invoice ${inv.nomorInvoice}: ${Formatters.formatRupiah(jumlah)} via $metode",
                refId = invoiceId
            )
        }
        try {
            savedPayment?.let { com.gudangku.admin.sync.FirestoreSyncManager.syncPayment(it) }
            savedCashflow?.let { com.gudangku.admin.sync.FirestoreSyncManager.syncCashflowTransaction(it) }
            hutangPiutangDao.getHutangPiutangById(idFeeMarketing(invoiceId))?.let { com.gudangku.admin.sync.FirestoreSyncManager.syncHutangPiutang(it) }
            kreditLebihId?.let { id -> hutangPiutangDao.getHutangPiutangById(id)?.let { com.gudangku.admin.sync.FirestoreSyncManager.syncHutangPiutang(it) } }
        } catch (e: Exception) {
            // Abaikan kesalahan koneksi offline
        }
    }

    /**
     * Refund ke customer: dicatat sebagai payment negatif + kas KELUAR, sehingga kas masuk asli
     * tetap utuh di laporan. Syarat sebelum invoice berpembayaran boleh dibatalkan.
     */
    suspend fun recordInvoiceRefund(
        invoiceId: String,
        jumlah: Double,
        tanggal: String,
        metode: String,
        sumberDana: String?,
        catatan: String? = null
    ) = withContext(Dispatchers.IO) {
        var savedPayment: PaymentEntity? = null
        var savedCashflow: CashflowTransactionEntity? = null
        db.withTransaction {
            val inv = invoiceDao.getInvoiceById(invoiceId)
                ?: throw IllegalArgumentException("Invoice tidak ditemukan!")
            val totalPaid = paymentDao.getPaymentsForInvoice(invoiceId).sumOf { it.jumlah }
            require(jumlah > 0.0) { "Nominal refund harus lebih dari 0" }
            require(jumlah <= totalPaid + 0.01) {
                "Refund ${Formatters.formatRupiah(jumlah)} melebihi total dibayar ${Formatters.formatRupiah(totalPaid)}"
            }

            val payment = PaymentEntity(
                id = "PAY-${System.currentTimeMillis()}-${(100..999).random()}-RF",
                invoiceId = invoiceId,
                tanggal = tanggal,
                jumlah = -jumlah,
                metode = metode,
                catatan = "Refund" + (catatan?.let { ": $it" } ?: "")
            )
            paymentDao.insertPayment(payment)
            savedPayment = payment

            val cashflow = CashflowTransactionEntity(
                id = "CSH-${System.currentTimeMillis()}-${(100..999).random()}",
                tanggal = tanggal,
                nominal = jumlah,
                kategori = "Refund Penjualan",
                tipe = "KELUAR",
                metodePembayaran = metode,
                sumberDana = sumberDana,
                keterangan = "Refund Invoice ${inv.nomorInvoice}" + (catatan?.let { " ($it)" } ?: ""),
                invoiceId = invoiceId,
                statusApproval = "Disetujui",
                referensiTransaksi = inv.nomorInvoice
            )
            cashflowTransactionDao.insertTransaction(cashflow)
            savedCashflow = cashflow

            val newPaid = totalPaid - jumlah
            invoiceDao.updateRemainingAmount(invoiceId, (inv.totalAkhir - newPaid).coerceAtLeast(0.0))
            if (!inv.statusPesanan.equals("Batal", ignoreCase = true)) {
                invoiceDao.updateOrderStatus(invoiceId, if (newPaid > 0.0) "DP" else "Diproses")
            }

            logActivity(
                tipe = "PAYMENT",
                judul = "Refund Invoice Tercatat",
                deskripsi = "Invoice ${inv.nomorInvoice}: refund ${Formatters.formatRupiah(jumlah)} via $metode",
                refId = invoiceId
            )
        }
        try {
            savedPayment?.let { com.gudangku.admin.sync.FirestoreSyncManager.syncPayment(it) }
            savedCashflow?.let { com.gudangku.admin.sync.FirestoreSyncManager.syncCashflowTransaction(it) }
        } catch (e: Exception) {
            // Abaikan kesalahan koneksi offline
        }
    }

    fun getAllPaymentsFlow(): Flow<List<PaymentEntity>> = paymentDao.getAllPaymentsFlow()

    // Reversal / Pembatalan Invoice
    /** Produksi pesanan sudah mulai (ada task yang bukan "Menunggu") -> cup mungkin sudah disablon, admin perlu ditanya. */
    /** Alasan invoice menunggu ACC Owner, untuk layar Persetujuan. */
    suspend fun alasanPerluApproval(invoiceId: String): List<String> = withContext(Dispatchers.IO) {
        val inv = invoiceDao.getInvoiceById(invoiceId) ?: return@withContext emptyList()
        val items = invoiceItemDao.getItemsForInvoice(invoiceId)
        val threshold = companyProfileDao.getCompanyProfile()?.thresholdApprovalDiskonPersen ?: 15.0
        buildList {
            if (inv.diskonPersen >= threshold) add("Diskon ${inv.diskonPersen}% ≥ batas ${threshold.toInt()}%")
            val margin = Formatters.marginPersen(
                items.sumOf { it.subtotal } * (1 - inv.diskonPersen / 100.0),
                items.sumOf { it.totalModalPerPcs * it.qty }
            )
            if (margin != null && margin < Formatters.MARGIN_MIN_PERSEN) {
                add(String.format(Locale("id", "ID"), "Margin %.1f%% < %d%%", margin, Formatters.MARGIN_MIN_PERSEN.toInt()))
            }
            for (item in items) {
                val p = productDao.getProductByKode(item.kodeBarang) ?: continue
                if (p.moq > 0 && item.qty < p.moq) add("${item.namaBarang}: ${Formatters.formatNumber(item.qty)} pcs < MOQ ${Formatters.formatNumber(p.moq)}")
            }
        }
    }

    suspend fun isProduksiDimulai(invoiceId: String): Boolean = withContext(Dispatchers.IO) {
        productionTaskDao.getTasksForInvoice(invoiceId)
            .mapNotNull { productionTaskDao.getTaskById(it) }
            .any { !it.status.equals("Menunggu", ignoreCase = true) }
    }

    /**
     * Batalkan pesanan. [qtyDisablon] = pcs per kode barang yang sudah dicetak logo customer:
     * tidak kembali ke stok, dicatat sebagai SCRAP (ala Odoo Scrap) senilai modal FIFO-nya = kerugian.
     */
    suspend fun cancelInvoice(invoiceId: String, qtyDisablon: Map<String, Int> = emptyMap()) = withContext(Dispatchers.IO) {
        val restoredKodes = mutableSetOf<String>()
        var feeDibatalkan = false
        db.withTransaction {
            val inv = invoiceDao.getInvoiceById(invoiceId) ?: return@withTransaction
            if (inv.statusPesanan.equals("Batal", ignoreCase = true)) return@withTransaction

            val netPaid = paymentDao.getPaymentsForInvoice(invoiceId).sumOf { it.jumlah }
            if (netPaid > 0.5) {
                throw IllegalStateException(
                    "Invoice ${inv.nomorInvoice} masih memiliki pembayaran ${Formatters.formatRupiah(netPaid)}. Catat refund dulu sebelum membatalkan."
                )
            }

            // 1. Kembalikan stok lewat entri pembalik (riwayat KELUAR tetap disimpan untuk audit).
            //    Invoice pending/ditolak tidak pernah memotong stok, jadi tidak ada mutasi KELUAR untuk dibalik.
            var keluar = stockMovementDao.getMovementsByInvoice(invoiceId)
                .filter { it.tipe == "KELUAR" }
                .map { it.kodeBarang to it.qty }
            if (keluar.isEmpty() && inv.statusApproval == "Disetujui" && inv.tanggalKirim != null) {
                // Data lama yang riwayat mutasinya sudah terhapus: pakai item invoice (tanpa info tutup)
                keluar = invoiceItemDao.getItemsForInvoice(invoiceId).map { it.kodeBarang to it.qty }
            }
            val nowStr = Formatters.getCurrentDateTimeStr()
            val itemsInv = invoiceItemDao.getItemsForInvoice(invoiceId)
            if (inv.statusApproval == "Disetujui" && inv.tanggalKirim == null) {
                // Belum dikirim: stok masih utuh (hanya dipesan). Cup yang sudah disablon tetap tidak bisa dijual -> keluar sebagai scrap
                for ((kode, scrap) in qtyDisablon) {
                    if (scrap <= 0) continue
                    val prod = productDao.getProductByKode(kode) ?: continue
                    val sisa = prod.stockQty - scrap
                    productDao.updateStock(kode, sisa)
                    val modal = consumeStockFifo(kode, scrap).takeIf { it > 0.0 } ?: prod.hargaBeli
                    stockMovementDao.insertMovement(
                        StockMovementEntity(
                            tanggal = nowStr,
                            kodeBarang = kode,
                            tipe = "SCRAP",
                            qty = scrap,
                            referensi = "Batal Invoice ${inv.nomorInvoice}",
                            saldoSetelah = sisa,
                            catatan = "Sudah disablon sebelum dikirim, tidak bisa dijual lagi (kerugian ${Formatters.formatRupiah(scrap * modal)})",
                            invoiceId = invoiceId,
                            hargaSatuan = modal
                        )
                    )
                    restoredKodes += kode
                }
            }
            val sisaScrap = qtyDisablon.toMutableMap()
            for ((kode, qty) in keluar) {
                val prod = productDao.getProductByKode(kode) ?: continue
                val scrap = (sisaScrap[kode] ?: 0).coerceIn(0, qty)
                sisaScrap[kode] = (sisaScrap[kode] ?: 0) - scrap
                val kembali = qty - scrap
                val restoredStock = prod.stockQty + kembali
                // Odoo: barang kembali dengan nilai yang sama saat keluar -> pakai modal FIFO baris invoice ini
                val modalAsli = itemsInv.firstOrNull { it.kodeBarang == kode }?.hppFifoPerPcs?.takeIf { it > 0.0 } ?: prod.hargaBeli
                if (kembali > 0) {
                    productDao.updateStock(kode, restoredStock)
                    recordIncomingStockBatch(kode, kembali, modalAsli, "BATAL ${inv.nomorInvoice}")
                    stockMovementDao.insertMovement(
                        StockMovementEntity(
                            tanggal = nowStr,
                            kodeBarang = kode,
                            tipe = "BATAL_INVOICE",
                            qty = kembali,
                            referensi = "Batal Invoice ${inv.nomorInvoice}",
                            saldoSetelah = restoredStock,
                            catatan = "Pengembalian stok karena invoice dibatalkan",
                            invoiceId = invoiceId,
                            hargaSatuan = modalAsli
                        )
                    )
                    restoredKodes += kode
                }
                if (scrap > 0) {
                    // Stok sudah keluar lewat KELUAR; SCRAP hanya mencatat nilainya sebagai kerugian (saldo tidak berubah)
                    val modal = itemsInv.firstOrNull { it.kodeBarang == kode }?.hppFifoPerPcs?.takeIf { it > 0.0 } ?: prod.hargaBeli
                    stockMovementDao.insertMovement(
                        StockMovementEntity(
                            tanggal = nowStr,
                            kodeBarang = kode,
                            tipe = "SCRAP",
                            qty = scrap,
                            referensi = "Batal Invoice ${inv.nomorInvoice}",
                            saldoSetelah = restoredStock,
                            catatan = "Sudah disablon, tidak bisa dijual lagi (kerugian ${Formatters.formatRupiah(scrap * modal)})",
                            invoiceId = invoiceId,
                            hargaSatuan = modal
                        )
                    )
                }
            }

            // 2. Reversal Make-to-Order defisit
            val tasksWithRefs = productionTaskDao.getActiveTasks()
            for (t in tasksWithRefs) {
                val refs = productionTaskDao.getTaskInvoiceRefs(t.id).filter { it.invoiceId == invoiceId }
                for (r in refs) {
                    val newTarget = (t.qtyTarget - r.qtyDefisit).coerceAtLeast(0)
                    productionTaskDao.deleteTaskInvoiceRef(t.id, invoiceId)
                    if (newTarget == 0) {
                        productionTaskDao.deleteTask(t)
                    } else {
                        productionTaskDao.updateTask(t.copy(qtyTarget = newTarget))
                    }
                }
            }

            // 3. Kas tidak dihapus: pembayaran bersih sudah 0 (kas masuk + refund keluar sama-sama tetap tercatat)

            // 4. Ubah status invoice ke Batal
            invoiceDao.updateOrderStatus(invoiceId, "Batal")
            val feeId = idFeeMarketing(invoiceId)
            if (hutangPiutangDao.getHutangPiutangById(feeId) != null && cashflowTransactionDao.getPaidForHutangPiutang(feeId) <= 0.0) {
                hutangPiutangDao.deleteHutangPiutangById(feeId)
                feeDibatalkan = true
            }

            logActivity(
                tipe = "INVOICE",
                judul = "Invoice Dibatalkan",
                deskripsi = "Invoice ${inv.nomorInvoice} dibatalkan. Stok telah dikembalikan.",
                refId = invoiceId
            )
        }
        restoredKodes.forEach { syncProductByKodeSafely(it) }
        if (feeDibatalkan) {
            try { com.gudangku.admin.sync.FirestoreSyncManager.deleteHutangPiutangFromCloud(idFeeMarketing(invoiceId)) } catch (_: Exception) {}
        }
        invoiceDao.getInvoiceById(invoiceId)?.let {
            try { com.gudangku.admin.sync.FirestoreSyncManager.syncInvoice(it) } catch (_: Exception) {}
        }
    }

    suspend fun deleteCompletedInvoice(invoiceId: String) = withContext(Dispatchers.IO) {
        db.withTransaction {
            val inv = invoiceDao.getInvoiceById(invoiceId) ?: return@withTransaction
            invoiceItemDao.deleteItemsByInvoice(invoiceId)
            val payments = paymentDao.getPaymentsForInvoice(invoiceId)
            for (p in payments) {
                paymentDao.deletePayment(p)
            }
            cashflowTransactionDao.deleteByInvoiceId(invoiceId)
            invoiceDao.deleteInvoice(inv)
            logActivity(
                tipe = "INVOICE",
                judul = "Invoice Selesai Dihapus",
                deskripsi = "Invoice ${inv.nomorInvoice} telah dihapus permanen dari arsip.",
                refId = invoiceId
            )
        }
    }

    // ----------------------------------------------------
    // 5. CASHFLOW TRANSACTIONS & REKONSILIASI
    // ----------------------------------------------------
    fun getAllCashflowTransactionsFlow(): Flow<List<CashflowTransactionEntity>> =
        cashflowTransactionDao.getAllTransactionsFlow()

    fun getTransactionsInRangeFlow(startDate: String, endDate: String): Flow<List<CashflowTransactionEntity>> =
        cashflowTransactionDao.getTransactionsInRangeFlow(startDate, endDate)

    fun getAllCashflowCategoriesFlow(): Flow<List<CashflowCategoryEntity>> =
        cashflowCategoryDao.getAllCategoriesFlow()

    suspend fun saveCashflowCategory(category: CashflowCategoryEntity) = withContext(Dispatchers.IO) {
        cashflowCategoryDao.insertCategory(category)
    }

    suspend fun recordManualCashflow(transaction: CashflowTransactionEntity) = withContext(Dispatchers.IO) {
        // Batas pengeluaran kas sudah dihapus: pengeluaran kas tidak lagi butuh approval nominal.
        val status = if (transaction.statusApproval.isNotBlank() && transaction.statusApproval != "Disetujui" && transaction.statusApproval != "APPROVED") {
            transaction.statusApproval
        } else {
            "Disetujui"
        }
        val finalTx = transaction.copy(statusApproval = status)
        cashflowTransactionDao.insertTransaction(finalTx)
        logActivity(
            tipe = "CASHFLOW",
            judul = "Transaksi Kas (${transaction.tipe}): ${Formatters.formatRupiah(transaction.nominal)}",
            deskripsi = "[${transaction.kategori}] ${transaction.keterangan} • $status",
            refId = transaction.id
        )
        try {
            com.gudangku.admin.sync.FirestoreSyncManager.syncCashflowTransaction(finalTx)
        } catch (e: Exception) {
            android.util.Log.e("IndopackRepository", "Gagal sync cashflow: ${e.message}")
        }
    }

    /**
     * Pindah dana antar rekening sendiri (mis. BCA -> Mandiri, setor tunai ke bank).
     * Dicatat sebagai pasangan KELUAR/MASUK berkategori Transfer Internal sehingga saldo per rekening
     * berubah tetapi total kas dan laba tidak.
     */
    suspend fun recordInternalTransfer(
        dariRekening: String,
        keRekening: String,
        nominal: Double,
        tanggal: String,
        keterangan: String = ""
    ) = withContext(Dispatchers.IO) {
        require(nominal > 0.0) { "Nominal transfer harus lebih dari 0" }
        require(dariRekening != keRekening) { "Rekening asal dan tujuan harus berbeda" }
        val ref = "TRF-${System.currentTimeMillis()}"
        fun leg(tipe: String, rekening: String) = CashflowTransactionEntity(
            id = "$ref-$tipe",
            tanggal = tanggal,
            nominal = nominal,
            kategori = KATEGORI_TRANSFER_INTERNAL,
            tipe = tipe,
            metodePembayaran = if (rekening.contains("Tunai", ignoreCase = true)) "Tunai" else "Transfer Bank",
            sumberDana = rekening.takeIf { !it.contains("Tunai", ignoreCase = true) },
            keterangan = "Pindah dana $dariRekening → $keRekening" + (keterangan.takeIf { it.isNotBlank() }?.let { " ($it)" } ?: ""),
            statusApproval = "Disetujui",
            referensiTransaksi = ref
        )
        val keluar = leg("KELUAR", dariRekening)
        val masuk = leg("MASUK", keRekening)
        db.withTransaction {
            cashflowTransactionDao.insertTransaction(keluar)
            cashflowTransactionDao.insertTransaction(masuk)
            logActivity("CASHFLOW", "Transfer Internal", "${Formatters.formatRupiah(nominal)}: $dariRekening → $keRekening", ref)
        }
        try {
            com.gudangku.admin.sync.FirestoreSyncManager.syncCashflowTransaction(keluar)
            com.gudangku.admin.sync.FirestoreSyncManager.syncCashflowTransaction(masuk)
        } catch (e: Exception) {
            // Abaikan kesalahan koneksi offline
        }
    }

    fun getPendingApprovalTransactionsFlow(): Flow<List<CashflowTransactionEntity>> =
        cashflowTransactionDao.getPendingApprovalTransactionsFlow()

    fun getPendingApprovalInvoicesFlow(): Flow<List<InvoiceEntity>> =
        invoiceDao.getPendingApprovalInvoicesFlow()

    suspend fun approveInvoice(invoiceId: String) = withContext(Dispatchers.IO) {
        db.withTransaction {
            val invoice = invoiceDao.getInvoiceById(invoiceId) ?: return@withTransaction
            if (invoice.statusApproval == "Disetujui") return@withTransaction

            invoiceDao.updateApprovalStatus(invoiceId, "Disetujui", null)
            invoiceDao.setAccOwner(invoiceId)

            // 1. ACC hanya mengubah status (stok jadi "dipesan"), jadi aman dari HP mana pun. Stok & FIFO keluar saat dikirim.
            mulaiProduksiJikaSiap(invoiceId)
            catatFeeMarketing(invoiceId)

            // 2. Buat record Cashflow untuk DP (jika ada DP dan belum ada record cashflow)
            if (invoice.downPayment > 0) {
                val existingCashflow = cashflowTransactionDao.getTransactionByInvoiceId(invoiceId)
                if (existingCashflow == null) {
                    val payments = paymentDao.getPaymentsForInvoice(invoiceId)
                    val dpPayment = payments.find { it.id == "PAY-${invoice.id}-DP" } ?: payments.firstOrNull()
                    val cashflow = CashflowTransactionEntity(
                        id = "CSH-${System.currentTimeMillis()}-${(100..999).random()}",
                        tanggal = invoice.tanggal,
                        nominal = invoice.downPayment,
                        kategori = "Penjualan",
                        tipe = "MASUK",
                        // Rekening asal disimpan di metode payment DP ("Transfer Bank BCA" / "Kas Tunai")
                        metodePembayaran = if (dpPayment?.metode == "Kas Tunai") "Kas Tunai" else "Transfer Bank",
                        sumberDana = dpPayment?.metode?.removePrefix("Transfer Bank")?.trim()?.ifBlank { null } ?: "BCA",
                        keterangan = "DP Invoice ${invoice.nomorInvoice} (Disetujui)",
                        buktiPath = dpPayment?.buktiPath,
                        invoiceId = invoice.id,
                        statusApproval = "Disetujui",
                        referensiTransaksi = invoice.nomorInvoice
                    )
                    cashflowTransactionDao.insertTransaction(cashflow)
                } else if (existingCashflow.statusApproval != "Disetujui") {
                    cashflowTransactionDao.updateApprovalStatus(existingCashflow.id, "Disetujui", null)
                }
            }

            logActivity(
                tipe = "APPROVAL",
                judul = "Invoice Disetujui",
                deskripsi = "Invoice ${invoice.nomorInvoice} telah disetujui owner. Stok dipesan dan cashflow dicatat.",
                refId = invoiceId
            )
        }
        syncInvoiceAndItems(invoiceId, emptyList()) // status, modal FIFO & stok terbaru ke device lain
    }

    suspend fun rejectInvoice(invoiceId: String, alasan: String? = null) = withContext(Dispatchers.IO) {
        db.withTransaction {
            val invoice = invoiceDao.getInvoiceById(invoiceId) ?: return@withTransaction
            invoiceDao.updateApprovalStatus(invoiceId, "Ditolak", alasan)
            // Uang yang sudah diterima untuk pesanan ditolak jadi kredit customer: refund tunai atau potong ke pesanan lain
            val sudahDibayar = paymentDao.getPaymentsForInvoice(invoiceId).sumOf { it.jumlah }
            if (sudahDibayar > 0.5) {
                hutangPiutangDao.insertHutangPiutang(
                    HutangPiutangEntity(
                        id = "HTG-REFUND-$invoiceId",
                        tipe = "HUTANG",
                        pihak = customerDao.getCustomerById(invoice.customerId)?.namaCustomer ?: "Customer",
                        keterangan = "DP pesanan ${invoice.nomorInvoice} yang ditolak (refund atau potong ke pesanan lain)",
                        nominal = sudahDibayar,
                        tanggal = Formatters.getCurrentDateStr()
                    )
                )
            }

            // Bersihkan task Make-to-Order defisit yang sempat digenerate
            val activeTasks = productionTaskDao.getActiveTasks()
            for (t in activeTasks) {
                val refs = productionTaskDao.getTaskInvoiceRefs(t.id).filter { it.invoiceId == invoiceId }
                for (r in refs) {
                    val newTarget = (t.qtyTarget - r.qtyDefisit).coerceAtLeast(0)
                    productionTaskDao.deleteTaskInvoiceRef(t.id, invoiceId)
                    if (newTarget == 0) {
                        productionTaskDao.deleteTask(t)
                    } else {
                        productionTaskDao.updateTask(t.copy(qtyTarget = newTarget))
                    }
                }
            }

            logActivity(
                tipe = "APPROVAL",
                judul = "Invoice Ditolak",
                deskripsi = "Invoice ${invoice.nomorInvoice} ditolak: ${alasan ?: "Tanpa alasan"}",
                refId = invoiceId
            )
        }
        try {
            hutangPiutangDao.getHutangPiutangById("HTG-REFUND-$invoiceId")?.let { com.gudangku.admin.sync.FirestoreSyncManager.syncHutangPiutang(it) }
            invoiceDao.getInvoiceById(invoiceId)?.let { com.gudangku.admin.sync.FirestoreSyncManager.syncInvoice(it) }
        } catch (_: Exception) {}
    }

    suspend fun approveCashflow(transactionId: String) = withContext(Dispatchers.IO) {
        cashflowTransactionDao.updateApprovalStatus(transactionId, "Disetujui", null)
        logActivity(
            tipe = "APPROVAL",
            judul = "Pengeluaran Kas Disetujui",
            deskripsi = "Transaksi $transactionId telah disetujui",
            refId = transactionId
        )
    }

    suspend fun rejectCashflow(transactionId: String, alasan: String? = null) = withContext(Dispatchers.IO) {
        cashflowTransactionDao.updateApprovalStatus(transactionId, "Ditolak", alasan)
        logActivity(
            tipe = "APPROVAL",
            judul = "Pengeluaran Kas Ditolak",
            deskripsi = "Transaksi $transactionId ditolak: ${alasan ?: "Tanpa alasan"}",
            refId = transactionId
        )
    }

    suspend fun setCashflowApproval(id: String, status: String) = withContext(Dispatchers.IO) {
        if (status.equals("APPROVED", ignoreCase = true) || status.equals("Disetujui", ignoreCase = true)) {
            approveCashflow(id)
        } else {
            rejectCashflow(id, null)
        }
    }

    suspend fun reorderProductionTasks(tasks: List<ProductionTaskEntity>) = withContext(Dispatchers.IO) {
        tasks.forEachIndexed { index, task ->
            productionTaskDao.updateTaskOrderIndex(task.id, index + 1)
        }
    }

    suspend fun setBankReference(id: String, bankRef: String) = withContext(Dispatchers.IO) {
        val all = cashflowTransactionDao.getTransactionsInRange("2000-01-01", "2099-12-31")
        val tx = all.find { it.id == id } ?: return@withContext
        cashflowTransactionDao.updateTransaction(tx.copy(referensiTransaksi = bankRef))
        logActivity(
            tipe = "REKONSILIASI",
            judul = "Ref Bank Dicocokkan",
            deskripsi = "No. mutasi $bankRef untuk ${Formatters.formatRupiah(tx.nominal)}",
            refId = id
        )
    }

    private suspend fun resolveApprovalStatus(nominal: Double, diskonPersen: Double = 0.0): String {
        val profile = companyProfileDao.getCompanyProfile()
        val needs = Formatters.needsOwnerApproval(
            nominal = nominal,
            diskonPersen = diskonPersen,
            thresholdNominal = Double.MAX_VALUE, // batas nominal dinonaktifkan; hanya diskon yang memicu approval
            thresholdDiskon = profile?.thresholdApprovalDiskonPersen ?: 15.0
        )
        return if (needs) "Menunggu Persetujuan" else "Disetujui"
    }

    suspend fun deleteManualCashflow(transaction: CashflowTransactionEntity) = withContext(Dispatchers.IO) {
        if (transaction.invoiceId != null) {
            throw IllegalStateException("Transaksi kas dari invoice tidak boleh dihapus manual dari cashflow!")
        }
        cashflowTransactionDao.deleteTransaction(transaction)
        // Pembayaran utang/piutang dihapus -> status catatannya mengikuti sisa terbaru
        transaction.hutangPiutangId?.let { hpId ->
            hutangPiutangDao.getHutangPiutangById(hpId)?.let { hp ->
                val sisa = hp.nominal - cashflowTransactionDao.getPaidForHutangPiutang(hpId)
                val updated = hp.copy(status = if (sisa <= 0.5) "Lunas" else "Belum Lunas")
                hutangPiutangDao.updateHutangPiutang(updated)
                try { com.gudangku.admin.sync.FirestoreSyncManager.syncHutangPiutang(updated) } catch (_: Exception) {}
            }
        }
        logActivity(
            tipe = "CASHFLOW",
            judul = "Transaksi Kas Dihapus",
            deskripsi = "Transaksi senilai ${Formatters.formatRupiah(transaction.nominal)} dihapus",
            refId = transaction.id
        )
    }

    // ----------------------------------------------------
    // 6. HUTANG & PIUTANG MANUAL
    // ----------------------------------------------------
    fun getAllHutangPiutangFlow(): Flow<List<HutangPiutangEntity>> = hutangPiutangDao.getAllHutangPiutangFlow()
    fun getHutangPiutangByTipeFlow(tipe: String): Flow<List<HutangPiutangEntity>> = hutangPiutangDao.getHutangPiutangByTipeFlow(tipe)

    suspend fun saveHutangPiutang(item: HutangPiutangEntity) = withContext(Dispatchers.IO) {
        hutangPiutangDao.insertHutangPiutang(item)
        com.gudangku.admin.sync.FirestoreSyncManager.syncHutangPiutang(item)
        logActivity(
            tipe = "CASHFLOW",
            judul = "${item.tipe} Dicatat: ${item.pihak}",
            deskripsi = "Nominal: ${Formatters.formatRupiah(item.nominal)} - ${item.keterangan}",
            refId = item.id
        )
    }

    /**
     * Utang supplier dari barang yang sudah diterima (opsi Tempo). Faktur supplier biasanya datang beberapa hari
     * kemudian, jadi status awalnya MENUNGGU; jatuh tempo sementara = tanggal terima + termin supplier.
     */
    suspend fun recordSupplierDebtOnReceipt(
        supplierName: String,
        nominal: Double,
        tanggal: String,
        noReferensi: String,
        poId: String? = null
    ): HutangPiutangEntity = withContext(Dispatchers.IO) {
        require(nominal > 0.0) { "Nominal utang harus lebih dari 0" }
        val pihak = supplierName.ifBlank { "Supplier Pabrik" }
        val supplier = supplierDao.getAllSuppliers().firstOrNull { it.nama.equals(pihak, ignoreCase = true) }
        val termin = supplier?.terminHari ?: 30
        val hutang = HutangPiutangEntity(
            id = "HTG-${System.currentTimeMillis()}-${(100..999).random()}",
            tipe = "HUTANG",
            pihak = pihak,
            keterangan = "Pembelian barang (Ref: ${noReferensi.ifBlank { "-" }})",
            nominal = nominal,
            tanggal = tanggal,
            jatuhTempo = addDays(tanggal, termin),
            status = "Belum Lunas",
            statusFaktur = "MENUNGGU",
            poId = poId
        )
        saveHutangPiutang(hutang)
        hutang
    }

    /** Faktur supplier datang: lengkapi nomor, tanggal, biaya tambahan/potongan; jatuh tempo dihitung ulang dari tanggal faktur. */
    suspend fun completeSupplierInvoice(
        hutangId: String,
        nomorFaktur: String,
        tanggalFaktur: String,
        biayaTambahan: Double = 0.0,
        potongan: Double = 0.0
    ) = withContext(Dispatchers.IO) {
        require(nomorFaktur.isNotBlank()) { "Nomor faktur wajib diisi" }
        val item = hutangPiutangDao.getHutangPiutangById(hutangId) ?: throw IllegalArgumentException("Utang tidak ditemukan")
        require(item.statusFaktur == "MENUNGGU") { "Faktur utang ini sudah dilengkapi" }
        val newNominal = item.nominal + biayaTambahan - potongan
        require(newNominal > 0.0) { "Total faktur harus lebih dari 0" }
        val paid = cashflowTransactionDao.getPaidForHutangPiutang(hutangId)
        require(newNominal + 0.5 >= paid) { "Total faktur lebih kecil dari yang sudah dibayar" }
        val termin = supplierDao.getAllSuppliers().firstOrNull { it.nama.equals(item.pihak, ignoreCase = true) }?.terminHari ?: 30
        val updated = item.copy(
            nominal = newNominal,
            nomorFaktur = nomorFaktur.trim(),
            tanggalFaktur = tanggalFaktur,
            jatuhTempo = addDays(tanggalFaktur, termin),
            statusFaktur = "TERBIT",
            keterangan = "${item.keterangan} • Faktur ${nomorFaktur.trim()}",
            status = if (newNominal - paid <= 0.5) "Lunas" else "Belum Lunas"
        )
        hutangPiutangDao.updateHutangPiutang(updated)
        logActivity("CASHFLOW", "Faktur Supplier Dilengkapi", "${item.pihak}: ${nomorFaktur.trim()} • ${Formatters.formatRupiah(newNominal)}", hutangId)
        try { com.gudangku.admin.sync.FirestoreSyncManager.syncHutangPiutang(updated) } catch (_: Exception) {}
    }

    /**
     * Laba per pesanan dari biaya nyata: harga jual - modal FIFO (termasuk ongkir pabrik) - jasa sablon - ongkir kirim
     * - fee marketing - kerugian (scrap/reject pesanan ini). Pesanan batal: tanpa pendapatan & modal barang, sisa biayanya = rugi.
     */
    suspend fun labaPesanan(invoiceId: String): LabaPesanan? = withContext(Dispatchers.IO) {
        val inv = invoiceDao.getInvoiceById(invoiceId) ?: return@withContext null
        val batal = inv.statusPesanan.equals("Batal", ignoreCase = true)
        val items = invoiceItemDao.getItemsForInvoice(invoiceId)
        var hpp = 0.0
        if (!batal && inv.statusApproval == "Disetujui") {
            for (it in items) {
                val perPcs = it.hppFifoPerPcs.takeIf { h -> h > 0.0 } ?: it.modalCup.takeIf { m -> m > 0.0 }
                    ?: productDao.getProductByKode(it.kodeBarang)?.hargaBeli ?: 0.0
                hpp += it.qty * perPcs
            }
            hpp += stockMovementDao.getMovementsByInvoice(invoiceId).filter { it.referensi.contains(REF_TUTUP_BUNDLING) }.sumOf { it.qty * it.hargaSatuan }
        }
        val taskIds = productionTaskDao.getTasksForInvoice(invoiceId)
        var sablon = 0.0
        val nomorTask = mutableListOf<String>()
        for (id in taskIds) {
            sablon += hutangPiutangDao.getHutangPiutangById(idJasaSablon(id))?.nominal ?: 0.0
            productionTaskDao.getTaskById(id)?.nomorTask?.let { nomorTask += it }
        }
        val kerugian = kerugianPersediaan(
            stockMovementDao.getMovementsByInvoice(invoiceId).filter { it.tipe == "SCRAP" } +
                stockMovementDao.getAllMovements().filter { m -> m.tipe == "REJECT" && nomorTask.any { m.referensi.endsWith(it) } }
        )
        // Bahan produksi (cat, lis) yang terpakai untuk task pesanan ini, dikurangi yang dikembalikan
        val semuaMutasi = stockMovementDao.getAllMovements()
        val bahan = nomorTask.sumOf { n ->
            semuaMutasi.filter { it.tipe == "KELUAR" && it.referensi == "Pemakaian produksi $n" }.sumOf { it.qty * it.hargaSatuan } -
                semuaMutasi.filter { it.tipe == "RETUR_MASUK" && it.referensi == "Batal Pemakaian produksi $n" }.sumOf { it.qty * it.hargaSatuan }
        }
        LabaPesanan(
            pendapatan = if (batal) 0.0 else inv.totalAkhir,
            hppBarang = hpp + bahan,
            jasaSablon = sablon,
            ongkirKirim = cashflowTransactionDao.sumKeluarByKategoriRef(KATEGORI_ONGKIR_KIRIM, inv.nomorInvoice),
            feeMarketing = hutangPiutangDao.getHutangPiutangById(idFeeMarketing(invoiceId))?.nominal ?: 0.0,
            kerugian = kerugian
        )
    }

    /** Semua jurnal yang seharusnya ada menurut data sumber saat ini. */
    private suspend fun rencanaJurnalSemua(hariIni: String): List<RencanaJurnal> {
        val hargaBeli = productDao.getAllProducts().associate { it.kodeBarang to it.hargaBeli }
        val itemsPerInvoice = invoiceItemDao.getAllItems().groupBy { it.invoiceId }
        val hpPerId = hutangPiutangDao.getAllHutangPiutangFlow().first().associateBy { it.id }
        val mutasi = stockMovementDao.getAllMovements()
        val tutupBundling = biayaTutupBundling(mutasi)
        val invoices = invoiceDao.getAllInvoices()

        // Analitik per pesanan (analytic account Odoo): setiap jurnal biaya ditandai id invoice-nya
        val invoicePerNomor = invoices.associate { it.nomorInvoice to it.id }
        val tasks = productionTaskDao.getAllTasksFlow().first()
        // Satu task produksi = satu baris dari satu invoice
        val invoicePerTask = tasks.associate { t -> t.id to productionTaskDao.getInvoicesForTask(t.id).firstOrNull() }
        val invoicePerNomorTask = tasks.associate { t -> t.nomorTask to invoicePerTask[t.id] }
        val invoicePerRetur = returBarangDao.getAllReturFlow().first().associate { it.id to it.invoiceIdAsal }
        val invoicePerPayment = paymentDao.getAllPayments().associate { it.id to it.invoiceId }
        fun pesananHp(hp: HutangPiutangEntity): String? = when {
            hp.id.startsWith("HTG-SABLON-") -> invoicePerTask[hp.id.removePrefix("HTG-SABLON-")]
            hp.id.startsWith("HTG-FEE-") -> hp.id.removePrefix("HTG-FEE-")
            hp.id.startsWith("HTG-REFUND-") -> hp.id.removePrefix("HTG-REFUND-")
            hp.id.startsWith("HTG-RETUR-") -> invoicePerRetur[hp.id.removePrefix("HTG-RETUR-")]
            hp.id.startsWith("PTG-FEE-") -> invoicePerRetur[hp.id.removePrefix("PTG-FEE-")]
            hp.id.startsWith("HTG-LEBIH-") -> invoicePerPayment[hp.id.removePrefix("HTG-LEBIH-")]
            else -> null
        }
        fun pesananMutasi(m: StockMovementEntity): String? = m.invoiceId
            ?: m.referensi.takeIf { it.startsWith("Reject Produksi ") }?.let { invoicePerNomorTask[it.removePrefix("Reject Produksi ")] }
            ?: m.referensi.removePrefix("Batal ").takeIf { it.startsWith("Pemakaian produksi ") }?.let { invoicePerNomorTask[it.removePrefix("Pemakaian produksi ")] }

        val kas = cashflowTransactionDao.getAllTransactionsFlow().first()
        return invoices.flatMap { inv ->
            jurnalInvoice(inv, itemsPerInvoice[inv.id].orEmpty(), tutupBundling[inv.id] ?: 0.0) { hargaBeli[it] ?: 0.0 }
        } +
            kas.flatMap { jurnalPenyusutan(it, hariIni) } +
            kas.mapNotNull { tx ->
                val hp = tx.hutangPiutangId?.let { hpPerId[it] }
                jurnalKas(tx, hp, tx.invoiceId ?: tx.referensiTransaksi?.let { invoicePerNomor[it] } ?: hp?.let { pesananHp(it) })
            } +
            hpPerId.values.mapNotNull { jurnalHutangPiutang(it, pesananHp(it)) } +
            mutasi.mapNotNull { jurnalMutasiStok(it, pesananMutasi(it)) }
    }

    private fun biayaTutupBundling(mutasi: List<StockMovementEntity>): Map<String, Double> =
        mutasi.filter { it.invoiceId != null && it.referensi.contains(REF_TUTUP_BUNDLING) }
            .groupBy { it.invoiceId!! }.mapValues { e -> e.value.sumOf { it.qty * it.hargaSatuan } }

    /**
     * Biaya nyata per baris cup untuk Master List (cara Odoo: modal FIFO + jurnal analitik per pesanan).
     * Kunci = id baris cup. Komponen yang belum terjadi bernilai null (laporan memakai estimasi BOM).
     */
    suspend fun biayaNyataPerBaris(invoiceIds: Collection<String>): Map<String, BiayaPerPcs> = withContext(Dispatchers.IO) {
        val jurnalPesanan = jurnalDao.getAllBaris().filter { it.pesanan in invoiceIds }
            .groupBy { it.pesanan!! }
            .mapValues { e -> e.value.groupBy { it.akun }.mapValues { a -> a.value.sumOf { it.debit - it.kredit } } }
        val tutupBundling = biayaTutupBundling(stockMovementDao.getAllMovements())
        invoiceIds.flatMap { id ->
            biayaPerBaris(invoiceItemDao.getItemsForInvoice(id), jurnalPesanan[id].orEmpty(), tutupBundling[id] ?: 0.0).entries
        }.associate { it.key to it.value }
    }

    /**
     * Bentuk jurnal dari semua catatan sumber dan simpan yang baru (ala posting Odoo). Aman dipanggil berulang:
     * yang tidak berubah dilewati, yang berubah dibalik + versi baru. Jalankan hanya di HP yang menjalankan ERP.
     * Mengembalikan jumlah jurnal baru.
     */
    suspend fun postingJurnal(hariIni: String = Formatters.getCurrentDateStr()): Int = withContext(Dispatchers.IO) {
        postingMutex.withLock {
            val rencana = rencanaJurnalSemua(hariIni)
            val kunciRencana = rencana.map { it.kunci }.toSet()
            val (tandaTutup, ada) = jurnalDao.getAllJurnal().partition { it.kunci == KUNCI_TUTUP_BUKU }
            // Mutasi stok tidak tersinkron antar HP & tidak pernah dihapus: jangan dibalik kalau tidak ada di HP ini
            val baru = rencanaPosting(
                rencana, ada, jurnalDao.getAllBaris().groupBy { it.jurnalId }, hariIni,
                janganBalikKalauHilang = { it.startsWith("STK-") },
                kunciSampai = tandaTutup.maxOfOrNull { it.tanggal }
            )
            val balikKarenaHilang = baru.count { it.jurnal.dibalikDari != null && it.jurnal.kunci !in kunciRencana }
            // Data di HP ini kemungkinan belum lengkap (baru install / belum selesai tarik data): jangan membalik massal
            check(balikKarenaHilang <= 25) { "Posting jurnal dibatalkan: $balikKarenaHilang sumber hilang sekaligus, cek sinkron data dulu" }
            if (baru.isEmpty()) return@withLock 0
            db.withTransaction {
                for (j in baru) {
                    jurnalDao.insertJurnal(j.jurnal)
                    jurnalDao.insertBaris(j.baris)
                }
            }
            for (j in baru) {
                try { com.gudangku.admin.sync.FirestoreSyncManager.syncJurnal(j.jurnal, j.baris) } catch (_: Exception) {}
            }
            baru.size
        }
    }

    suspend fun tanggalTutupBuku(): String? = withContext(Dispatchers.IO) {
        jurnalDao.getAllJurnal().filter { it.kunci == KUNCI_TUTUP_BUKU }.maxOfOrNull { it.tanggal }
    }

    /**
     * Tutup buku sampai [sampai] (lock date Odoo). Semua transaksi dijurnal dulu, lalu periode dikunci permanen:
     * transaksi baru bertanggal di periode itu dijurnal ke hari sesudah tutup buku, laporan bulan tertutup tidak berubah lagi.
     */
    suspend fun tutupBuku(sampai: String, hariIni: String = Formatters.getCurrentDateStr()) = withContext(Dispatchers.IO) {
        require(sampai < hariIni) { "Tutup buku hanya untuk tanggal yang sudah lewat" }
        val lama = tanggalTutupBuku()
        require(lama == null || sampai > lama) { "Buku sudah ditutup sampai $lama" }
        postingJurnal(hariIni)
        val tanda = JurnalEntity("TUTUP-$sampai", KUNCI_TUTUP_BUKU, 1, sampai, "Tutup Buku", "Periode sampai $sampai dikunci", null, "")
        postingMutex.withLock { jurnalDao.insertJurnal(tanda) }
        try { com.gudangku.admin.sync.FirestoreSyncManager.syncJurnal(tanda, emptyList()) } catch (_: Exception) {}
        logActivity("JURNAL", "Tutup Buku", "Periode sampai $sampai dikunci", tanda.id)
    }

    /** Laporan keuangan dari jurnal untuk periode [dari]..[sampai] (yyyy-MM-dd). null kalau belum ada jurnal. */
    suspend fun laporanJurnal(dari: String, sampai: String): LaporanJurnal? = withContext(Dispatchers.IO) {
        val jurnal = jurnalDao.getAllJurnal().filter { it.kunci != KUNCI_TUTUP_BUKU }
        if (jurnal.isEmpty()) return@withContext null
        val baris = jurnalDao.getAllBaris()
        val perJurnal = baris.groupBy { it.jurnalId }
        val semua = saldoPerAkun(jurnal, baris, "9999-12-31").associateBy { it.akun }
        fun saldo(akun: String) = semua[akun]?.saldo ?: 0.0

        val kasData = cashflowTransactionDao.getAllTransactionsFlow().first()
            .filter { jurnalKas(it, null) != null }
            .sumOf { if (it.tipe == "MASUK") it.nominal else -it.nominal }
        var utangData = 0.0
        for (hp in hutangPiutangDao.getAllHutangPiutangFlow().first()) {
            if (hp.tipe == "HUTANG" && PREFIX_KREDIT_CUSTOMER.none { hp.id.startsWith(it) }) {
                utangData += hp.nominal - cashflowTransactionDao.getPaidForHutangPiutang(hp.id)
            }
        }
        val persediaanFifo = stockBatchDao.getAllBatchesFlow().first().sumOf { it.qtyTersisa * it.hargaBeliPabrik }
        val cek = listOf(
            CekKonsistensi("Jurnal seimbang (debit = kredit)", semua.values.sumOf { it.debit }, semua.values.sumOf { it.kredit }, "Harus sama persis"),
            CekKonsistensi("Kas & Bank vs Cashflow", saldo(Akun.KAS), kasData, "Transaksi kas yang sah, tanpa pindah dana antar rekening"),
            CekKonsistensi("Utang Usaha vs sisa utang", -saldo(Akun.UTANG_USAHA), utangData, "Utang supplier, jasa sablon, fee & utang manual"),
            CekKonsistensi("Persediaan vs nilai FIFO", saldo(Akun.PERSEDIAAN), persediaanFifo, "Akurat di HP yang menjalankan ERP; selisih = beda harga catat vs harga batch"),
            CekKonsistensi("Kliring pembelian", -saldo(Akun.PEMBELIAN_BELUM_DITAGIH), 0.0, "Barang masuk yang belum ditagih/dibayar supplier, atau beda harga")
        )
        LaporanJurnal(
            laporan = LaporanKeuangan(dari, sampai, saldoPerAkun(jurnal, baris, sampai), saldoPerAkun(jurnal, baris, sampai, dari)),
            saldoAwal = saldoPerAkun(jurnal.filter { it.tanggal < dari }, baris, "9999-12-31").associate { it.akun to it.saldo },
            jurnal = jurnal.filter { it.tanggal in dari..sampai }.map { JurnalBaru(it, perJurnal[it.id].orEmpty()) },
            cek = cek
        )
    }

    /** Laba nyata semua pesanan sah dalam periode (Master List di dalam app), laba terbesar dulu. */
    /**
     * Analisis penjualan per customer (Odoo: sales analysis) untuk pesanan bertanggal [dari]..[sampai] (yyyy-MM-dd):
     * omzet, laba (biaya nyata dari jurnal, lihat [labaPesanan]), rata-rata hari bayar pesanan yang sudah lunas,
     * dan piutang yang masih terbuka saat ini. Urut dari laba terbesar.
     */
    suspend fun analisisCustomer(dari: String, sampai: String): List<AnalisisCustomer> = withContext(Dispatchers.IO) {
        val semua = invoiceDao.getAllInvoices().filter { it.statusApproval == "Disetujui" && !it.statusPesanan.equals("Batal", ignoreCase = true) }
        val bayar = paymentDao.getAllPayments().groupBy { it.invoiceId }
        fun sisa(inv: InvoiceEntity) = (inv.totalAkhir - (bayar[inv.id]?.sumOf { it.jumlah } ?: 0.0)).coerceAtLeast(0.0)
        semua.filter { normalTanggal(it.tanggal) in dari..sampai }
            .groupBy { it.customerId }
            .map { (customerId, daftar) ->
                val hariBayar = daftar.filter { sisa(it) <= 0.5 && !bayar[it.id].isNullOrEmpty() }.mapNotNull { inv ->
                    runCatching {
                        val mulai = java.time.LocalDate.parse(normalTanggal(inv.tanggalKirim ?: inv.tanggal))
                        val lunas = java.time.LocalDate.parse(normalTanggal(bayar[inv.id]!!.maxOf { normalTanggal(it.tanggal) }))
                        java.time.temporal.ChronoUnit.DAYS.between(mulai, lunas).coerceAtLeast(0L).toDouble()
                    }.getOrNull()
                }
                val c = customerDao.getCustomerById(customerId)
                AnalisisCustomer(
                    customerId = customerId,
                    nama = c?.namaBisnis?.takeIf { it.isNotBlank() } ?: c?.namaCustomer ?: customerId,
                    jumlahPesanan = daftar.size,
                    omzet = daftar.sumOf { it.totalAkhir },
                    laba = daftar.sumOf { labaPesanan(it.id)?.laba ?: 0.0 },
                    rataHariBayar = hariBayar.takeIf { it.isNotEmpty() }?.average(),
                    piutang = semua.filter { it.customerId == customerId }.sumOf { sisa(it) }
                )
            }
            .sortedByDescending { it.laba }
    }

    suspend fun labaPesananPeriode(dari: String, sampai: String): List<Pair<InvoiceEntity, LabaPesanan>> = withContext(Dispatchers.IO) {
        invoiceDao.getInvoicesInRange(dari, sampai)
            .filter { it.statusApproval == "Disetujui" && !it.statusPesanan.equals("Batal", ignoreCase = true) }
            .mapNotNull { inv -> labaPesanan(inv.id)?.let { inv to it } }
            .sortedByDescending { it.second.laba }
    }

    /** Neraca sederhana per hari ini (kas, piutang, persediaan FIFO vs utang & modal). */
    suspend fun neraca(): Neraca = withContext(Dispatchers.IO) {
        val transaksi = cashflowTransactionDao.getAllTransactionsFlow().first() // semua baris, format tanggal campur
            .filter { it.statusApproval !in setOf("Menunggu Persetujuan", "Ditolak", "PENDING", "REJECTED") }
        val dibayarPerInvoice = paymentDao.getAllPayments().groupBy { it.invoiceId }.mapValues { e -> e.value.sumOf { it.jumlah } }
        val piutangPesanan = invoiceDao.getAllInvoices()
            .filter { it.statusApproval == "Disetujui" && !it.statusPesanan.equals("Batal", ignoreCase = true) }
            .sumOf { (it.totalAkhir - (dibayarPerInvoice[it.id] ?: 0.0)).coerceAtLeast(0.0) }
        suspend fun sisa(hp: HutangPiutangEntity) = (hp.nominal - cashflowTransactionDao.getPaidForHutangPiutang(hp.id)).coerceAtLeast(0.0)
        var piutangManual = 0.0
        for (hp in hutangPiutangDao.getActivePiutang()) piutangManual += sisa(hp)
        var utang = 0.0
        for (hp in hutangPiutangDao.getActiveHutang()) utang += sisa(hp)
        Neraca(
            kas = transaksi.sumOf { if (it.tipe == "MASUK") it.nominal else -it.nominal },
            piutang = piutangPesanan + piutangManual,
            persediaan = stockBatchDao.getAllBatchesFlow().first().sumOf { it.qtyTersisa * it.hargaBeliPabrik },
            utang = utang,
            // Saldo awal rekening = modal pembuka, bukan laba ditahan
            modalDisetor = transaksi.filter { it.kategori == "Setoran Modal" || it.kategori == KATEGORI_SALDO_AWAL }.sumOf { it.nominal } -
                transaksi.filter { it.kategori == "Pengembalian Modal / Dividen" }.sumOf { it.nominal }
        )
    }

    /** Untuk notifikasi harian: utang yang jatuh tempo <= 2 hari lagi (atau sudah lewat) & piutang yang sudah lewat jatuh tempo. */
    /** Barang yang perlu diorder. [denganSupplier] = cari supplier & harga termurah (lebih berat). */
    suspend fun saranRestock(denganSupplier: Boolean = true): List<SaranRestock> = withContext(Dispatchers.IO) {
        val poBerjalan = purchaseOrderDao.getAllPurchaseOrders().filter { it.status == "Dipesan" || it.status == "Dikirim Supplier" }
        val masukPo = poBerjalan.flatMap { purchaseOrderDao.getPOItems(it.id) }.groupBy { it.kodeBarang }.mapValues { e -> e.value.sumOf { it.qty } }
        val dipesan = stokDipesan()
        productDao.getAllProducts().filter { !it.isArchived }.mapNotNull { p ->
            val masuk = masukPo[p.kodeBarang] ?: 0
            // Odoo: stok perkiraan = fisik - dipesan pesanan + PO berjalan
            val qty = qtyRestock(p.stockQty - (dipesan[p.kodeBarang] ?: 0) + masuk, p.reorderPoint, p.stokMaks, p.uomDusToPcs)
            if (qty <= 0) return@mapNotNull null
            val termurah = if (denganSupplier) bandingHargaSupplier(p.kodeBarang).minByOrNull { it.hargaSampaiGudang } else null
            SaranRestock(
                kodeBarang = p.kodeBarang,
                namaBarang = p.namaBarang,
                stok = p.stockQty,
                masukPo = masuk,
                min = p.reorderPoint,
                maks = if (p.stokMaks > p.reorderPoint) p.stokMaks else p.reorderPoint * 2,
                qtySaran = qty,
                supplier = termurah?.supplier,
                kodeBeli = termurah?.kodeBarang ?: p.kodeBarang,
                hargaBeli = termurah?.hargaBeli ?: p.hargaBeli
            )
        }
    }

    /** Buat PO (status Dipesan) dari saran restock untuk satu supplier, seperti RFQ otomatis Odoo. Mengembalikan nomor PO. */
    suspend fun buatPoDariSaran(supplier: String, saran: List<SaranRestock>): String = withContext(Dispatchers.IO) {
        require(saran.isNotEmpty()) { "Tidak ada barang untuk diorder" }
        val poId = "PO-${System.currentTimeMillis()}"
        val nomor = ambilNomorPOResmi()
        val items = saran.mapIndexed { i, s ->
            val nama = productDao.getProductByKode(s.kodeBeli)?.namaBarang ?: s.namaBarang
            PurchaseOrderItemEntity(id = "POI-$poId-$i", poId = poId, kodeBarang = s.kodeBeli, namaBarang = nama, qty = s.qtySaran, hargaSatuan = s.hargaBeli, subtotal = s.qtySaran * s.hargaBeli)
        }
        createPurchaseOrder(
            PurchaseOrderEntity(
                id = poId,
                nomorPO = nomor,
                supplierId = supplier,
                tanggalPesan = Formatters.getCurrentDateStr(),
                totalHarga = items.sumOf { it.subtotal },
                catatan = "Dari saran restock (stok di bawah minimal)",
                status = "Dipesan"
            ),
            items
        )
        nomor
    }

    /** Daftar pekerjaan yang menunggu admin/Owner hari ini (hanya yang jumlahnya > 0). */
    suspend fun perluTindakan(hariIni: String = Formatters.getCurrentDateStr()): List<Tindakan> = withContext(Dispatchers.IO) {
        val hasil = mutableListOf<Tindakan>()
        fun tambah(jumlah: Int, judul: String, keterangan: String, rute: String) {
            if (jumlah > 0) hasil += Tindakan(judul, keterangan, jumlah, rute)
        }
        val approval = getPendingApprovalInvoicesFlow().first().size + getPendingApprovalTransactionsFlow().first().size
        tambah(approval, "Menunggu persetujuan Owner", "Invoice margin/MOQ & transaksi kas yang perlu di-ACC", "approvals")

        val aktif = invoiceDao.getAllInvoices().filter { it.statusApproval == "Disetujui" && !it.statusPesanan.equals("Batal", ignoreCase = true) }
        val menungguDp = aktif.count { inv ->
            inv.statusPesanan !in setOf("Lunas", "Siap Kirim", "Dikirim", "Selesai") &&
                productionTaskDao.getTasksForInvoice(inv.id).isEmpty() &&
                paymentDao.getPaymentsForInvoice(inv.id).isEmpty() &&
                customerDao.getCustomerById(inv.customerId)?.bolehTanpaDp != true
        }
        tambah(menungguDp, "Pesanan menunggu DP", "Produksi belum jalan sampai DP dicatat", "invoices")

        val jt = ringkasanJatuhTempo(hariIni)
        tambah(jt.piutangJumlah, "Piutang lewat jatuh tempo", "Total ${Formatters.formatRupiah(jt.piutangTotal)} — lihat umur piutang & tagih via WA", "umur_piutang")
        tambah(jt.hutangJumlah, "Utang jatuh tempo ≤ 2 hari", "Total ${Formatters.formatRupiah(jt.hutangTotal)}", "hutang_piutang")

        val fakturBelumDatang = hutangPiutangDao.getActiveHutang().count { it.statusFaktur == "MENUNGGU" }
        tambah(fakturBelumDatang, "Faktur supplier belum datang", "Barang sudah diterima, lengkapi nomor & tanggal faktur", "hutang_piutang")
        tambah(
            hppCustomerDao.getAll().count { h -> h.hargaJual > 0.0 && rincianHpp(h.customerId, h.kodeBarang).dibawahTarget },
            "Harga customer di bawah target margin", "HPP naik; cek harga saran di HPP per Customer", "hpp_customer"
        )
        tambah(cocokPembelian().size, "Pembelian tidak cocok", "Jumlah, harga, atau faktur supplier beda dengan PO", "cocok_pembelian")

        val produksiTelat = productionTaskDao.getAllTasksFlow().first()
            .count { !it.status.equals("Selesai", ignoreCase = true) && normalTanggal(it.deadlineTanggal) <= hariIni }
        tambah(produksiTelat, "Produksi deadline hari ini / lewat", "Task sablon yang belum selesai", "production")

        tambah(aktif.count { it.statusPesanan == "Siap Kirim" }, "Pesanan siap kirim", "Buat surat jalan & atur pengiriman", "surat_jalan")
        // Server tidak bisa menghitung margin (modal ada di dokumen item), jadi diperiksa ulang di sini: invoice yang menurut
        // aturan butuh ACC tapi tidak punya tanda ACC Owner (tanda itu hanya bisa diisi Owner, dijaga rules Firestore)
        tambah(
            aktif.count { !it.accOwner && perluAccOwner(it, invoiceItemDao.getItemsForInvoice(it.id)) },
            "Disetujui tanpa ACC Owner", "Margin, MOQ, atau diskon butuh ACC tapi tidak ada persetujuan Owner", "invoices"
        )
        // Opname rutin: mulai tanggal 25, ingatkan kalau bulan ini belum ada stok opname (sebelum tutup buku)
        if (hariIni.takeLast(2).toIntOrNull()?.let { it >= 25 } == true) {
            val bulanIni = hariIni.take(7)
            val sudahOpname = activityLogDao.hitungLog("OPNAME_SESI", bulanIni) > 0 ||
                stockMovementDao.getAllMovements().any { it.tipe == "OPNAME" && normalTanggal(it.tanggal).startsWith(bulanIni) }
            tambah(if (sudahOpname) 0 else 1, "Stok opname bulan ini", "Hitung stok fisik sebelum tutup buku akhir bulan", "stock")
        }
        val batasKirim = addDays(hariIni, -7)
        tambah(
            aktif.count { it.tanggalKirim == null && normalTanggal(it.tanggal) <= batasKirim },
            "Pesanan belum dikirim > 7 hari", "Stok masih dipesan; isi kurir di surat jalan supaya stok keluar", "surat_jalan"
        )
        tambah(saranRestock(denganSupplier = false).size, "Barang perlu restock", "Stok + PO berjalan di bawah stok minimal", "stock/restock")
        val followUp = prospekDao.getAll().count { p -> p.tahap !in setOf("Deal", "Batal") && p.followUp != null && p.followUp <= hariIni }
        tambah(followUp, "Follow-up prospek", "Calon customer yang dijadwalkan dihubungi hari ini / terlewat", "prospek")
        hasil
    }

    /**
     * Umur piutang: hanya pesanan yang sudah dikirim (Odoo: piutang lahir saat barang keluar). Jatuh tempo = dueDate
     * pesanan, atau tanggal kirim untuk pesanan tunai/COD. Urut dari yang paling lama telat.
     */
    suspend fun umurPiutang(hariIni: String = Formatters.getCurrentDateStr()): List<PiutangCustomer> = withContext(Dispatchers.IO) {
        val hari = java.time.LocalDate.parse(normalTanggal(hariIni))
        val dibayar = paymentDao.getAllPayments().groupBy { it.invoiceId }.mapValues { e -> e.value.sumOf { it.jumlah } }
        invoiceDao.getAllInvoices()
            .filter { it.statusApproval == "Disetujui" && it.tanggalKirim != null && !it.statusPesanan.equals("Batal", ignoreCase = true) }
            .mapNotNull { inv -> (inv.totalAkhir - (dibayar[inv.id] ?: 0.0)).takeIf { it > 0.5 }?.let { inv to it } }
            .groupBy { it.first.customerId }
            .map { (customerId, daftar) ->
                var belum = 0.0; var t30 = 0.0; var t60 = 0.0; var lebih = 0.0; var terlama = 0
                for ((inv, sisa) in daftar) {
                    val jatuhTempo = inv.dueDate?.let { java.time.Instant.ofEpochMilli(it).atZone(java.time.ZoneId.systemDefault()).toLocalDate() }
                        ?: java.time.LocalDate.parse(normalTanggal(inv.tanggalKirim!!))
                    val telat = java.time.temporal.ChronoUnit.DAYS.between(jatuhTempo, hari).toInt()
                    terlama = maxOf(terlama, telat)
                    when {
                        telat <= 0 -> belum += sisa
                        telat <= 30 -> t30 += sisa
                        telat <= 60 -> t60 += sisa
                        else -> lebih += sisa
                    }
                }
                val c = customerDao.getCustomerById(customerId)
                PiutangCustomer(
                    customerId = customerId,
                    nama = c?.namaBisnis?.takeIf { it.isNotBlank() } ?: c?.namaCustomer ?: customerId,
                    phone = c?.phone,
                    belumJatuhTempo = belum, telat1sd30 = t30, telat31sd60 = t60, telatLebih60 = lebih,
                    hariTerlamaTelat = terlama,
                    tagihan = daftar.map { (inv, sisa) -> Triple(inv.nomorInvoice, inv.tanggal, sisa) }
                )
            }
            .sortedWith(compareByDescending<PiutangCustomer> { it.hariTerlamaTelat }.thenByDescending { it.total })
    }

    suspend fun ringkasanJatuhTempo(
        hariIni: String = Formatters.getCurrentDateStr(),
        nowMillis: Long = System.currentTimeMillis()
    ): JatuhTempoRingkas = withContext(Dispatchers.IO) {
        val batasUtang = addDays(hariIni, 2)
        suspend fun sisa(hp: HutangPiutangEntity) = hp.nominal - cashflowTransactionDao.getPaidForHutangPiutang(hp.id)
        val utang = hutangPiutangDao.getActiveHutang()
            .filter { val jt = it.jatuhTempo; !jt.isNullOrBlank() && jt <= batasUtang }
            .map { sisa(it) }.filter { it > 0.5 }
        val piutangManual = hutangPiutangDao.getActivePiutang()
            .filter { val jt = it.jatuhTempo; !jt.isNullOrBlank() && jt < hariIni }
            .map { sisa(it) }.filter { it > 0.5 }
        val piutangPesanan = invoiceDao.getAllInvoices()
            .filter {
                it.statusApproval == "Disetujui" && !it.statusPesanan.equals("Batal", ignoreCase = true) &&
                    (it.dueDate ?: Long.MAX_VALUE) < nowMillis && it.remainingAmount > 0.5
            }
            .map { it.remainingAmount }
        val piutang = piutangManual + piutangPesanan
        JatuhTempoRingkas(utang.size, utang.sum(), piutang.size, piutang.sum())
    }

    /** Tanggal "yyyy-MM-dd" + n hari; format lain dikembalikan apa adanya. */
    private fun addDays(tanggal: String, days: Int): String = try {
        val fmt = SimpleDateFormat("yyyy-MM-dd", Locale.US)
        val cal = Calendar.getInstance().apply { time = fmt.parse(tanggal.take(10))!! ; add(Calendar.DAY_OF_YEAR, days) }
        fmt.format(cal.time)
    } catch (e: Exception) {
        tanggal
    }

    fun getHutangPiutangPaidFlow(): Flow<List<com.gudangku.admin.data.local.dao.HutangPiutangPaid>> =
        cashflowTransactionDao.getHutangPiutangPaidFlow()

    /**
     * Bayar utang / terima piutang manual (boleh dicicil). Selalu mencatat kas:
     * HUTANG -> kas KELUAR, PIUTANG -> kas MASUK. Status Lunas mengikuti sisa.
     */
    suspend fun recordHutangPiutangPayment(
        id: String,
        jumlah: Double,
        tanggal: String,
        metode: String,
        sumberDana: String?,
        catatan: String? = null,
        buktiPath: String? = null
    ) = withContext(Dispatchers.IO) {
        var savedCashflow: CashflowTransactionEntity? = null
        var savedItem: HutangPiutangEntity? = null
        db.withTransaction {
            val item = hutangPiutangDao.getHutangPiutangById(id)
                ?: throw IllegalArgumentException("Catatan utang/piutang tidak ditemukan")
            val sisa = item.nominal - cashflowTransactionDao.getPaidForHutangPiutang(id)
            require(jumlah > 0.0) { "Nominal pembayaran harus lebih dari 0" }
            require(jumlah <= sisa + 0.5) {
                "Pembayaran ${Formatters.formatRupiah(jumlah)} melebihi sisa ${Formatters.formatRupiah(sisa)}"
            }
            val isHutang = item.tipe == "HUTANG"
            val cashflow = CashflowTransactionEntity(
                id = "CSH-${System.currentTimeMillis()}-${(100..999).random()}",
                tanggal = tanggal,
                nominal = jumlah,
                kategori = if (isHutang) "Pembayaran Supplier" else "Pelunasan Piutang",
                tipe = if (isHutang) "KELUAR" else "MASUK",
                metodePembayaran = metode,
                sumberDana = sumberDana,
                keterangan = (if (isHutang) "Bayar utang ke " else "Terima piutang dari ") + item.pihak +
                    (catatan?.takeIf { it.isNotBlank() }?.let { " ($it)" } ?: ""),
                statusApproval = "Disetujui",
                referensiTransaksi = item.keterangan.take(120),
                hutangPiutangId = id,
                buktiPath = buktiPath
            )
            cashflowTransactionDao.insertTransaction(cashflow)
            savedCashflow = cashflow

            val newStatus = if (sisa - jumlah <= 0.5) "Lunas" else "Belum Lunas"
            val updated = item.copy(status = newStatus)
            hutangPiutangDao.updateHutangPiutang(updated)
            savedItem = updated

            logActivity(
                tipe = "CASHFLOW",
                judul = if (isHutang) "Pembayaran Utang" else "Penerimaan Piutang",
                deskripsi = "${item.pihak}: ${Formatters.formatRupiah(jumlah)} via $metode • Sisa ${Formatters.formatRupiah((sisa - jumlah).coerceAtLeast(0.0))}",
                refId = id
            )
        }
        try {
            savedCashflow?.let { com.gudangku.admin.sync.FirestoreSyncManager.syncCashflowTransaction(it) }
            savedItem?.let { com.gudangku.admin.sync.FirestoreSyncManager.syncHutangPiutang(it) }
        } catch (e: Exception) {
            // Abaikan kesalahan koneksi offline
        }
    }

    /** Hanya untuk membuka kembali catatan tanpa pembayaran; pelunasan wajib lewat recordHutangPiutangPayment. */
    suspend fun setHutangPiutangLunas(id: String, isLunas: Boolean) = withContext(Dispatchers.IO) {
        val item = hutangPiutangDao.getHutangPiutangById(id) ?: return@withContext
        if (isLunas) {
            throw IllegalStateException("Catat pembayarannya agar kas ikut tercatat, jangan hanya ditandai lunas.")
        }
        if (cashflowTransactionDao.getPaidForHutangPiutang(id) > 0.0) {
            throw IllegalStateException("Sudah ada pembayaran tercatat. Hapus transaksi pembayarannya di Kas & Bank untuk membukanya kembali.")
        }
        val updated = item.copy(status = "Belum Lunas")
        hutangPiutangDao.updateHutangPiutang(updated)
        com.gudangku.admin.sync.FirestoreSyncManager.syncHutangPiutang(updated)
        logActivity(
            tipe = "CASHFLOW",
            judul = "${item.tipe} ${if (isLunas) "Dilunasi" else "Dibatalkan Lunas"}",
            deskripsi = "${item.pihak} - ${Formatters.formatRupiah(item.nominal)}",
            refId = id
        )
    }

    suspend fun deleteHutangPiutang(id: String) = withContext(Dispatchers.IO) {
        if (cashflowTransactionDao.getPaidForHutangPiutang(id) > 0.0) {
            throw IllegalStateException("Catatan ini sudah punya pembayaran di Kas & Bank, jadi tidak bisa dihapus.")
        }
        val item = hutangPiutangDao.getHutangPiutangById(id)
        hutangPiutangDao.deleteHutangPiutangById(id)
        com.gudangku.admin.sync.FirestoreSyncManager.deleteHutangPiutangFromCloud(id)
        logActivity(
            tipe = "CASHFLOW",
            judul = "Hutang/Piutang Dihapus",
            deskripsi = "${item?.pihak ?: "N/A"} - ${Formatters.formatRupiah(item?.nominal ?: 0.0)}",
            refId = id
        )
    }

    // ----------------------------------------------------
    // 7. PRODUCTION SCHEDULE (JADWAL PRODUKSI)
    // ----------------------------------------------------
    fun getAllProductionTasksFlow(): Flow<List<ProductionTaskEntity>> = productionTaskDao.getAllTasksFlow()
    fun getActiveProductionTasksFlow(): Flow<List<ProductionTaskEntity>> = productionTaskDao.getActiveTasksFlow()
    suspend fun getActiveProductionTasks(): List<ProductionTaskEntity> = productionTaskDao.getActiveTasks()
    suspend fun getProductionTaskById(id: String): ProductionTaskEntity? = productionTaskDao.getTaskById(id)

    suspend fun saveProductionTask(task: ProductionTaskEntity) = withContext(Dispatchers.IO) {
        productionTaskDao.insertTask(task)
        com.gudangku.admin.sync.FirestoreSyncManager.syncProductionTask(task)
        logActivity(
            tipe = "PRODUCTION",
            judul = "Task Produksi Disimpan: ${task.nomorTask}",
            deskripsi = "${task.namaBarang} - ${task.qtyTarget} PCS [Urgensi: ${task.urgency}]",
            refId = task.id
        )
    }

    suspend fun startProductionTask(
        taskId: String,
        operator: String
    ) = withContext(Dispatchers.IO) {
        val task = productionTaskDao.getTaskById(taskId) ?: return@withContext
        val now = System.currentTimeMillis()
        val assignedOp = operator.ifBlank { task.operator ?: "Operator" }
        val updated = task.copy(
            status = "Proses",
            operator = assignedOp,
            mulaiTimestamp = task.mulaiTimestamp ?: now
        )
        productionTaskDao.updateTask(updated)
        com.gudangku.admin.sync.FirestoreSyncManager.syncProductionTask(updated)
        logActivity(
            tipe = "PRODUCTION",
            judul = "Mulai Pengerjaan: ${task.nomorTask}",
            deskripsi = "Operator $assignedOp mulai mengerjakan ${task.namaBarang} (${Formatters.formatNumber(task.qtyTarget)} PCS)",
            refId = taskId
        )
        syncInvoiceStatusToDiproses(taskId, task.nomorTask)
    }

    suspend fun updateProductionTaskStatus(
        taskId: String,
        status: String,
        alasanKendala: String? = null,
        buktiFotoSelesai: String? = null,
        qtyReject: Int = 0,
        hasilQc: String? = null,
        alasanTelat: String? = null,
        alasanReject: String? = null,
        qtyLebih: Int = 0
    ) = withContext(Dispatchers.IO) {
        val task = productionTaskDao.getTaskById(taskId) ?: return@withContext
        val baruSelesai = status.equals("Selesai", ignoreCase = true) && !task.status.equals("Selesai", ignoreCase = true)
        val catatReject = qtyReject > 0 && baruSelesai
        val lebih = if (baruSelesai) qtyLebih.coerceAtLeast(0) else 0
        val tambahan = if (baruSelesai) listOfNotNull(
            if (catatReject) "Reject $qtyReject pcs" + (alasanReject?.let { " ($it)" } ?: "") else null,
            if (lebih > 0) "Lebih $lebih pcs disimpan" else null,
            hasilQc
        ) else emptyList()
        val wasDone = task.status.equals("Selesai", ignoreCase = true)
        val nowDone = status.equals("Selesai", ignoreCase = true)
        // dibuka lagi: hanya cup lebih yang belum dipakai pesanan lain yang kembali ke stok polos
        val lebihKembali = if (wasDone && !nowDone && task.qtyLebih > 0) {
            customerUntukTask(task.id)?.let { c -> sisaSablonCustomer(c.id).firstOrNull { it.kodeBarang == task.kodeBarang }?.qty ?: 0 }
                ?.coerceAtMost(task.qtyLebih) ?: task.qtyLebih
        } else 0
        val updated = task.copy(
            catatan = if (tambahan.isEmpty()) task.catatan else (listOfNotNull(task.catatan) + tambahan).joinToString(" • "),
            status = status,
            alasanKendala = if (status.equals("Terkendala", ignoreCase = true)) (alasanKendala ?: task.alasanKendala) else null,
            mulaiTimestamp = if (status.equals("Proses", ignoreCase = true)) (task.mulaiTimestamp ?: System.currentTimeMillis()) else task.mulaiTimestamp,
            selesaiTimestamp = if (status == "Selesai") System.currentTimeMillis() else null,
            buktiFotoSelesai = if (status == "Selesai") (buktiFotoSelesai ?: task.buktiFotoSelesai) else task.buktiFotoSelesai,
            alasanTelat = if (nowDone) (alasanTelat ?: task.alasanTelat) else null,
            qtyReject = task.qtyReject + if (catatReject) qtyReject else 0,
            alasanReject = if (catatReject) alasanReject else task.alasanReject,
            qtyLebih = if (wasDone && !nowDone) 0 else task.qtyLebih + lebih
        )
        db.withTransaction {
            productionTaskDao.updateTask(updated)
            // Hanya task Make-to-Order yang menghasilkan barang jadi; task sablon biasa tidak mengubah stok
            if (task.isAutoMTO && wasDone != nowDone) {
                applyMtoProductionStock(task, produced = nowDone)
            }
            if (catatReject) recordProductionReject(task, qtyReject, alasanReject)
            if (lebih > 0) catatSablonLebih(task, lebih)
            if (wasDone != nowDone) {
                // cup lebih ikut dicetak: masuk upah sablon & pemakaian bahan
                val ikutCetak = (if (catatReject) qtyReject else 0) + lebih
                if (nowDone) catatJasaSablon(task, ikutCetak) else hapusJasaSablon(task)
                if (nowDone) konsumsiBahanProduksi(task, ikutCetak) else kembalikanBahanProduksi(task)
                if (lebihKembali > 0) batalkanSablonLebih(task, lebihKembali)
            }
        }
        if (wasDone != nowDone) bahanResepUntuk(task).forEach { syncProductByKodeSafely(it.kode) }
        if ((task.isAutoMTO && wasDone != nowDone) || catatReject || lebih > 0 || (wasDone && task.qtyLebih > 0)) syncProductByKodeSafely(task.kodeBarang)
        if (wasDone != nowDone) {
            try {
                val hp = hutangPiutangDao.getHutangPiutangById(idJasaSablon(task.id))
                if (hp != null) com.gudangku.admin.sync.FirestoreSyncManager.syncHutangPiutang(hp)
                else com.gudangku.admin.sync.FirestoreSyncManager.deleteHutangPiutangFromCloud(idJasaSablon(task.id))
            } catch (_: Exception) {}
        }
        com.gudangku.admin.sync.FirestoreSyncManager.syncProductionTask(updated)
        logActivity(
            tipe = "PRODUCTION",
            judul = "Status Produksi: $status",
            deskripsi = "Task ${task.nomorTask} diubah menjadi $status" +
                    if (!alasanKendala.isNullOrBlank()) " ($alasanKendala)" else if (!buktiFotoSelesai.isNullOrBlank()) " [Bukti foto selesai terlampir]" else "",
            refId = taskId
        )
        if (status.equals("Proses", ignoreCase = true)) {
            syncInvoiceStatusToDiproses(taskId, task.nomorTask)
        } else if (status.equals("Selesai", ignoreCase = true)) {
            syncInvoiceStatusToSiapKirimIfAllDone(taskId, task.nomorTask)
        }
    }

    private fun idFeeMarketing(invoiceId: String) = "HTG-FEE-$invoiceId"

    /**
     * Invoice lunas & disetujui -> utang fee ke marketing pesanan ini: harga jual (subtotal sebelum diskon) x % tabel fee.
     * Satu fee per invoice; aman dipanggil berulang.
     */
    private suspend fun catatFeeMarketing(invoiceId: String) {
        val inv = invoiceDao.getInvoiceById(invoiceId) ?: return
        val marketing = inv.marketing?.takeIf { it.isNotBlank() } ?: return
        if (inv.statusApproval != "Disetujui" || inv.remainingAmount > 0.5 || inv.statusPesanan.equals("Batal", ignoreCase = true)) return
        if (hutangPiutangDao.getHutangPiutangById(idFeeMarketing(invoiceId)) != null) return
        val persen = Formatters.feeMarketingPersen(inv.subtotal)
        hutangPiutangDao.insertHutangPiutang(
            HutangPiutangEntity(
                id = idFeeMarketing(invoiceId),
                tipe = "HUTANG",
                pihak = marketing,
                keterangan = "Fee marketing ${inv.nomorInvoice} • ${persen.toInt()}% x ${Formatters.formatRupiah(inv.subtotal)}",
                nominal = inv.subtotal * persen / 100.0,
                tanggal = Formatters.getCurrentDateStr()
            )
        )
    }

    /** Komponen bahan (BoM) untuk task ini: resep customer pesanannya, kalau tidak ada resep standar barang. */
    private suspend fun bahanResepUntuk(task: ProductionTaskEntity): List<com.gudangku.admin.utils.BomPillarHelper.BahanResep> {
        val customerId = productionTaskDao.getInvoicesForTask(task.id).firstOrNull()?.let { invoiceDao.getInvoiceById(it)?.customerId }
        val catatan = customerId?.let { hppCustomerDao.get(it, task.kodeBarang)?.catatan }
            ?: productBomDao.getBomByProduct(task.kodeBarang)?.catatan
        return com.gudangku.admin.utils.BomPillarHelper.parseBahan(catatan)
    }

    private fun refPemakaian(task: ProductionTaskEntity) = "Pemakaian produksi ${task.nomorTask}"

    /**
     * Odoo: produksi selesai -> komponen BoM terpakai. Stok bahan (cat, lis) dipotong FIFO sebanyak per pcs x (qty + reject),
     * dibulatkan ke satuan stok; dijurnal ke HPP dan ditandai ke pesanannya. Selisih nyata dikoreksi lewat opname.
     */
    private suspend fun konsumsiBahanProduksi(task: ProductionTaskEntity, qtyReject: Int) {
        val pcs = task.qtyTarget + qtyReject
        for (b in bahanResepUntuk(task)) {
            val prod = productDao.getProductByKode(b.kode) ?: continue
            val qty = Math.round(b.perPcs * pcs).toInt().coerceAtLeast(1)
            val sisa = prod.stockQty - qty
            productDao.updateStock(b.kode, sisa)
            val modal = consumeStockFifo(b.kode, qty).takeIf { it > 0.0 } ?: prod.hargaBeli
            stockMovementDao.insertMovement(
                StockMovementEntity(
                    tanggal = Formatters.getCurrentDateTimeStr(), kodeBarang = b.kode, tipe = "KELUAR", qty = qty,
                    referensi = refPemakaian(task), saldoSetelah = sisa,
                    catatan = "${Formatters.formatNumber(pcs)} pcs x ${b.perPcs} ${prod.unit}/pcs (${task.namaBarang})",
                    kategoriKeluarManual = KELUAR_PEMAKAIAN_PRODUKSI, hargaSatuan = modal
                )
            )
        }
    }

    /** Task dibuka lagi: bahan yang tadi dipotong kembali ke stok dengan modal yang sama (jurnal HPP terbalik). */
    private suspend fun kembalikanBahanProduksi(task: ProductionTaskEntity) {
        val dipakai = stockMovementDao.getAllMovements().filter { it.tipe == "KELUAR" && it.referensi == refPemakaian(task) }
        val sudahKembali = stockMovementDao.getAllMovements().filter { it.tipe == "RETUR_MASUK" && it.referensi == "Batal ${refPemakaian(task)}" }
            .groupBy { it.kodeBarang }.mapValues { e -> e.value.sumOf { it.qty } }
        for ((kode, daftar) in dipakai.groupBy { it.kodeBarang }) {
            val qty = daftar.sumOf { it.qty } - (sudahKembali[kode] ?: 0)
            if (qty <= 0) continue
            val prod = productDao.getProductByKode(kode) ?: continue
            val modal = daftar.sumOf { it.qty * it.hargaSatuan } / daftar.sumOf { it.qty }
            productDao.updateStock(kode, prod.stockQty + qty)
            recordIncomingStockBatch(kode, qty, modal, "BATAL ${task.nomorTask}")
            stockMovementDao.insertMovement(
                StockMovementEntity(
                    tanggal = Formatters.getCurrentDateTimeStr(), kodeBarang = kode, tipe = "RETUR_MASUK", qty = qty,
                    referensi = "Batal ${refPemakaian(task)}", saldoSetelah = prod.stockQty + qty,
                    catatan = "Task produksi dibuka lagi", hargaSatuan = modal
                )
            )
        }
    }

    private fun idJasaSablon(taskId: String) = "HTG-SABLON-$taskId"

    /** Produksi selesai -> utang jasa sablon ke mitra: (qty + reject, ikut dicetak) x tarif per pcs. Satu utang per task. */
    private suspend fun catatJasaSablon(task: ProductionTaskEntity, qtyReject: Int) {
        // shortcut: satu mitra sablon (kontak pertama yang punya tarif); pilih mitra per task kalau nanti lebih dari satu
        val mitra = supplierDao.getAllSuppliers().firstOrNull { it.tarifSablonPerPcs > 0 } ?: return
        if (hutangPiutangDao.getHutangPiutangById(idJasaSablon(task.id)) != null) return
        val qty = task.qtyTarget + qtyReject
        val today = Formatters.getCurrentDateStr()
        hutangPiutangDao.insertHutangPiutang(
            HutangPiutangEntity(
                id = idJasaSablon(task.id),
                tipe = "HUTANG",
                pihak = mitra.nama,
                keterangan = "Jasa sablon ${task.nomorTask} • ${task.namaBarang} ${Formatters.formatNumber(qty)} pcs x ${Formatters.formatRupiah(mitra.tarifSablonPerPcs)}",
                nominal = qty * mitra.tarifSablonPerPcs,
                tanggal = today,
                jatuhTempo = addDays(today, mitra.terminHari)
            )
        )
    }

    /** Task dibuka lagi: utang jasa sablonnya dibatalkan selama belum dibayar. */
    private suspend fun hapusJasaSablon(task: ProductionTaskEntity) {
        val id = idJasaSablon(task.id)
        if (hutangPiutangDao.getHutangPiutangById(id) != null && cashflowTransactionDao.getPaidForHutangPiutang(id) <= 0.0) {
            hutangPiutangDao.deleteHutangPiutangById(id)
        }
    }

    /** Ongkir kirim satu pesanan: kas keluar kategori Ongkir Pengiriman, ditautkan ke nomor invoice (untuk laba per pesanan). */
    suspend fun catatOngkirPesanan(invoiceId: String, nominal: Double, rekening: String) = withContext(Dispatchers.IO) {
        require(nominal > 0.0) { "Ongkir harus lebih dari 0" }
        val inv = invoiceDao.getInvoiceById(invoiceId) ?: throw IllegalArgumentException("Pesanan tidak ditemukan")
        val tunai = rekening.contains("Tunai", ignoreCase = true)
        recordManualCashflow(
            CashflowTransactionEntity(
                id = "CSH-ONGKIR-${System.currentTimeMillis()}-${(100..999).random()}",
                tanggal = Formatters.getCurrentDateStr(),
                nominal = nominal,
                kategori = KATEGORI_ONGKIR_KIRIM,
                tipe = "KELUAR",
                metodePembayaran = if (tunai) "Kas Tunai" else "Transfer Bank",
                sumberDana = rekening,
                keterangan = "Ongkir kirim ${inv.nomorInvoice}",
                referensiTransaksi = inv.nomorInvoice
            )
        )
    }

    suspend fun totalOngkirPesanan(invoiceId: String): Double = withContext(Dispatchers.IO) {
        val inv = invoiceDao.getInvoiceById(invoiceId) ?: return@withContext 0.0
        cashflowTransactionDao.sumKeluarByKategoriRef(KATEGORI_ONGKIR_KIRIM, inv.nomorInvoice)
    }

    /** Cup salah cetak (reject): cup polos pengganti keluar dari stok (FIFO) dan nilainya jadi kerugian, ala Odoo Scrap. */
    private suspend fun recordProductionReject(task: ProductionTaskEntity, qty: Int, alasan: String? = null) {
        val prod = productDao.getProductByKode(task.kodeBarang) ?: return
        val newStock = prod.stockQty - qty
        productDao.updateStock(task.kodeBarang, newStock)
        val modal = consumeStockFifo(task.kodeBarang, qty)
        stockMovementDao.insertMovement(
            StockMovementEntity(
                tanggal = Formatters.getCurrentDateTimeStr(),
                kodeBarang = task.kodeBarang,
                tipe = "REJECT",
                qty = qty,
                referensi = "Reject Produksi ${task.nomorTask}",
                saldoSetelah = newStock,
                catatan = "${alasan ?: "Salah cetak"}, tidak bisa dijual (kerugian ${Formatters.formatRupiah(qty * modal)})",
                hargaSatuan = modal
            )
        )
    }

    /** Tambah (produced=true) atau tarik kembali (false) stok sebesar total defisit yang ditutup task MTO. */
    private suspend fun applyMtoProductionStock(task: ProductionTaskEntity, produced: Boolean) {
        val qty = productionTaskDao.getTaskInvoiceRefs(task.id).sumOf { it.qtyDefisit }
        if (qty <= 0) return
        val prod = productDao.getProductByKode(task.kodeBarang) ?: return
        val newStock = if (produced) prod.stockQty + qty else prod.stockQty - qty
        productDao.updateStock(task.kodeBarang, newStock)
        if (produced) {
            recordIncomingStockBatch(task.kodeBarang, qty, prod.hargaBeli, "PRODUKSI ${task.nomorTask}")
        } else {
            consumeStockFifo(task.kodeBarang, qty)
        }
        stockMovementDao.insertMovement(
            StockMovementEntity(
                tanggal = Formatters.getCurrentDateTimeStr(),
                kodeBarang = task.kodeBarang,
                tipe = if (produced) "PRODUKSI" else "PRODUKSI_BATAL",
                qty = qty,
                referensi = "Produksi ${task.nomorTask}",
                saldoSetelah = newStock,
                catatan = if (produced) "Hasil produksi Make-to-Order masuk gudang" else "Task produksi dibuka kembali, hasil produksi ditarik",
                hargaSatuan = prod.hargaBeli
            )
        )
    }

    private suspend fun syncInvoiceStatusToSiapKirimIfAllDone(taskId: String, nomorTask: String) {
        var invIds = productionTaskDao.getInvoicesForTask(taskId)
        if (invIds.isEmpty()) {
            val task = productionTaskDao.getTaskById(taskId)
            val regex = Regex("INV-\\d+[-\\d]*")
            val match = task?.catatan?.let { regex.find(it)?.value }
            if (match != null) {
                val found = invoiceDao.getInvoiceByNomor(match)
                    ?: invoiceDao.getAllInvoices().firstOrNull { it.nomorInvoice.contains(match, ignoreCase = true) }
                if (found != null) {
                    invIds = listOf(found.id)
                }
            }
        }

        for (invId in invIds) {
            val invoice = invoiceDao.getInvoiceById(invId) ?: continue
            val currentStatus = invoice.statusPesanan
            if (currentStatus.equals("Dikirim", ignoreCase = true) ||
                currentStatus.equals("Selesai", ignoreCase = true) ||
                currentStatus.equals("Dibatalkan", ignoreCase = true) ||
                currentStatus.equals("Batal", ignoreCase = true)
            ) {
                continue
            }

            val taskIds = productionTaskDao.getTasksForInvoice(invId)
            val tasks = taskIds.mapNotNull { productionTaskDao.getTaskById(it) }
            val allDone = tasks.isNotEmpty() && tasks.all { it.status.equals("Selesai", ignoreCase = true) }

            if (allDone && !currentStatus.equals("Siap Kirim", ignoreCase = true)) {
                val updatedInv = invoice.copy(statusPesanan = "Siap Kirim")
                invoiceDao.updateInvoice(updatedInv)
                com.gudangku.admin.sync.FirestoreSyncManager.syncInvoice(updatedInv)
                logActivity(
                    tipe = "INVOICE",
                    judul = "Invoice Siap Kirim",
                    deskripsi = "Seluruh pengerjaan produksi untuk invoice ${invoice.nomorInvoice} telah SELESAI. Status pesanan diubah menjadi 'Siap Kirim'.",
                    refId = invoice.id
                )
            }
        }
    }

    private suspend fun syncInvoiceStatusToDiproses(taskId: String, nomorTask: String) {
        var invIds = productionTaskDao.getInvoicesForTask(taskId)
        if (invIds.isEmpty()) {
            val task = productionTaskDao.getTaskById(taskId)
            // Cek berbagai pola nomor invoice: INV-..., INV/..., atau angka referensi
            val regex = Regex("INV[-/][A-Za-z0-9/_-]+")
            val match = task?.catatan?.let { regex.find(it)?.value }
            if (match != null) {
                val found = invoiceDao.getInvoiceByNomor(match)
                    ?: invoiceDao.getAllInvoices().firstOrNull { it.nomorInvoice.contains(match, ignoreCase = true) }
                if (found != null) {
                    invIds = listOf(found.id)
                }
            } else {
                // Fallback: periksa apakah ada invoice yang catatannya atau nomornya merujuk nomor task
                val foundByTask = invoiceDao.getAllInvoices().firstOrNull { 
                    it.nomorInvoice.contains(nomorTask, ignoreCase = true) || 
                    (task?.catatan?.contains(it.nomorInvoice, ignoreCase = true) == true)
                }
                if (foundByTask != null) {
                    invIds = listOf(foundByTask.id)
                }
            }
        }

        for (invId in invIds) {
            val invoice = invoiceDao.getInvoiceById(invId) ?: continue
            val currentStatus = invoice.statusPesanan
            if (!currentStatus.equals("Diproses", ignoreCase = true) &&
                !currentStatus.equals("Dikirim", ignoreCase = true) &&
                !currentStatus.equals("Selesai", ignoreCase = true) &&
                !currentStatus.equals("Dibatalkan", ignoreCase = true) &&
                !currentStatus.equals("Batal", ignoreCase = true)
            ) {
                val updatedInv = invoice.copy(statusPesanan = "Diproses")
                invoiceDao.updateInvoice(updatedInv)
                com.gudangku.admin.sync.FirestoreSyncManager.syncInvoice(updatedInv)
                logActivity(
                    tipe = "INVOICE",
                    judul = "Status Invoice Diperbarui",
                    deskripsi = "Invoice ${invoice.nomorInvoice} otomatis diubah statusnya menjadi 'Diproses' karena pengerjaan task produksi ($nomorTask) telah dimulai.",
                    refId = invoice.id
                )
            }
        }
    }

    suspend fun updateProductionTaskUrgency(taskId: String, urgency: String) = withContext(Dispatchers.IO) {
        val task = productionTaskDao.getTaskById(taskId) ?: return@withContext
        val updated = task.copy(urgency = urgency)
        productionTaskDao.updateTask(updated)
        com.gudangku.admin.sync.FirestoreSyncManager.syncProductionTask(updated)
        logActivity(
            tipe = "PRODUCTION",
            judul = "Urgensi Produksi: $urgency",
            deskripsi = "Task ${task.nomorTask} diubah urgensinya menjadi $urgency",
            refId = taskId
        )
    }

    suspend fun deleteProductionTask(taskId: String) = withContext(Dispatchers.IO) {
        val task = productionTaskDao.getTaskById(taskId) ?: return@withContext
        productionTaskDao.deleteTask(task)
        com.gudangku.admin.sync.FirestoreSyncManager.deleteProductionTaskFromCloud(taskId)
        logActivity(
            tipe = "PRODUCTION",
            judul = "Hapus Antrean Produksi",
            deskripsi = "Task ${task.nomorTask} dihapus dari antrean produksi",
            refId = taskId
        )
    }

    // ---- Kapasitas produksi dalam jam (v3.6.0, ala Odoo work center + kalender kerja) ----

    fun aturanJadwal(p: CompanyProfileEntity?): JadwalProduksi.Aturan {
        val profil = p ?: CompanyProfileEntity()
        return JadwalProduksi.Aturan(
            jamKerjaPerHari = profil.jamKerjaPerHari,
            jamKhusus = JadwalProduksi.bacaJamKhusus(profil.jamKerjaKhusus),
            jamScreenBaru = profil.jamScreenBaru,
            jamScreenAda = profil.jamScreenAda,
            pcsPerJamCup = profil.pcsPerJamCup,
            pcsPerJamBowl = profil.pcsPerJamBowl
        )
    }

    // shortcut: task yang sedang Proses dihitung penuh, belum dikurangi jam yang sudah dikerjakan
    fun jamTask(task: ProductionTaskEntity, a: JadwalProduksi.Aturan): Double =
        JadwalProduksi.jamTask(task.qtyTarget, task.logoBaru, JadwalProduksi.kecepatan(task.namaBarang, a), a)

    /** Urutan antrean ala Odoo: yang sedang dikerjakan dulu, lalu urgensi, deadline terdekat, urutan manual. */
    fun urutkanAntrean(tasks: List<ProductionTaskEntity>): List<ProductionTaskEntity> =
        tasks.filter { !it.status.equals("Selesai", ignoreCase = true) }
            .sortedWith(
                compareByDescending<ProductionTaskEntity> { it.status.equals("Proses", ignoreCase = true) }
                    .thenByDescending { bobotUrgensi(it.urgency) }
                    .thenBy { tanggalLokal(it.deadlineTanggal) ?: java.time.LocalDate.MAX }
                    .thenBy { it.orderIndex }
                    .thenBy { it.createdAt }
            )

    data class JadwalTask(val task: ProductionTaskEntity, val jam: Double, val rencana: JadwalProduksi.Rencana)
    data class HasilJadwal(val tugas: List<JadwalTask>, val beban: Map<java.time.LocalDate, Double>, val aturan: JadwalProduksi.Aturan) {
        fun untuk(taskId: String) = tugas.firstOrNull { it.task.id == taskId }
        fun kapasitas(tgl: java.time.LocalDate) = JadwalProduksi.kapasitas(tgl, aturan)
    }

    /** Jadwal maju mulai [dari] untuk semua task yang belum selesai. Murni (tanpa DB), dipakai juga oleh layar. */
    fun susunJadwal(tasks: List<ProductionTaskEntity>, profil: CompanyProfileEntity?, dari: java.time.LocalDate = java.time.LocalDate.now()): HasilJadwal {
        val a = aturanJadwal(profil)
        val antrean = urutkanAntrean(tasks)
        val jam = antrean.associate { it.id to jamTask(it, a) }
        val h = JadwalProduksi.susun(antrean.map { JadwalProduksi.Item(it.id, jam.getValue(it.id), tanggalLokal(it.deadlineTanggal)) }, dari, a)
        return HasilJadwal(antrean.map { JadwalTask(it, jam.getValue(it.id), h.untuk(it.id)!!) }, h.beban, a)
    }

    data class CekJadwal(
        val selesai: java.time.LocalDate?, // null = tidak muat setahun ke depan
        val telat: Boolean,
        val jamKurang: Double, // jam pesanan ini yang jatuh sesudah deadline
        val jamPesanan: Double,
        val terdampak: List<ProductionTaskEntity> // order lain yang jadi telat karena pesanan ini
    )

    /**
     * Odoo "tanggal perkiraan" di penawaran: kalau pesanan ini masuk antrean, kapan produksinya selesai,
     * berapa jam yang lewat deadline, dan order mana yang jadi telat. [barang] = nama barang ke qty (tanpa tutup).
     */
    suspend fun cekJadwalPesanan(
        barang: List<Pair<String, Int>>,
        customerId: String?,
        deadline: String?,
        urgency: String = "Sedang",
        dari: java.time.LocalDate = java.time.LocalDate.now()
    ): CekJadwal = withContext(Dispatchers.IO) {
        val profil = companyProfileDao.getCompanyProfile()
        val ada = productionTaskDao.getAllTasks()
        val logoBaru = logoBaruBawaan(customerId)
        val baru = barang.filter { it.second > 0 }.mapIndexed { i, (nama, qty) ->
            ProductionTaskEntity(
                id = "CEK-$i", nomorTask = "", kodeBarang = "", namaBarang = nama, qtyTarget = qty,
                deadlineTanggal = deadline.orEmpty(), urgency = urgency, logoBaru = logoBaru, createdAt = Long.MAX_VALUE
            )
        }
        val sebelum = susunJadwal(ada, profil, dari)
        val sesudah = susunJadwal(ada + baru, profil, dari)
        val milikBaru = sesudah.tugas.filter { it.task.id.startsWith("CEK-") }
        val batas = tanggalLokal(deadline.orEmpty())
        CekJadwal(
            selesai = if (milikBaru.any { it.rencana.selesai == null }) null else milikBaru.mapNotNull { it.rencana.selesai }.maxOrNull(),
            telat = milikBaru.any { it.rencana.telat },
            jamKurang = if (batas == null) 0.0 else milikBaru.sumOf { t -> t.rencana.perHari.filterKeys { it > batas }.values.sum() + if (t.rencana.selesai == null) t.jam - t.rencana.perHari.values.sum() else 0.0 },
            jamPesanan = milikBaru.sumOf { it.jam },
            terdampak = jadiTelat(sebelum, sesudah)
        )
    }

    /** Order yang jadi telat kalau task ini dijadikan Urgent (untuk konfirmasi sebelum menggeser antrean). */
    suspend fun dampakUrgent(taskId: String, dari: java.time.LocalDate = java.time.LocalDate.now()): List<ProductionTaskEntity> = withContext(Dispatchers.IO) {
        val profil = companyProfileDao.getCompanyProfile()
        val ada = productionTaskDao.getAllTasks()
        val diubah = ada.map { if (it.id == taskId) it.copy(urgency = "Urgent") else it }
        jadiTelat(susunJadwal(ada, profil, dari), susunJadwal(diubah, profil, dari)).filter { it.id != taskId }
    }

    private fun jadiTelat(sebelum: HasilJadwal, sesudah: HasilJadwal): List<ProductionTaskEntity> =
        sesudah.tugas.filter { t -> !t.task.id.startsWith("CEK-") && t.rencana.telat && sebelum.untuk(t.task.id)?.rencana?.telat == false }.map { it.task }

    /** Screening bawaan: customer yang sudah pernah selesai produksi dianggap screen-nya ada (1 jam). Admin bisa ganti per task. */
    suspend fun logoBaruBawaan(customerId: String?): Boolean = withContext(Dispatchers.IO) {
        if (customerId.isNullOrBlank()) return@withContext true
        tasksCustomer(customerId).none { it.status.equals("Selesai", ignoreCase = true) }
    }

    private suspend fun tasksCustomer(customerId: String): List<ProductionTaskEntity> {
        val invIds = invoiceDao.getInvoicesByCustomerId(customerId).map { it.id }.toSet()
        val taskIds = productionTaskDao.getAllTaskInvoiceRefs().filter { it.invoiceId in invIds }.map { it.taskId }.toSet()
        return productionTaskDao.getAllTasks().filter { it.id in taskIds }
    }

    suspend fun aturLogoBaru(taskId: String, logoBaru: Boolean) = withContext(Dispatchers.IO) {
        val task = productionTaskDao.getTaskById(taskId) ?: return@withContext
        val updated = task.copy(logoBaru = logoBaru)
        productionTaskDao.updateTask(updated)
        com.gudangku.admin.sync.FirestoreSyncManager.syncProductionTask(updated)
    }

    /** Lembur / buka Sabtu-Minggu / libur untuk satu tanggal. [jam] null = kembali ke jam kerja bawaan. */
    suspend fun aturJamKerjaTanggal(tanggal: java.time.LocalDate, jam: Double?) = withContext(Dispatchers.IO) {
        val p = companyProfileDao.getCompanyProfile() ?: CompanyProfileEntity()
        val khusus = JadwalProduksi.bacaJamKhusus(p.jamKerjaKhusus).toMutableMap()
        if (jam == null) khusus.remove(tanggal) else khusus[tanggal] = jam.coerceIn(0.0, 24.0)
        // tanggal lewat lebih dari 60 hari dibuang supaya isian tidak terus membesar
        val batas = java.time.LocalDate.now().minusDays(60)
        saveCompanyProfile(p.copy(jamKerjaKhusus = JadwalProduksi.tulisJamKhusus(khusus.filterKeys { it >= batas }), updatedAt = System.currentTimeMillis()))
        logActivity("PRODUCTION", "Jam Kerja ${tanggal}", if (jam == null) "Kembali ke jam kerja bawaan" else "Diatur ${Formatters.formatNumber(jam)} jam", null)
    }

    data class KecepatanNyata(val bowl: Boolean, val pcsPerJam: Int, val sampel: Int)

    /**
     * Odoo "Computed duration": kecepatan printing nyata dari 10 task selesai terakhir per jenis (cup / bowl).
     * Hanya task yang mulai & selesai di hari yang sama; jam printing = durasi - screening. Minimal 3 sampel.
     */
    suspend fun kecepatanNyata(): List<KecepatanNyata> = withContext(Dispatchers.IO) {
        val a = aturanJadwal(companyProfileDao.getCompanyProfile())
        val zona = java.time.ZoneId.systemDefault()
        fun tgl(ms: Long) = java.time.Instant.ofEpochMilli(ms).atZone(zona).toLocalDate()
        val sampel = productionTaskDao.getAllTasks().filter {
            it.status.equals("Selesai", ignoreCase = true) && it.mulaiTimestamp != null && it.selesaiTimestamp != null &&
                tgl(it.mulaiTimestamp) == tgl(it.selesaiTimestamp)
        }.mapNotNull { t ->
            val jamCetak = (t.selesaiTimestamp!! - t.mulaiTimestamp!!) / 3_600_000.0 - (if (t.logoBaru) a.jamScreenBaru else a.jamScreenAda)
            if (jamCetak < 0.1) null else Triple(t, t.qtyTarget + t.qtyReject + t.qtyLebih, jamCetak)
        }.sortedByDescending { it.first.selesaiTimestamp }
        listOf(false, true).mapNotNull { bowl ->
            val pilih = sampel.filter { JadwalProduksi.isBowl(it.first.namaBarang) == bowl }.take(10)
            if (pilih.size < 3) null else KecepatanNyata(bowl, (pilih.sumOf { it.second } / pilih.sumOf { it.third }).toInt(), pilih.size)
        }
    }

    suspend fun simpanAturanProduksi(
        jamKerjaPerHari: Double, jamScreenBaru: Double, jamScreenAda: Double, pcsPerJamCup: Int, pcsPerJamBowl: Int,
        alasanTelat: List<String>, alasanReject: List<String>
    ) = withContext(Dispatchers.IO) {
        require(jamKerjaPerHari in 0.0..24.0 && pcsPerJamCup > 0 && pcsPerJamBowl > 0) { "Isian jam kerja / kecepatan tidak valid" }
        val p = companyProfileDao.getCompanyProfile() ?: CompanyProfileEntity()
        fun teks(daftar: List<String>, bawaan: List<String>) = daftar.map { it.trim() }.filter { it.isNotBlank() }.distinct()
            .takeIf { it != bawaan }?.joinToString("\n").orEmpty()
        saveCompanyProfile(
            p.copy(
                jamKerjaPerHari = jamKerjaPerHari, jamScreenBaru = jamScreenBaru, jamScreenAda = jamScreenAda,
                pcsPerJamCup = pcsPerJamCup, pcsPerJamBowl = pcsPerJamBowl,
                alasanTelat = teks(alasanTelat, ALASAN_TELAT_BAWAAN), alasanReject = teks(alasanReject, ALASAN_REJECT_BAWAAN),
                updatedAt = System.currentTimeMillis()
            )
        )
    }

    // ---- Sisa sablon berlebih (Odoo: kelebihan produksi masuk stok barang jadi) ----

    private fun refSablonLebih(task: ProductionTaskEntity) = "Sablon lebih ${task.nomorTask}"

    /** Cup polos yang ikut tersablon lebih keluar dari stok polos. Nilainya tetap persediaan (tidak dijurnal) karena disimpan. */
    private suspend fun catatSablonLebih(task: ProductionTaskEntity, qty: Int) {
        val prod = productDao.getProductByKode(task.kodeBarang) ?: return
        val sisa = prod.stockQty - qty
        productDao.updateStock(task.kodeBarang, sisa)
        val modal = consumeStockFifo(task.kodeBarang, qty).takeIf { it > 0.0 } ?: prod.hargaBeli
        stockMovementDao.insertMovement(
            StockMovementEntity(
                tanggal = Formatters.getCurrentDateTimeStr(), kodeBarang = task.kodeBarang, tipe = TIPE_SABLON_LEBIH, qty = qty,
                referensi = refSablonLebih(task), saldoSetelah = sisa,
                catatan = "Tersablon lebih, disimpan untuk order customer yang sama", hargaSatuan = modal
            )
        )
    }

    /** Task dibuka lagi: [qty] cup lebih yang belum terpakai kembali ke stok polos dengan modal yang sama. */
    private suspend fun batalkanSablonLebih(task: ProductionTaskEntity, qty: Int) {
        val keluar = stockMovementDao.getAllMovements().filter { it.tipe == TIPE_SABLON_LEBIH && it.referensi == refSablonLebih(task) }
        val modal = if (keluar.isEmpty()) productDao.getProductByKode(task.kodeBarang)?.hargaBeli ?: 0.0 else keluar.sumOf { it.qty * it.hargaSatuan } / keluar.sumOf { it.qty }
        kembalikanCupSablon(task.kodeBarang, qty, modal, "Batal ${refSablonLebih(task)}", "Task produksi dibuka lagi")
    }

    private suspend fun kembalikanCupSablon(kode: String, qty: Int, modal: Double, referensi: String, catatan: String) {
        val prod = productDao.getProductByKode(kode) ?: return
        productDao.updateStock(kode, prod.stockQty + qty)
        recordIncomingStockBatch(kode, qty, modal, referensi.uppercase())
        stockMovementDao.insertMovement(
            StockMovementEntity(
                tanggal = Formatters.getCurrentDateTimeStr(), kodeBarang = kode, tipe = TIPE_SABLON_PAKAI, qty = qty,
                referensi = referensi, saldoSetelah = prod.stockQty + qty, catatan = catatan, hargaSatuan = modal
            )
        )
    }

    data class SisaSablon(val kodeBarang: String, val namaBarang: String, val qty: Int)

    /** Sisa cup bersablon milik customer: lebih dari task selesai dikurangi yang sudah dipakai pesanan berikutnya. */
    suspend fun sisaSablonCustomer(customerId: String): List<SisaSablon> = withContext(Dispatchers.IO) {
        tasksCustomer(customerId).groupBy { it.kodeBarang }.mapNotNull { (kode, list) ->
            val qty = list.filter { it.status.equals("Selesai", ignoreCase = true) }.sumOf { it.qtyLebih } - list.sumOf { it.qtyPakaiSisa }
            if (qty > 0) SisaSablon(kode, list.first().namaBarang, qty) else null
        }
    }

    suspend fun customerUntukTask(taskId: String): CustomerEntity? = withContext(Dispatchers.IO) {
        productionTaskDao.getInvoicesForTask(taskId).firstNotNullOfOrNull { invoiceDao.getInvoiceById(it)?.customerId }
            ?.let { customerDao.getCustomerById(it) }
    }

    /** Pesanan memakai sisa sablon: pcs itu tidak disablon ulang (target task berkurang), cupnya kembali dihitung stok untuk dikirim. */
    suspend fun pakaiSisaSablon(taskId: String, qty: Int) = withContext(Dispatchers.IO) {
        val task = productionTaskDao.getTaskById(taskId) ?: throw IllegalArgumentException("Task tidak ditemukan")
        require(task.status.equals("Menunggu", ignoreCase = true)) { "Sisa sablon hanya bisa dipakai sebelum task mulai" }
        val customer = customerUntukTask(taskId) ?: throw IllegalStateException("Task ini tidak terhubung ke pesanan customer")
        val tersedia = sisaSablonCustomer(customer.id).firstOrNull { it.kodeBarang == task.kodeBarang }?.qty ?: 0
        require(qty in 1..minOf(tersedia, task.qtyTarget)) { "Sisa sablon tersedia ${Formatters.formatNumber(tersedia)} pcs" }
        val lebih = stockMovementDao.getAllMovements().filter { it.tipe == TIPE_SABLON_LEBIH && it.kodeBarang == task.kodeBarang }
        val modal = if (lebih.isEmpty()) productDao.getProductByKode(task.kodeBarang)?.hargaBeli ?: 0.0 else lebih.sumOf { it.qty * it.hargaSatuan } / lebih.sumOf { it.qty }
        val updated = task.copy(
            qtyTarget = task.qtyTarget - qty,
            qtyPakaiSisa = task.qtyPakaiSisa + qty,
            catatan = (listOfNotNull(task.catatan) + "Pakai sisa sablon ${Formatters.formatNumber(qty)} pcs").joinToString(" • ")
        )
        db.withTransaction {
            productionTaskDao.updateTask(updated)
            kembalikanCupSablon(task.kodeBarang, qty, modal, "Pakai sisa sablon ${task.nomorTask}", "Sisa sablon ${customer.namaCustomer} dipakai")
        }
        syncProductByKodeSafely(task.kodeBarang)
        com.gudangku.admin.sync.FirestoreSyncManager.syncProductionTask(updated)
        logActivity("PRODUCTION", "Pakai Sisa Sablon", "${task.nomorTask}: ${Formatters.formatNumber(qty)} pcs dari sisa ${customer.namaCustomer}", taskId)
    }

    // ---- Laporan produksi: rencana vs nyata, alasan telat & reject ----

    data class BarisLaporanProduksi(val task: ProductionTaskEntity, val jamRencana: Double, val jamNyata: Double?, val telat: Boolean)
    data class LaporanProduksi(
        val baris: List<BarisLaporanProduksi>,
        val alasanTelat: Map<String, Int>, // alasan -> jumlah task
        val reject: Map<String, Int> // alasan -> pcs
    )

    suspend fun laporanProduksi(dari: java.time.LocalDate, sampai: java.time.LocalDate): LaporanProduksi = withContext(Dispatchers.IO) {
        val a = aturanJadwal(companyProfileDao.getCompanyProfile())
        val zona = java.time.ZoneId.systemDefault()
        fun tgl(ms: Long) = java.time.Instant.ofEpochMilli(ms).atZone(zona).toLocalDate()
        val baris = productionTaskDao.getAllTasks()
            .filter { it.status.equals("Selesai", ignoreCase = true) && it.selesaiTimestamp != null && tgl(it.selesaiTimestamp) in dari..sampai }
            .sortedBy { it.selesaiTimestamp }
            .map { t ->
                val nyata = t.mulaiTimestamp?.takeIf { tgl(it) == tgl(t.selesaiTimestamp!!) }?.let { (t.selesaiTimestamp!! - it) / 3_600_000.0 }
                val deadline = tanggalLokal(t.deadlineTanggal)
                BarisLaporanProduksi(t, jamTask(t, a), nyata, deadline != null && tgl(t.selesaiTimestamp!!) > deadline)
            }
        LaporanProduksi(
            baris,
            baris.filter { it.telat }.groupingBy { it.task.alasanTelat?.ifBlank { null } ?: "Tanpa alasan" }.eachCount(),
            baris.filter { it.task.qtyReject > 0 }.groupBy { it.task.alasanReject?.ifBlank { null } ?: "Tanpa alasan" }
                .mapValues { e -> e.value.sumOf { it.task.qtyReject } }
        )
    }

    // ----------------------------------------------------
    // 8. PURCHASE ORDER & SUPPLIER
    // ----------------------------------------------------
    fun getAllSuppliersFlow(): Flow<List<SupplierEntity>> = supplierDao.getAllSuppliersFlow()
    suspend fun getSupplierById(id: String): SupplierEntity? = supplierDao.getSupplierById(id)
    suspend fun saveSupplier(supplier: SupplierEntity) = withContext(Dispatchers.IO) {
        supplierDao.insertSupplier(supplier)
        com.gudangku.admin.sync.FirestoreSyncManager.syncSupplier(supplier)
    }
    suspend fun deleteSupplier(supplier: SupplierEntity) = withContext(Dispatchers.IO) {
        supplierDao.deleteSupplier(supplier)
        com.gudangku.admin.sync.FirestoreSyncManager.deleteSupplierFromCloud(supplier.id)
    }

    fun getAllPurchaseOrdersFlow(): Flow<List<PurchaseOrderEntity>> = purchaseOrderDao.getAllPurchaseOrdersFlow()

    /**
     * Banding harga supplier untuk satu jenis cup (bahan + ukuran + tipe bawah + warna + kategori sama, beda kode/vendor):
     * harga PO terakhir per vendor + ongkir PO per pcs (landed cost) + % reject produksi. Urut dari yang termurah sampai gudang.
     */
    suspend fun bandingHargaSupplier(kodeBarang: String): List<HargaSupplierBarang> = withContext(Dispatchers.IO) {
        val acuan = productDao.getProductByKode(kodeBarang) ?: return@withContext emptyList()
        fun jenis(p: ProductEntity) = listOf(p.material, p.ukuran, p.bottomType, p.warna, p.kategori).map { it.trim().lowercase() }
        val sejenis = productDao.getAllProducts().filter { !it.isArchived && jenis(it) == jenis(acuan) }.associateBy { it.kodeBarang }
        val supplierById = supplierDao.getAllSuppliers().associateBy { it.id }
        val movements = stockMovementDao.getAllMovements().filter { it.kodeBarang in sejenis.keys }
        fun rejectPersen(kode: String): Double? {
            val keluar = movements.filter { it.kodeBarang == kode && it.tipe == "KELUAR" }.sumOf { it.qty }
            if (keluar <= 0) return null
            return movements.filter { it.kodeBarang == kode && it.tipe == "REJECT" }.sumOf { it.qty } * 100.0 / keluar
        }

        val hasil = linkedMapOf<Pair<String, String>, HargaSupplierBarang>() // (supplier, kode) -> harga terbaru
        for (po in purchaseOrderDao.getAllPurchaseOrders().filterNot { it.status.equals("Batal", ignoreCase = true) }) {
            val items = purchaseOrderDao.getPOItems(po.id)
            val ongkirPerPcs = items.sumOf { it.qty }.takeIf { it > 0 }?.let { po.ongkir / it } ?: 0.0
            val supplier = supplierById[po.supplierId]?.nama ?: po.supplierId.ifBlank { "Supplier" }
            for (item in items.filter { it.kodeBarang in sejenis.keys }) {
                hasil.getOrPut(supplier to item.kodeBarang) {
                    HargaSupplierBarang(item.kodeBarang, item.namaBarang, supplier, item.hargaSatuan, ongkirPerPcs, po.tanggalPesan, rejectPersen(item.kodeBarang))
                }
            }
        }
        // Barang sejenis yang belum pernah di-PO: pakai harga beli master supaya tetap bisa dibandingkan
        val sudahAda = hasil.values.map { it.kodeBarang }.toSet()
        sejenis.values.filter { it.kodeBarang !in sudahAda && it.hargaBeli > 0 }.forEach { p ->
            hasil[p.merk to p.kodeBarang] = HargaSupplierBarang(p.kodeBarang, p.namaBarang, p.merk, p.hargaBeli, 0.0, "harga master", rejectPersen(p.kodeBarang))
        }
        hasil.values.sortedBy { it.hargaSampaiGudang }
    }

    /** Detail vendor ala Odoo: riwayat PO, harga beli terakhir per barang, total pembelian, utang belum lunas. */
    suspend fun getVendorSummary(supplier: SupplierEntity): VendorSummary = withContext(Dispatchers.IO) {
        // PO dari dialog Buat PO menyimpan nama supplier di supplierId, jadi cocokkan id maupun nama
        val pos = purchaseOrderDao.getAllPurchaseOrders()
            .filter { it.supplierId == supplier.id || it.supplierId.equals(supplier.nama, ignoreCase = true) }
        val aktif = pos.filterNot { it.status.equals("Batal", ignoreCase = true) }
        val utang = hutangPiutangDao.getActiveHutang()
            .filter { it.pihak.equals(supplier.nama, ignoreCase = true) }
            .sumOf { (it.nominal - cashflowTransactionDao.getPaidForHutangPiutang(it.id)).coerceAtLeast(0.0) }
        VendorSummary(
            pos = pos,
            hargaTerakhir = hargaTerakhirPerBarang(aktif.map { it to purchaseOrderDao.getPOItems(it.id) }),
            totalPembelian = aktif.sumOf { it.totalHarga },
            utangBelumLunas = utang
        )
    }
    suspend fun getPOById(id: String): PurchaseOrderEntity? = purchaseOrderDao.getPOById(id)
    suspend fun getPOItems(poId: String): List<PurchaseOrderItemEntity> = purchaseOrderDao.getPOItems(poId)

    /** Perkiraan untuk tampilan form; nomor resmi diambil saat simpan (ambilNomorPOResmi). */
    suspend fun generateNextPONumber(): String = withContext(Dispatchers.IO) {
        val prefix = prefixPO()
        "$prefix${String.format("%03d", urutanTerbesar(purchaseOrderDao.getAllPurchaseOrders().map { it.nomorPO }, prefix) + 1)}"
    }

    suspend fun createPurchaseOrder(po: PurchaseOrderEntity, items: List<PurchaseOrderItemEntity>) = withContext(Dispatchers.IO) {
        db.withTransaction {
            purchaseOrderDao.insertPO(po)
            purchaseOrderDao.insertPOItems(items)

            // Utang supplier tidak dibuat di sini: utang lahir saat barang diterima (Barang Masuk, opsi Tempo)
            // sesuai jumlah yang benar-benar datang. Membuatnya di sini menghasilkan utang dobel.

            logActivity(
                tipe = "PO",
                judul = "Purchase Order Dibuat: ${po.nomorPO}",
                deskripsi = "Total: ${Formatters.formatRupiah(po.totalHarga)} (${items.size} item)",
                refId = po.id
            )
        }
        try { com.gudangku.admin.sync.FirestoreSyncManager.syncPurchaseOrder(po, items) } catch (_: Exception) {}
    }

    /** Tutup PO yang barangnya sudah masuk; [ongkir] = ongkir pabrik PO ini (dipakai banding harga supplier). */
    suspend fun markPOReceived(poId: String, ongkir: Double = 0.0) = withContext(Dispatchers.IO) {
        var removedHutangId: String? = null
        db.withTransaction {
            val po = purchaseOrderDao.getPOById(poId) ?: return@withTransaction
            if (po.status == "Diterima") return@withTransaction

            // Stok, batch FIFO, dan utang/kas sudah dicatat oleh layar Barang Masuk yang menarik PO ini
            // (jumlah yang benar-benar diterima setelah QC). Di sini PO cukup ditutup, supaya stok tidak dobel.
            val nowStr = Formatters.getCurrentDateTimeStr()
            purchaseOrderDao.updatePO(po.copy(status = "Diterima", diterimaTanggal = nowStr, ongkir = ongkir.coerceAtLeast(0.0)))

            // Data lama: utang yang dulu dibuat saat PO terbit diganti utang dari penerimaan barang
            val oldHutangId = "HTG-PO-${po.id}"
            if (hutangPiutangDao.getHutangPiutangById(oldHutangId) != null &&
                cashflowTransactionDao.getPaidForHutangPiutang(oldHutangId) <= 0.0
            ) {
                hutangPiutangDao.deleteHutangPiutangById(oldHutangId)
                removedHutangId = oldHutangId
            }

            logActivity(
                tipe = "PO",
                judul = "PO Diterima: ${po.nomorPO}",
                deskripsi = "Barang PO ${po.nomorPO} sudah masuk lewat Barang Masuk",
                refId = poId
            )
        }
        removedHutangId?.let {
            try { com.gudangku.admin.sync.FirestoreSyncManager.deleteHutangPiutangFromCloud(it) } catch (_: Exception) {}
        }
        try {
            purchaseOrderDao.getPOById(poId)?.let { com.gudangku.admin.sync.FirestoreSyncManager.syncPurchaseOrder(it, purchaseOrderDao.getPOItems(poId)) }
        } catch (_: Exception) {}
    }

    // ----------------------------------------------------
    // 9. MASTER LOOKUP & COMPANY PROFILE
    // ----------------------------------------------------
    fun getLookupsByCategoryFlow(kategori: String): Flow<List<MasterLookupEntity>> =
        masterLookupDao.getLookupsByCategoryFlow(kategori)

    suspend fun saveLookup(kategori: String, nama: String) = withContext(Dispatchers.IO) {
        masterLookupDao.insertLookup(MasterLookupEntity(kategori = kategori, nama = nama.trim()))
    }

    fun getCompanyProfileFlow(): Flow<CompanyProfileEntity?> = companyProfileDao.getCompanyProfileFlow()
    suspend fun getCompanyProfile(): CompanyProfileEntity? = companyProfileDao.getCompanyProfile()
    suspend fun saveCompanyProfile(profile: CompanyProfileEntity) = withContext(Dispatchers.IO) {
        companyProfileDao.saveCompanyProfile(profile)
        com.gudangku.admin.sync.FirestoreSyncManager.syncCompanyProfile(profile)
    }

    // ----------------------------------------------------
    // 10. METRIK DASHBOARD LENGKAP DENGAN 7 METRIK KEUANGAN
    // ----------------------------------------------------
    suspend fun getDashboardMetrics(): DashboardMetrics = withContext(Dispatchers.IO) {
        val allInvoices = invoiceDao.getAllInvoices()
        val invoices = allInvoices.filter {
            it.statusApproval != "Menunggu Persetujuan" && it.statusApproval != "Ditolak" && it.statusApproval != "Draft" &&
                !it.statusPesanan.equals("Batal", ignoreCase = true)
        }
        val allPayments = paymentDao.getAllPayments()
        val allCustomers = customerDao.getAllCustomers()
        val allItems = invoiceItemDao.getAllItems().filter { item -> invoices.any { it.id == item.invoiceId } }
        val rawTransactions = cashflowTransactionDao.getTransactionsInRange("2000-01-01", "2099-12-31")
        val allTransactions = rawTransactions.filter { it.statusApproval != "Menunggu Persetujuan" && it.statusApproval != "Ditolak" && it.statusApproval != "PENDING" && it.statusApproval != "REJECTED" }
        val allProducts = productDao.getAllProducts()
        val allHutangPiutang = hutangPiutangDao.getAllHutangPiutangFlow().first()

        val totalOmset = invoices.sumOf { it.totalAkhir }
        val paymentsByInvoice = allPayments.groupBy { it.invoiceId }

        var omsetLunas = 0.0
        var omsetBelumLunas = 0.0
        var countLunas = 0
        var countBelumLunas = 0
        var totalSisaPiutangInvoice = 0.0

        for (inv in invoices) {
            val paid = paymentsByInvoice[inv.id]?.sumOf { it.jumlah } ?: 0.0
            if (paid >= inv.totalAkhir && inv.totalAkhir > 0) {
                omsetLunas += inv.totalAkhir
                countLunas++
            } else {
                val sisa = (inv.totalAkhir - paid).coerceAtLeast(0.0)
                omsetBelumLunas += sisa
                totalSisaPiutangInvoice += sisa
                countBelumLunas++
            }
        }

        // 7 Metrik Keuangan
        val totalUangMasukInvoice = totalOmset
        val totalDPRealMasuk = allTransactions.filter { it.tipe == "MASUK" && !it.invoiceId.isNullOrBlank() }.sumOf { it.nominal }
        // Pindah dana antar rekening sendiri bukan pengeluaran
        val totalUangKeluar = allTransactions.filter { it.tipe == "KELUAR" && dihitungDiLaba(it.kategori) }.sumOf { it.nominal }
        val labaCashBasis = totalDPRealMasuk - totalUangKeluar

        val piutangManual = allHutangPiutang.filter { it.tipe == "PIUTANG" && it.status == "Belum Lunas" }.sumOf { it.nominal }
        val totalPiutang = totalSisaPiutangInvoice + piutangManual

        val totalHutang = allHutangPiutang.filter { it.tipe == "HUTANG" && it.status == "Belum Lunas" }.sumOf { it.nominal }
        // 7. Nilai Stok Cup: SUM(stockQty x hargaBeli) dari seluruh master barang
        val nilaiStokGudang = allProducts.sumOf { it.stockQty * it.hargaBeli }

        // Laba Accrual (Harga Jual - Harga Beli)
        val prodMap = allProducts.associateBy { it.kodeBarang }
        val totalProfitAccrual = allItems.sumOf { item ->
            // Modal aktual (FIFO) / yang dibekukan saat konfirmasi; harga beli hari ini hanya untuk data lama
            val hpp = item.modalAktualPerPcs().takeIf { it > 0.0 } ?: prodMap[item.kodeBarang]?.hargaBeli ?: 0.0
            (item.hargaSatuan - hpp) * item.qty
        } - kerugianPersediaan(stockMovementDao.getAllMovements()) // scrap, reject & selisih opname

        val totalItemsSold = allItems.sumOf { it.qty }
        val topProds = allItems.groupBy { it.kodeBarang }
            .mapValues { it.value.sumOf { item -> item.qty } }
            .toList()
            .sortedByDescending { it.second }
            .take(5)

        val custMap = allCustomers.associateBy { it.id }
        val topCusts = invoices.groupBy { it.customerId }
            .mapValues { it.value.sumOf { inv -> inv.totalAkhir } }
            .mapKeys { custMap[it.key]?.namaCustomer ?: it.key }
            .toList()
            .sortedByDescending { it.second }
            .take(5)

        val hpInvoicesCount = allHutangPiutang.size
        val hpBelumLunasCount = allHutangPiutang.count { it.status.equals("Belum Lunas", ignoreCase = true) }
        val hpLunasCount = allHutangPiutang.count { it.status.equals("Lunas", ignoreCase = true) }

        val combinedTotalInvoices = invoices.size + hpInvoicesCount
        val combinedTotalInvoicesLunas = countLunas + hpLunasCount
        val combinedTotalInvoicesBelumLunas = countBelumLunas + hpBelumLunasCount

        DashboardMetrics(
            totalOmset = totalOmset,
            omsetLunas = omsetLunas,
            omsetBelumLunas = omsetBelumLunas,
            totalInvoices = combinedTotalInvoices,
            totalInvoicesLunas = combinedTotalInvoicesLunas,
            totalInvoicesBelumLunas = combinedTotalInvoicesBelumLunas,
            totalItemTerjual = totalItemsSold,
            totalCustomers = allCustomers.size,
            topProducts = topProds,
            topCustomers = topCusts,
            totalUangMasukInvoice = totalUangMasukInvoice,
            totalDPRealMasuk = totalDPRealMasuk,
            totalUangKeluar = totalUangKeluar,
            labaCashBasis = labaCashBasis,
            totalPiutang = totalPiutang,
            totalHutang = totalHutang,
            nilaiStokGudang = nilaiStokGudang,
            totalProfitAccrual = totalProfitAccrual,
            cupInvoicesCount = invoices.size,
            hpInvoicesCount = hpInvoicesCount,
            cupInvoicesBelumLunas = countBelumLunas,
            hpInvoicesBelumLunas = hpBelumLunasCount
        )
    }

    // Surat Jalan
    fun getAllSuratJalanFlow(): Flow<List<SuratJalanEntity>> = suratJalanDao.getAllSuratJalanFlow()
    suspend fun getSuratJalanByInvoice(invoiceId: String): SuratJalanEntity? = suratJalanDao.getSuratJalanByInvoiceId(invoiceId)
    suspend fun createSuratJalan(suratJalan: SuratJalanEntity) = withContext(Dispatchers.IO) {
        val existing = suratJalanDao.getSuratJalanByInvoiceId(suratJalan.invoiceId)
        val target = if (existing != null) {
            // Update existing record (e.g. fill in kurir details) instead of creating duplicate
            existing.copy(
                namaKurir = suratJalan.namaKurir ?: existing.namaKurir,
                jamDatang = suratJalan.jamDatang ?: existing.jamDatang,
                jamKeluar = suratJalan.jamKeluar ?: existing.jamKeluar,
                catatan = if (suratJalan.catatan.isNullOrBlank() || suratJalan.catatan == "CLOSED" || suratJalan.catatan == "Kurir Belum Diisi") "Siap Muat" else suratJalan.catatan,
                namaPenerima = suratJalan.namaPenerima ?: existing.namaPenerima,
                namaKepalaGudang = suratJalan.namaKepalaGudang ?: existing.namaKepalaGudang
            )
        } else {
            if (suratJalan.catatan.isNullOrBlank() || suratJalan.catatan == "CLOSED") {
                suratJalan.copy(catatan = "Siap Muat")
            } else {
                suratJalan
            }
        }
        suratJalanDao.insertSuratJalan(target)
        logActivity(
            tipe = "DELIVERY",
            judul = if (existing != null) "Surat Jalan Diperbarui: ${target.nomorSuratJalan}" else "Surat Jalan Diterbitkan: ${target.nomorSuratJalan}",
            deskripsi = "Kurir: ${target.namaKurir ?: "Belum diisi"}",
            refId = target.id
        )
        try {
            com.gudangku.admin.sync.FirestoreSyncManager.syncSuratJalan(target)
        } catch (e: Exception) {
            // Abaikan kesalahan koneksi offline
        }
    }

    suspend fun updateSuratJalanKurir(id: String, namaKurir: String, catatan: String? = null) = withContext(Dispatchers.IO) {
        val sj = suratJalanDao.getSuratJalanById(id) ?: return@withContext
        val updated = sj.copy(
            namaKurir = namaKurir.trim(),
            catatan = catatan ?: if (sj.catatan == "Kurir Belum Diisi") "Siap Muat" else sj.catatan
        )
        suratJalanDao.updateSuratJalan(updated)
        logActivity(
            tipe = "DELIVERY",
            judul = "Kurir Surat Jalan Diisi: ${updated.nomorSuratJalan}",
            deskripsi = "Kurir: ${updated.namaKurir}",
            refId = id
        )
        try {
            com.gudangku.admin.sync.FirestoreSyncManager.syncSuratJalan(updated)
        } catch (e: Exception) {
            // Abaikan kesalahan koneksi offline
        }
    }

    suspend fun updateSuratJalanStatus(id: String, status: String) = withContext(Dispatchers.IO) {
        val sj = suratJalanDao.getSuratJalanById(id) ?: return@withContext
        val updated = sj.copy(catatan = status)
        suratJalanDao.updateSuratJalan(updated)
        logActivity(
            tipe = "DELIVERY",
            judul = "Status SJ: $status",
            deskripsi = "${sj.nomorSuratJalan} → $status",
            refId = id
        )
        try {
            com.gudangku.admin.sync.FirestoreSyncManager.syncSuratJalan(updated)
        } catch (e: Exception) {
            // Abaikan kesalahan koneksi offline
        }
    }

    suspend fun checkCustomerCreditLock(customerId: String): Boolean = withContext(Dispatchers.IO) {
        val overdue = invoiceDao.getOverdueInvoicesByCustomer(customerId)
        val hasOverdue = overdue.isNotEmpty()
        if (hasOverdue) {
            invoiceDao.updateCustomerCreditLock(customerId, true)
        }
        hasOverdue
    }

    suspend fun getCustomerOverdueInvoices(customerId: String): List<InvoiceEntity> = withContext(Dispatchers.IO) {
        invoiceDao.getOverdueInvoicesByCustomer(customerId)
    }

    suspend fun confirmDeliveryReceipt(
        suratJalanId: String,
        namaPenerima: String,
        buktiFotoPath: String? = null,
        isCodPaid: Boolean = false
    ) = withContext(Dispatchers.IO) {
        var savedPayment: PaymentEntity? = null
        var savedCashflow: CashflowTransactionEntity? = null
        var updatedSj: SuratJalanEntity? = null

        db.withTransaction {
            val sj = suratJalanDao.getSuratJalanById(suratJalanId)
                ?: throw IllegalArgumentException("Surat Jalan dengan ID $suratJalanId tidak ditemukan!")
            val todayMillis = System.currentTimeMillis()
            val todayStr = Formatters.getCurrentDateStr()

            // 1. Update Surat Jalan
            suratJalanDao.updateDeliveryReceipt(
                id = suratJalanId,
                status = "DITERIMA",
                buktiFoto = buktiFotoPath,
                diterimaTanggal = todayMillis,
                namaPenerima = namaPenerima
            )
            updatedSj = suratJalanDao.getSuratJalanById(suratJalanId)

            // 2. Update Invoice: deliveryReceivedDate & Due Date
            val inv = invoiceDao.getInvoiceById(sj.invoiceId)
            if (inv != null) {
                val daysToAdd = when (inv.paymentTerms) {
                    "TEMPO_7" -> 7
                    "TEMPO_14" -> 14
                    "TEMPO_30" -> 30
                    else -> 0
                }
                val dueMillis = if (daysToAdd > 0) {
                    todayMillis + (daysToAdd * 86400000L)
                } else {
                    todayMillis
                }
                val dueDateStr = SimpleDateFormat("dd/MM/yyyy", Locale.getDefault()).format(Date(dueMillis))

                val finalInvoiceStatus = if (isCodPaid || inv.remainingAmount <= 0.0) "Lunas" else inv.statusPesanan

                invoiceDao.updateDeliveryAndDueDate(
                    id = inv.id,
                    receivedDate = todayMillis,
                    dueDate = dueMillis,
                    status = finalInvoiceStatus
                )

                // 3. Jika Pelunasan COD langsung saat terima barang
                if (isCodPaid && inv.remainingAmount > 0.0) {
                    val codAmount = inv.remainingAmount
                    val payment = PaymentEntity(
                        id = "PAY-${inv.id}-COD-${System.currentTimeMillis()}",
                        invoiceId = inv.id,
                        tanggal = todayStr,
                        jumlah = codAmount,
                        metode = "Cash on Delivery (COD)",
                        catatan = "Pelunasan COD oleh kurir saat serah terima kepada $namaPenerima",
                        buktiPath = buktiFotoPath
                    )
                    paymentDao.insertPayment(payment)
                    savedPayment = payment

                    val cashflow = CashflowTransactionEntity(
                        id = "CSH-${System.currentTimeMillis()}-${(100..999).random()}",
                        tanggal = todayStr,
                        nominal = codAmount,
                        kategori = "Penjualan",
                        tipe = "MASUK",
                        metodePembayaran = "Cash",
                        sumberDana = "Kas Lapangan / Kurir",
                        keterangan = "Pelunasan COD Invoice ${inv.nomorInvoice} (SJ: ${sj.nomorSuratJalan})",
                        buktiPath = buktiFotoPath,
                        invoiceId = inv.id,
                        statusApproval = "Disetujui",
                        referensiTransaksi = inv.nomorInvoice
                    )
                    cashflowTransactionDao.insertTransaction(cashflow)
                    savedCashflow = cashflow

                    invoiceDao.updateRemainingAmount(inv.id, 0.0)
                    invoiceDao.updateOrderStatus(inv.id, "Lunas")
                } else if (inv.remainingAmount <= 0.0) {
                    invoiceDao.updateRemainingAmount(inv.id, 0.0)
                    invoiceDao.updateOrderStatus(inv.id, "Lunas")
                }

                logActivity(
                    tipe = "DELIVERY",
                    judul = "Serah Terima SJ Selesai: ${sj.nomorSuratJalan}",
                    deskripsi = "Penerima: $namaPenerima • Jatuh Tempo: $dueDateStr ${if (isCodPaid) "• Lunas COD" else ""}",
                    refId = sj.id
                )
            }
        }

        try {
            updatedSj?.let { com.gudangku.admin.sync.FirestoreSyncManager.syncSuratJalan(it) }
            savedPayment?.let { com.gudangku.admin.sync.FirestoreSyncManager.syncPayment(it) }
            savedCashflow?.let { com.gudangku.admin.sync.FirestoreSyncManager.syncCashflowTransaction(it) }
        } catch (e: Exception) {
            // offline sync
        }
    }

    suspend fun findSuratJalanByNomorOrInvoice(query: String): SuratJalanEntity? = withContext(Dispatchers.IO) {
        val q = query.trim()
        if (q.isEmpty()) return@withContext null
        suratJalanDao.getSuratJalanByNomor(q)
            ?: suratJalanDao.getAllSuratJalanFlow().first().firstOrNull {
                it.nomorSuratJalan.contains(q, ignoreCase = true)
            }
            ?: invoiceDao.getInvoiceByNomor(q)?.let { suratJalanDao.getSuratJalanByInvoiceId(it.id) }
            ?: invoiceDao.getAllInvoices().firstOrNull {
                it.nomorInvoice.contains(q, ignoreCase = true)
            }?.let { suratJalanDao.getSuratJalanByInvoiceId(it.id) }
    }

    suspend fun generateNextSuratJalanNumber(): String = withContext(Dispatchers.IO) {
        val calendar = Calendar.getInstance()
        val mm = String.format("%02d", calendar.get(Calendar.MONTH) + 1)
        val yy = String.format("%02d", calendar.get(Calendar.YEAR) % 100)
        val prefix = "OUT/IPL/$mm/$yy/"
        val latest = suratJalanDao.getLatestSuratJalan()
        val nextSeq = if (latest != null && latest.nomorSuratJalan.startsWith(prefix)) {
            val seqStr = latest.nomorSuratJalan.removePrefix(prefix)
            (seqStr.toIntOrNull() ?: 0) + 1
        } else {
            1
        }
        "$prefix${String.format("%05d", nextSeq)}"
    }

    // Activity Log
    fun getActivityLogsFlow(): Flow<List<ActivityLogEntity>> = activityLogDao.getAllLogsFlow()

    suspend fun logActivity(tipe: String, judul: String, deskripsi: String, refId: String? = null) {
        val log = ActivityLogEntity(
            id = "LOG-${System.currentTimeMillis()}-${(100..999).random()}",
            timestamp = System.currentTimeMillis(),
            tanggal = Formatters.getCurrentDateTimeStr(),
            tipe = tipe,
            judul = judul,
            deskripsi = deskripsi,
            referensiId = refId
        )
        activityLogDao.insertLog(log)
    }

    // ----------------------------------------------------
    // 11. FUNGSI BACKWARD-COMPATIBLE UNTUK VIEWMODEL EXISTING
    // ----------------------------------------------------
    fun getInitialBalanceFlow(): Flow<InitialBalanceEntity?> = initialBalanceDao.getInitialBalanceFlow()
    fun getAllExpensesFlow(): Flow<List<ExpenseEntity>> = expenseDao.getAllExpensesFlow()

    /**
     * Modal awal kas tunai. Dulu hanya di Room HP ini (tiap HP beda); sekarang transaksi kas "Saldo Awal"
     * ber-id tetap yang tersinkron ke cloud, sama dengan app Flutter. Nilai lokal dikosongkan supaya tidak dobel.
     */
    suspend fun setInitialBalance(amount: Double, tanggal: String) = withContext(Dispatchers.IO) {
        val tgl = tanggal.ifEmpty { Formatters.getCurrentDateStr() }
        // Nominal 0 tetap disimpan (Kotlin belum punya hapus kas di cloud); jumlahnya tidak berpengaruh.
        recordManualCashflow(
            CashflowTransactionEntity(
                id = ID_SALDO_AWAL_KAS_TUNAI,
                tanggal = tgl,
                nominal = amount.coerceAtLeast(0.0),
                kategori = KATEGORI_SALDO_AWAL,
                tipe = "MASUK",
                metodePembayaran = "Tunai",
                sumberDana = "Kas Tunai",
                keterangan = "Saldo awal Kas Tunai"
            )
        )
        initialBalanceDao.setInitialBalance(InitialBalanceEntity(id = 1, tanggal = tgl, jumlah = 0.0, updatedAt = System.currentTimeMillis()))
        logActivity(
            tipe = "CASHFLOW",
            judul = "Saldo Awal Diperbarui",
            deskripsi = "Saldo awal Kas Tunai disetel menjadi ${Formatters.formatRupiah(amount)}",
            refId = ID_SALDO_AWAL_KAS_TUNAI
        )
    }

    /** Sekali jalan: saldo awal lama yang masih di Room HP ini dipindah ke cloud. */
    suspend fun pindahkanSaldoAwalKeCloud() = withContext(Dispatchers.IO) {
        val lama = initialBalanceDao.getInitialBalance() ?: return@withContext
        if (lama.jumlah > 0.0) setInitialBalance(lama.jumlah, lama.tanggal)
    }

    suspend fun recordExpense(
        tanggal: String,
        kategori: String,
        jumlah: Double,
        keterangan: String
    ) = withContext(Dispatchers.IO) {
        val expense = ExpenseEntity(
            id = "EXP-${System.currentTimeMillis()}",
            tanggal = tanggal.ifEmpty { Formatters.getCurrentDateStr() },
            kategori = kategori,
            jumlah = jumlah,
            keterangan = keterangan
        )
        expenseDao.insertExpense(expense)
    }

    suspend fun getCustomerInvoices(customerId: String): List<InvoiceEntity> = withContext(Dispatchers.IO) {
        invoiceDao.getInvoicesByCustomerId(customerId)
    }

    suspend fun getInvoiceItems(invoiceId: String): List<InvoiceItemEntity> = withContext(Dispatchers.IO) {
        invoiceItemDao.getItemsForInvoice(invoiceId)
    }

    suspend fun updateOrderStatus(invoiceId: String, status: String) = withContext(Dispatchers.IO) {
        invoiceDao.updateOrderStatus(invoiceId, status)
    }

    suspend fun updateInvoiceDeadline(invoiceId: String, deadlineTanggal: String) = withContext(Dispatchers.IO) {
        invoiceDao.updateDeadline(invoiceId, deadlineTanggal)
    }

    /** Pembayaran tanpa foto bukti: jalur yang sama dengan recordInvoicePaymentWithProof. */
    suspend fun recordPayment(
        invoiceId: String,
        jumlah: Double,
        tanggal: String,
        metode: String,
        catatan: String?
    ) = recordInvoicePaymentWithProof(
        invoiceId = invoiceId,
        jumlah = jumlah,
        tanggal = tanggal.ifEmpty { Formatters.getCurrentDateStr() },
        metode = metode,
        buktiPath = null,
        sumberDana = sumberDanaFromMetode(metode),
        catatan = catatan
    )

    /** "Transfer Bank BCA" -> "BCA", "Kas Tunai"/"Tunai" -> null (kas tunai). */
    /** Uang lewat bank wajib ada foto bukti transfer; tunai tidak. */
    private fun requireBuktiTransfer(metodeAtauRekening: String, buktiPath: String?) {
        val tunai = metodeAtauRekening.contains("Tunai", ignoreCase = true) || metodeAtauRekening.contains("Cash", ignoreCase = true)
        if (!tunai && buktiPath.isNullOrBlank()) {
            throw IllegalArgumentException("Pembayaran transfer wajib melampirkan foto bukti transfer.")
        }
    }

    fun sumberDanaFromMetode(metode: String): String? = when {
        metode.contains("Tunai", ignoreCase = true) || metode.contains("Cash", ignoreCase = true) -> null
        else -> metode.removePrefix("Transfer Bank").trim().ifBlank { "BCA" }
    }

    suspend fun restockManual(
        kodeBarang: String,
        qty: Int,
        tanggal: String,
        catatan: String?,
        hargaSatuan: Double? = null,
        fotoLampiranPath: String? = null,
        supplierId: String? = null
    ) = withContext(Dispatchers.IO) {
        recordManualStockMovement(
            kodeBarang = kodeBarang,
            qty = qty,
            tipe = "MASUK",
            referensi = "Restock Manual",
            catatan = catatan,
            supplierId = supplierId,
            hargaSatuan = hargaSatuan,
            fotoLampiranPath = fotoLampiranPath
        )
    }

    /**
     * [supplier] diisi = pembelian dari supplier itu (jurnal Persediaan/Pembelian belum ditagih + utang supplier menunggu faktur,
     * sama seperti Barang Masuk). Kosong = stok awal (jurnal ke Ekuitas Saldo Awal).
     */
    suspend fun processExcelRestockRows(fileName: String, rows: List<ProductEntity>, errorRows: List<String>, supplier: String? = null): RestockResult = withContext(Dispatchers.IO) {
        val pembelian = supplier?.trim()?.takeIf { it.isNotEmpty() }
        val referensi = if (pembelian != null) "Pembelian Excel ($pembelian): $fileName" else "Import Excel: $fileName"
        var totalBeli = 0.0
        val hasil = db.withTransaction {
            var updatedCount = 0
            var createdCount = 0
            val finalErrors = errorRows.toMutableList()

            for (item in rows) {
                try {
                    val existing = productDao.getProductByKode(item.kodeBarang)
                    if (existing != null) {
                        val newStock = existing.stockQty + item.stockQty
                        productDao.updateStock(item.kodeBarang, newStock)
                        val cost = item.hargaBeli.takeIf { it > 0 } ?: existing.hargaBeli
                        val movement = StockMovementEntity(
                            tanggal = Formatters.getCurrentDateTimeStr(),
                            kodeBarang = item.kodeBarang,
                            tipe = "MASUK",
                            qty = item.stockQty,
                            referensi = referensi,
                            saldoSetelah = newStock,
                            catatan = "Restock otomatis via import excel",
                            hargaSatuan = cost
                        )
                        stockMovementDao.insertMovement(movement)
                        recordIncomingStockBatch(item.kodeBarang, item.stockQty, cost, "Import $fileName")
                        totalBeli += item.stockQty * cost
                        updatedCount++
                    } else {
                        productDao.insertProduct(item)
                        val movement = StockMovementEntity(
                            tanggal = Formatters.getCurrentDateTimeStr(),
                            kodeBarang = item.kodeBarang,
                            tipe = "MASUK",
                            qty = item.stockQty,
                            referensi = referensi,
                            saldoSetelah = item.stockQty,
                            catatan = "Barang baru otomatis dibuat via import excel",
                            hargaSatuan = item.hargaBeli
                        )
                        stockMovementDao.insertMovement(movement)
                        recordIncomingStockBatch(item.kodeBarang, item.stockQty, item.hargaBeli, "Import $fileName")
                        totalBeli += item.stockQty * item.hargaBeli
                        createdCount++
                    }
                } catch (e: Exception) {
                    finalErrors.add("Gagal memproses ${item.kodeBarang}: ${e.message}")
                }
            }

            RestockResult(rows.size, updatedCount, createdCount, finalErrors)
        }
        if (pembelian != null && totalBeli > 0.0) {
            recordSupplierDebtOnReceipt(pembelian, totalBeli, Formatters.getCurrentDateStr(), fileName)
        }
        hasil
    }

    // ----------------------------------------------------
    // 10. RETUR BARANG
    // ----------------------------------------------------
    fun getAllReturFlow(): Flow<List<ReturBarangEntity>> = returBarangDao.getAllReturFlow()
    fun getReturByStatusFlow(status: String): Flow<List<ReturBarangEntity>> = returBarangDao.getReturByStatusFlow(status)
    suspend fun getReturById(id: String): ReturBarangEntity? = returBarangDao.getReturById(id)

    suspend fun saveReturBarang(retur: ReturBarangEntity, kurangiTagihanInvoice: Boolean = true) = withContext(Dispatchers.IO) {
        db.withTransaction {
            returBarangDao.insertRetur(retur)
            if (retur.status.equals("Selesai", ignoreCase = true)) {
                applyCustomerRetur(retur, kurangiTagihanInvoice)
            }
            logActivity(
                tipe = "RETUR",
                judul = "Retur Barang: ${retur.kodeBarang} (${retur.status})",
                deskripsi = "Qty: ${retur.qty} pcs, Alasan: ${retur.alasan}" + (retur.invoiceIdAsal?.let { " [Inv: $it]" } ?: ""),
                refId = retur.id
            )
        }
        try { com.gudangku.admin.sync.FirestoreSyncManager.syncReturBarang(retur) } catch (_: Exception) {}
    }

    suspend fun updateReturStatus(returId: String, newStatus: String) = withContext(Dispatchers.IO) {
        var updated: ReturBarangEntity? = null
        db.withTransaction {
            val existing = returBarangDao.getReturById(returId) ?: return@withTransaction
            if (existing.status == newStatus) return@withTransaction
            if (existing.status.equals("Selesai", ignoreCase = true)) {
                throw IllegalStateException("Retur sudah selesai diproses (stok dan tagihan sudah disesuaikan), jadi statusnya tidak bisa diubah.")
            }
            updated = existing.copy(status = newStatus)
            returBarangDao.updateRetur(updated!!)
            if (newStatus.equals("Selesai", ignoreCase = true)) {
                applyCustomerRetur(existing, kurangiTagihanInvoice = true)
            }
            logActivity(
                tipe = "RETUR",
                judul = "Status Retur Diperbarui: ${existing.kodeBarang} -> $newStatus",
                deskripsi = "Retur ID: $returId diubah statusnya menjadi $newStatus",
                refId = returId
            )
        }
        updated?.let { try { com.gudangku.admin.sync.FirestoreSyncManager.syncReturBarang(it) } catch (_: Exception) {} }
    }

    /**
     * Satu-satunya efek retur customer (dipanggil di dalam transaksi): stok kembali sebagai RETUR_MASUK,
     * lalu nilai retur (harga jual setelah diskon) mengurangi tagihan pesanan asal seperti nota kredit.
     * Bagian yang sudah terlanjur dibayar menjadi kredit customer di Utang & Piutang (bisa direfund lewat Catat Pembayaran).
     */
    private suspend fun applyCustomerRetur(retur: ReturBarangEntity, kurangiTagihanInvoice: Boolean) {
        val prod = productDao.getProductByKode(retur.kodeBarang) ?: return
        retur.invoiceIdAsal?.let { invoiceDao.getInvoiceById(it) }?.let { asal ->
            check(asal.tanggalKirim != null || asal.statusApproval != "Disetujui") {
                "Pesanan ${asal.nomorInvoice} belum dikirim, jadi belum bisa diretur. Ubah jumlah pesanan atau batalkan pesanannya."
            }
        }
        if (!retur.bisaDijual) {
            // Cup rusak / sudah berlogo customer: tidak kembali ke stok jual, dicatat Scrap senilai modal FIFO penjualannya
            val modal = retur.invoiceIdAsal?.let { id -> invoiceItemDao.getItemsForInvoice(id).firstOrNull { it.kodeBarang == retur.kodeBarang } }
                ?.let { it.hppFifoPerPcs.takeIf { h -> h > 0.0 } ?: it.modalCup.takeIf { m -> m > 0.0 } } ?: prod.hargaBeli
            stockMovementDao.insertMovement(
                StockMovementEntity(
                    tanggal = retur.tanggal.ifEmpty { Formatters.getCurrentDateStr() },
                    kodeBarang = retur.kodeBarang,
                    tipe = "SCRAP",
                    qty = retur.qty,
                    referensi = "Retur rusak/berlogo: ${retur.alasan}",
                    saldoSetelah = prod.stockQty,
                    catatan = "Barang retur tidak bisa dijual lagi (kerugian ${Formatters.formatRupiah(retur.qty * modal)})",
                    invoiceId = retur.invoiceIdAsal,
                    hargaSatuan = modal
                )
            )
        } else {
            applyReturKeStok(retur, prod)
        }
        applyReturKeTagihan(retur, prod, kurangiTagihanInvoice)
    }

    private suspend fun applyReturKeStok(retur: ReturBarangEntity, prod: ProductEntity) {
        val newStock = prod.stockQty + retur.qty
        productDao.updateStock(retur.kodeBarang, newStock)
        // shortcut: barang retur langsung ke stok jual; lokasi karantina/rusak menunggu model stock location (Fase 2)
        recordIncomingStockBatch(retur.kodeBarang, retur.qty, prod.hargaBeli, "RETUR ${retur.id.take(8)}")
        stockMovementDao.insertMovement(
            StockMovementEntity(
                tanggal = retur.tanggal.ifEmpty { Formatters.getCurrentDateStr() },
                kodeBarang = retur.kodeBarang,
                tipe = "RETUR_MASUK",
                qty = retur.qty,
                referensi = "Retur Customer: ${retur.alasan}" + (retur.invoiceIdAsal?.let { " (Inv: $it)" } ?: ""),
                saldoSetelah = newStock,
                catatan = "Barang retur dari customer masuk kembali ke stok gudang",
                invoiceId = retur.invoiceIdAsal,
                hargaSatuan = prod.hargaBeli
            )
        )
    }

    private suspend fun applyReturKeTagihan(retur: ReturBarangEntity, prod: ProductEntity, kurangiTagihanInvoice: Boolean) {
        if (retur.invoiceIdAsal.isNullOrBlank() || !kurangiTagihanInvoice) return
        val inv = invoiceDao.getInvoiceById(retur.invoiceIdAsal) ?: return
        val matchedItem = invoiceItemDao.getItemsForInvoice(inv.id).find { it.kodeBarang == retur.kodeBarang }
        val unitPrice = matchedItem?.hargaSatuan ?: (prod.hargaJual.takeIf { it > 0 } ?: prod.harga)
        val credit = unitPrice * retur.qty * (1 - inv.diskonPersen / 100.0)
        val newTotal = (inv.totalAkhir - credit).coerceAtLeast(0.0)
        invoiceDao.updateInvoice(
            inv.copy(
                totalAkhir = newTotal,
                catatan = (inv.catatan?.let { "$it\n" } ?: "") +
                    "[Retur ${retur.qty} ${prod.unit} ${retur.kodeBarang} -${Formatters.formatRupiah(credit)}]"
            )
        )
        val totalPaid = paymentDao.getPaymentsForInvoice(inv.id).sumOf { it.jumlah }
        invoiceDao.updateRemainingAmount(inv.id, (newTotal - totalPaid).coerceAtLeast(0.0))
        val overpaid = totalPaid - newTotal
        if (overpaid > 0.5) {
            val customer = customerDao.getCustomerById(inv.customerId)
            hutangPiutangDao.insertHutangPiutang(
                HutangPiutangEntity(
                    id = "HTG-RETUR-${retur.id}",
                    tipe = "HUTANG",
                    pihak = customer?.namaCustomer ?: "Customer",
                    keterangan = "Kredit retur pesanan ${inv.nomorInvoice} (${retur.qty} ${prod.unit} ${retur.kodeBarang})",
                    nominal = overpaid,
                    tanggal = Formatters.getCurrentDateStr(),
                    status = "Belum Lunas"
                )
            )
        }
        koreksiFeeMarketing(inv, unitPrice * retur.qty, retur.id)
    }

    /** Retur mengurangi harga jual -> fee marketing ikut dikoreksi; fee yang terlanjur dibayar lebih jadi piutang ke marketing. */
    private suspend fun koreksiFeeMarketing(inv: InvoiceEntity, hargaJualDiretur: Double, returId: String) {
        val fee = hutangPiutangDao.getHutangPiutangById(idFeeMarketing(inv.id)) ?: return
        val kurang = hargaJualDiretur * Formatters.feeMarketingPersen(inv.subtotal) / 100.0
        val baru = (fee.nominal - kurang).coerceAtLeast(0.0)
        val dibayar = cashflowTransactionDao.getPaidForHutangPiutang(fee.id)
        if (dibayar > baru + 0.5) {
            hutangPiutangDao.insertHutangPiutang(
                HutangPiutangEntity(
                    id = "PTG-FEE-$returId",
                    tipe = "PIUTANG",
                    pihak = fee.pihak,
                    keterangan = "Kelebihan fee ${inv.nomorInvoice} karena retur (potong dari fee berikutnya)",
                    nominal = dibayar - baru,
                    tanggal = Formatters.getCurrentDateStr()
                )
            )
        }
        hutangPiutangDao.updateHutangPiutang(
            fee.copy(
                nominal = maxOf(baru, dibayar),
                keterangan = "${fee.keterangan} • dikoreksi retur -${Formatters.formatRupiah(kurang)}",
                status = if (maxOf(baru, dibayar) - dibayar <= 0.5) "Lunas" else "Belum Lunas"
            )
        )
    }

    /**
     * Kredit customer yang masih tersisa (retur, kelebihan bayar, DP pesanan ditolak). Dicocokkan lewat pesanan asalnya
     * (id kredit menyimpan asal itu), jadi dua customer bernama sama tidak tertukar. Nama hanya dipakai kalau asalnya
     * tidak diketahui (retur lama tanpa pesanan asal).
     */
    private suspend fun kreditReturTerbuka(customerId: String): List<Pair<HutangPiutangEntity, Double>> {
        val nama = customerDao.getCustomerById(customerId)?.namaCustomer ?: return emptyList()
        val invoicePerPayment = paymentDao.getAllPayments().associate { it.id to it.invoiceId }
        suspend fun pesananAsal(hp: HutangPiutangEntity): String? = when {
            hp.id.startsWith("HTG-REFUND-") -> hp.id.removePrefix("HTG-REFUND-")
            hp.id.startsWith("HTG-RETUR-") -> returBarangDao.getReturById(hp.id.removePrefix("HTG-RETUR-"))?.invoiceIdAsal
            hp.id.startsWith("HTG-LEBIH-") -> invoicePerPayment[hp.id.removePrefix("HTG-LEBIH-")]
            else -> null
        }
        return hutangPiutangDao.getActiveHutang()
            .filter { hp -> PREFIX_KREDIT_CUSTOMER.any { hp.id.startsWith(it) } }
            .filter { hp ->
                val asal = pesananAsal(hp)?.let { invoiceDao.getInvoiceById(it) }
                if (asal != null) asal.customerId == customerId else hp.pihak.equals(nama, ignoreCase = true)
            }
            .map { it to (it.nominal - cashflowTransactionDao.getPaidForHutangPiutang(it.id)) }
            .filter { it.second > 0.5 }
    }

    suspend fun kreditReturCustomer(customerId: String): Double = withContext(Dispatchers.IO) {
        kreditReturTerbuka(customerId).sumOf { it.second }
    }

    /**
     * Potong kredit retur customer ke tagihan pesanan ini (pilihan selain refund tunai). Tidak ada uang masuk/keluar:
     * tercatat sebagai pembayaran metode Kredit Retur dan kreditnya berkurang. Mengembalikan jumlah yang dipotong.
     */
    suspend fun pakaiKreditRetur(invoiceId: String): Double = withContext(Dispatchers.IO) {
        var dipakai = 0.0
        val kreditDiubah = mutableListOf<HutangPiutangEntity>()
        var pembayaran: PaymentEntity? = null
        db.withTransaction {
            val inv = invoiceDao.getInvoiceById(invoiceId) ?: throw IllegalArgumentException("Pesanan tidak ditemukan")
            require(inv.statusApproval == "Disetujui" && !inv.statusPesanan.equals("Batal", ignoreCase = true)) {
                "Kredit hanya bisa dipakai untuk pesanan yang sudah disetujui"
            }
            var sisaTagihan = inv.totalAkhir - paymentDao.getPaymentsForInvoice(invoiceId).sumOf { it.jumlah }
            for ((kredit, sisaKredit) in kreditReturTerbuka(inv.customerId)) {
                if (sisaTagihan <= 0.5) break
                val pakai = minOf(sisaKredit, sisaTagihan)
                val baru = kredit.copy(
                    nominal = kredit.nominal - pakai,
                    keterangan = "${kredit.keterangan} • dipotong ${Formatters.formatRupiah(pakai)} ke ${inv.nomorInvoice}",
                    status = if (sisaKredit - pakai <= 0.5) "Lunas" else kredit.status
                )
                hutangPiutangDao.updateHutangPiutang(baru)
                kreditDiubah += baru
                dipakai += pakai
                sisaTagihan -= pakai
            }
            if (dipakai <= 0.0) return@withTransaction
            pembayaran = PaymentEntity(
                id = "PAY-${System.currentTimeMillis()}-KREDIT",
                invoiceId = invoiceId,
                tanggal = Formatters.getCurrentDateStr(),
                jumlah = dipakai,
                metode = METODE_KREDIT_RETUR,
                catatan = "Potong kredit retur"
            ).also { paymentDao.insertPayment(it) }
            val totalPaid = paymentDao.getPaymentsForInvoice(invoiceId).sumOf { it.jumlah }
            val newRemaining = (inv.totalAkhir - totalPaid).coerceAtLeast(0.0)
            invoiceDao.updateRemainingAmount(invoiceId, newRemaining)
            invoiceDao.updateOrderStatus(invoiceId, if (newRemaining <= 0.0) "Lunas" else "DP")
            mulaiProduksiJikaSiap(invoiceId)
            catatFeeMarketing(invoiceId)
            logActivity("PAYMENT", "Kredit Retur Dipakai", "${inv.nomorInvoice}: ${Formatters.formatRupiah(dipakai)}", invoiceId)
        }
        try {
            pembayaran?.let { com.gudangku.admin.sync.FirestoreSyncManager.syncPayment(it) }
            kreditDiubah.forEach { com.gudangku.admin.sync.FirestoreSyncManager.syncHutangPiutang(it) }
            invoiceDao.getInvoiceById(invoiceId)?.let { com.gudangku.admin.sync.FirestoreSyncManager.syncInvoice(it) }
        } catch (_: Exception) {}
        dipakai
    }

    suspend fun deleteReturBarang(retur: ReturBarangEntity) = withContext(Dispatchers.IO) {
        if (returBarangDao.getReturById(retur.id)?.status.equals("Selesai", ignoreCase = true)) {
            throw IllegalStateException("Retur yang sudah selesai tidak bisa dihapus karena stok dan tagihannya sudah disesuaikan.")
        }
        returBarangDao.deleteRetur(retur)
        com.gudangku.admin.sync.FirestoreSyncManager.deleteReturBarangFromCloud(retur.id)
    }

    // ----------------------------------------------------
    // 16. KATEGORI LOOKUP SEEDING HELPER
    // ----------------------------------------------------
    suspend fun ensureDefaultCategories() = withContext(Dispatchers.IO) {
        val existing = masterLookupDao.getLookupsByCategory("KATEGORI")
        if (existing.isEmpty()) {
            masterLookupDao.insertLookup(MasterLookupEntity(kategori = "KATEGORI", nama = "Body Wadah"))
            masterLookupDao.insertLookup(MasterLookupEntity(kategori = "KATEGORI", nama = "Tutup Lid"))
        }
    }

    // ----------------------------------------------------
    // 17. REKONSILIASI BANK (PERSISTENT MUTASI BANK)
    // ----------------------------------------------------
    fun getAllBankMutationsFlow(): Flow<List<BankMutationEntity>> = bankMutationDao.getAllMutationsFlow()

    suspend fun insertBankMutation(mutation: BankMutationEntity) = withContext(Dispatchers.IO) {
        bankMutationDao.insertMutation(mutation)
        runPersistentBankReconciliation()
    }

    suspend fun updateBankMutation(mutation: BankMutationEntity) = withContext(Dispatchers.IO) {
        bankMutationDao.updateMutation(mutation)
        runPersistentBankReconciliation()
    }

    suspend fun deleteBankMutation(id: String) = withContext(Dispatchers.IO) {
        bankMutationDao.deleteMutationById(id)
    }

    /**
     * Impor rekening koran (Odoo: bank statement import). Baris yang sudah pernah diimpor (tanggal + nominal + keterangan
     * sama) dilewati, lalu semua mutasi dicocokkan ulang dengan transaksi kas. Mengembalikan jumlah baris baru.
     */
    suspend fun imporMutasiBank(baris: List<com.gudangku.admin.utils.ImporMutasiBank.Baris>): Int = withContext(Dispatchers.IO) {
        val sudahAda = bankMutationDao.getAllMutations().map { Triple(normalTanggal(it.tanggal), Math.round(it.nominal), it.keterangan) }.toSet()
        val waktu = System.currentTimeMillis()
        val baru = baris.mapIndexed { i, b ->
            BankMutationEntity(
                id = "BM-$waktu-$i",
                tanggal = b.tanggal,
                nominal = b.nominal,
                keterangan = (if (b.masuk) PREFIX_MUTASI_MASUK else PREFIX_MUTASI_KELUAR) + b.keterangan
            )
        }.filter { Triple(it.tanggal, Math.round(it.nominal), it.keterangan) !in sudahAda }
            .distinctBy { Triple(it.tanggal, Math.round(it.nominal), it.keterangan) }
        bankMutationDao.insertMutations(baru)
        runPersistentBankReconciliation()
        baru.size
    }

    suspend fun runPersistentBankReconciliation() = withContext(Dispatchers.IO) {
        db.withTransaction {
            val mutations = bankMutationDao.getAllMutations()
            val transactions = cashflowTransactionDao.getAllTransactions().toMutableList()

            for (mut in mutations) {
                // Arah uang dari impor rekening koran ([MASUK]/[KELUAR]); kas tunai tidak lewat rekening
                val arah = when {
                    mut.keterangan.startsWith(PREFIX_MUTASI_MASUK) -> "MASUK"
                    mut.keterangan.startsWith(PREFIX_MUTASI_KELUAR) -> "KELUAR"
                    else -> null
                }
                val match = transactions.find { tx ->
                    Math.abs(tx.nominal - mut.nominal) < 0.01 &&
                            (arah == null || tx.tipe == arah) &&
                            !tx.metodePembayaran.contains("Tunai", ignoreCase = true) &&
                            (normalTanggal(tx.tanggal) == normalTanggal(mut.tanggal) ||
                             tx.referensiTransaksi?.let { it.isNotBlank() && mut.keterangan.contains(it, ignoreCase = true) } == true ||
                             (tx.keterangan.isNotBlank() && mut.keterangan.contains(tx.keterangan, ignoreCase = true)))
                }
                if (match != null) {
                    transactions.remove(match)
                    if (!mut.isMatched || mut.matchedTransactionId != match.id) {
                        bankMutationDao.updateMutation(mut.copy(isMatched = true, matchedTransactionId = match.id))
                    }
                } else {
                    if (mut.isMatched || mut.matchedTransactionId != null) {
                        bankMutationDao.updateMutation(mut.copy(isMatched = false, matchedTransactionId = null))
                    }
                }
            }
        }
    }
}