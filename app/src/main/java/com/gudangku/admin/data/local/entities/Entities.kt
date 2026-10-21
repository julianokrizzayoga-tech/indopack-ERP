package com.gudangku.admin.data.local.entities

import androidx.room.Entity
import androidx.room.PrimaryKey
import androidx.room.ForeignKey
import androidx.room.Index

// =========================================================================
// 1. MASTER & TRANSAKSI STOK BARANG
// =========================================================================

@Entity(tableName = "products")
data class ProductEntity(
    @PrimaryKey
    val kodeBarang: String,
    val namaBarang: String,
    val merk: String = "Indopack",
    val material: String = "PP",
    val bottomType: String = "Flat",
    val model: String = "-",
    val ukuran: String = "-",
    val warna: String = "BENING",
    val harga: Double = 0.0,
    val stockQty: Int = 0,
    val kategori: String = "BODY",
    val unit: String = "PCS",
    val reorderPoint: Int = 1000,
    val hargaBeli: Double = 0.0,
    val hargaJual: Double = 0.0,
    val isHargaBeliEstimasi: Boolean = false,
    val uomDusToPcs: Int = 1000,
    val moq: Int = 1000, // minimum order per pesanan; 0 = tanpa MOQ (mis. tutup). Di bawah MOQ perlu ACC Owner
    val stokMaks: Int = 0, // stok maksimal untuk saran restock (aturan min/max Odoo); 0 = 2x stok minimal (reorderPoint)
    val areaCetak: String? = null, // area sablon maksimal di cup, "lebar x tinggi" cm, mis. "8x6"
    // Stok yang sudah sama dengan cloud: stok dikirim sebagai selisih (stockQty - stokTersinkron) supaya 2 HP tidak saling menimpa
    val stokTersinkron: Int = 0,
    val isArchived: Boolean = false, // arsip ala Odoo: barang berhistori tidak dihapus, hanya disembunyikan
    val updatedAt: Long = System.currentTimeMillis()
)

@Entity(
    tableName = "stock_movements",
    foreignKeys = [
        ForeignKey(
            entity = ProductEntity::class,
            parentColumns = ["kodeBarang"],
            childColumns = ["kodeBarang"],
            onDelete = ForeignKey.CASCADE
        )
    ],
    indices = [Index(value = ["kodeBarang"]), Index(value = ["tanggal"])]
)
data class StockMovementEntity(
    @PrimaryKey(autoGenerate = true)
    val id: Long = 0,
    val tanggal: String,
    val timestamp: Long = System.currentTimeMillis(),
    val kodeBarang: String,
    val tipe: String, // MASUK, KELUAR, RETUR, OPNAME
    val qty: Int,
    val referensi: String,
    val saldoSetelah: Int,
    val catatan: String? = null,
    val supplierId: String? = null,
    val invoiceId: String? = null,
    val kategoriKeluarManual: String? = null, // SAMPEL, RUSAK_REJECT, RETUR_KE_SUPPLIER, LAINNYA
    val tujuanManual: String? = null,
    val hargaSatuan: Double = 0.0,
    val fotoLampiranPath: String? = null
)

@Entity(
    tableName = "price_history",
    foreignKeys = [
        ForeignKey(
            entity = ProductEntity::class,
            parentColumns = ["kodeBarang"],
            childColumns = ["kodeBarang"],
            onDelete = ForeignKey.CASCADE
        )
    ],
    indices = [Index(value = ["kodeBarang"]), Index(value = ["tanggal"])]
)
data class PriceHistoryEntity(
    @PrimaryKey(autoGenerate = true)
    val id: Long = 0,
    val kodeBarang: String,
    val jenis: String, // "BELI" atau "JUAL"
    val hargaLama: Double,
    val hargaBaru: Double,
    val tanggal: String,
    val sumber: String // "MANUAL", "IMPORT", "PERSEN"
)

// =========================================================================
// 1B. BILL OF MATERIALS (BOM) / RINCIAN BIAYA HPP MODULAR
// =========================================================================

@Entity(
    tableName = "product_boms",
    foreignKeys = [
        ForeignKey(
            entity = ProductEntity::class,
            parentColumns = ["kodeBarang"],
            childColumns = ["kodeBarang"],
            onDelete = ForeignKey.CASCADE
        )
    ]
)
data class ProductBomEntity(
    @PrimaryKey
    val kodeBarang: String,
    val modalCup: Double = 0.0,
    val modalTutup: Double = 0.0,
    val modalSablon: Double = 0.0,
    val feeMarketing: Double = 0.0,
    val ongkirEst: Double = 0.0,
    val diskon: Double = 0.0,
    val totalHpp: Double = 0.0,
    val catatan: String? = null,
    val updatedAt: Long = System.currentTimeMillis()
)

@Entity(
    tableName = "stock_batches",
    foreignKeys = [
        ForeignKey(
            entity = ProductEntity::class,
            parentColumns = ["kodeBarang"],
            childColumns = ["kodeBarang"],
            onDelete = ForeignKey.CASCADE
        )
    ],
    indices = [
        Index(value = ["kodeBarang"]),
        Index(value = ["tanggalMasuk"]),
        Index(value = ["qtyTersisa"])
    ]
)
data class StockBatchEntity(
    @PrimaryKey
    val id: String,
    val kodeBarang: String,
    val tanggalMasuk: Long = System.currentTimeMillis(),
    val hargaBeliPabrik: Double = 0.0,
    val qtyMasuk: Int = 0,
    val qtyTersisa: Int = 0,
    val noPoPabrik: String? = null,
    val supplierId: String? = null,
    val catatan: String? = null
)


// =========================================================================
// 2. CUSTOMER & HARGA KHUSUS
// =========================================================================

@Entity(tableName = "customers")
data class CustomerEntity(
    @PrimaryKey
    val id: String,
    val namaCustomer: String,
    val namaBisnis: String? = null,
    val phone: String? = null,
    val alamat: String = "",
    val lokasi: String? = null,
    val alamatLain: String? = null, // alamat kirim tambahan, satu per baris
    val bolehTanpaDp: Boolean = false, // izin Owner: pesanan langsung diproduksi walau DP belum masuk
    // Tidak dipakai lagi (fitur batas kredit dihapus atas permintaan owner); kolom dibiarkan supaya DB v35 yang terpasang tetap valid
    @androidx.room.ColumnInfo(defaultValue = "0") val batasKredit: Double = 0.0,
    val createdAt: Long = System.currentTimeMillis()
)

/** Alamat utama + alamat tambahan, tanpa duplikat. */
fun CustomerEntity.semuaAlamat(): List<String> =
    (listOf(alamat) + alamatLain.orEmpty().lines()).map { it.trim() }.filter { it.isNotEmpty() }.distinct()

@Entity(
    tableName = "customer_special_prices",
    indices = [Index(value = ["customerId", "kodeBarang"], unique = true)]
)
data class CustomerSpecialPriceEntity(
    @PrimaryKey
    val id: String,
    val customerId: String,
    val kodeBarang: String,
    val hargaKhusus: Double
)

// =========================================================================
// 3. INVOICE, ITEMS & PEMBAYARAN
// =========================================================================

@Entity(
    tableName = "invoices",
    foreignKeys = [
        ForeignKey(
            entity = CustomerEntity::class,
            parentColumns = ["id"],
            childColumns = ["customerId"],
            onDelete = ForeignKey.RESTRICT
        )
    ],
    indices = [Index(value = ["customerId"]), Index(value = ["nomorInvoice"], unique = true)]
)
data class InvoiceEntity(
    @PrimaryKey
    val id: String,
    val nomorInvoice: String,
    val tanggal: String,
    val customerId: String,
    val subtotal: Double = 0.0,
    val diskonPersen: Double = 0.0,
    val diskonNominal: Double = 0.0,
    val downPayment: Double = 0.0,
    val totalAkhir: Double = 0.0,
    val statusPesanan: String = "Diproses", // Diproses, Dikirim, Selesai, Draf
    val catatan: String? = null,
    val deadlineTanggal: String? = null,
    val jamDibutuhkan: String? = "17:00",
    val invoicePdfPath: String? = null,
    val statusApproval: String = "Disetujui", // Draft (belum dikonfirmasi, tanpa efek), Disetujui, Menunggu Persetujuan, Ditolak
    val alasanPenolakan: String? = null,
    val desainPath: String? = null,
    val paymentTerms: String = "CASH", // CASH, DP_COD, TEMPO_7, TEMPO_14, TEMPO_30
    val remainingAmount: Double = 0.0,
    val deliveryReceivedDate: Long? = null,
    val dueDate: Long? = null,
    val isCreditLocked: Boolean = false,
    val alamatKirim: String? = null, // null = alamat utama customer
    val marketing: String? = null, // nama marketing penerima fee pesanan ini
    // Odoo: stok baru keluar saat dikirim. null = belum keluar (stok masih dipesan), terisi = tanggal stok keluar & jurnal penjualan
    val tanggalKirim: String? = null,
    // true = disetujui lewat ACC Owner (hanya Owner yang boleh mengisi, dijaga rules Firestore)
    val accOwner: Boolean = false,
    val createdAt: Long = System.currentTimeMillis()
)

/** Alamat tujuan pesanan: alamat kirim yang dipilih, kalau kosong alamat utama customer. */
fun InvoiceEntity.alamatTujuan(customer: CustomerEntity?): String? =
    alamatKirim?.takeIf { it.isNotBlank() } ?: customer?.alamat?.takeIf { it.isNotBlank() }

@Entity(
    tableName = "invoice_items",
    foreignKeys = [
        ForeignKey(
            entity = InvoiceEntity::class,
            parentColumns = ["id"],
            childColumns = ["invoiceId"],
            onDelete = ForeignKey.CASCADE
        )
    ],
    indices = [Index(value = ["invoiceId"]), Index(value = ["kodeBarang"])]
)
data class InvoiceItemEntity(
    @PrimaryKey
    val id: String,
    val invoiceId: String,
    val no: Int,
    val kodeBarang: String,
    val namaBarang: String,
    val qty: Int = 1000,
    val unit: String = "PCS",
    val hargaSatuan: Double = 0.0,
    val subtotal: Double = 0.0,
    val printSablon: String? = null,
    val warnaSablon: String? = null,
    val warnaSablon2: String? = null,
    val warnaTutup: String? = null,
    val qtyTutup: Int = 0,
    val pairedKodeBarang: String? = null,
    val itemType: String = "BODY", // BODY, TUTUP, LAINNYA
    val modalCup: Double = 0.0,
    val modalTutup: Double = 0.0,
    val modalSablon: Double = 0.0,
    val feeMarketing: Double = 0.0,
    val ongkirKirim: Double = 0.0,
    val diskonItem: Double = 0.0,
    val totalModalPerPcs: Double = 0.0,
    val hppFifoPerPcs: Double = 0.0, // harga beli aktual dari batch FIFO saat stok dipotong
    val ukuranLogo: String? = null // ukuran logo sablon "lebar x tinggi" cm, dicek terhadap area cetak cup
)

/** Modal aktual per pcs: estimasi modal cup diganti harga beli FIFO yang benar-benar terpakai. */
fun InvoiceItemEntity.modalAktualPerPcs(): Double =
    if (hppFifoPerPcs > 0.0 && totalModalPerPcs > 0.0) totalModalPerPcs - modalCup + hppFifoPerPcs
    else totalModalPerPcs.takeIf { it > 0.0 } ?: hppFifoPerPcs

@Entity(
    tableName = "payments",
    foreignKeys = [
        ForeignKey(
            entity = InvoiceEntity::class,
            parentColumns = ["id"],
            childColumns = ["invoiceId"],
            onDelete = ForeignKey.CASCADE
        )
    ],
    indices = [Index(value = ["invoiceId"])]
)
data class PaymentEntity(
    @PrimaryKey
    val id: String,
    val invoiceId: String,
    val tanggal: String,
    val jumlah: Double,
    val metode: String = "Transfer Bank BCA",
    val catatan: String? = null,
    val buktiPath: String? = null,
    val createdAt: Long = System.currentTimeMillis()
)

@Entity(
    tableName = "surat_jalan",
    foreignKeys = [
        ForeignKey(
            entity = InvoiceEntity::class,
            parentColumns = ["id"],
            childColumns = ["invoiceId"],
            onDelete = ForeignKey.CASCADE
        )
    ],
    indices = [Index(value = ["invoiceId"], unique = true), Index(value = ["nomorSuratJalan"], unique = true)]
)
data class SuratJalanEntity(
    @PrimaryKey
    val id: String,
    val nomorSuratJalan: String,
    val invoiceId: String,
    val tanggal: String,
    val jamDatang: String? = null,
    val jamKeluar: String? = null,
    val namaKurir: String? = null,
    val catatan: String? = "CLOSED",
    val namaPenerima: String? = null,
    val namaKepalaGudang: String? = "Kepala Gudang Indopack",
    val status: String = "TERKIRIM", // DRAFT, DALAM_PENGIRIMAN, DITERIMA
    val buktiFotoPath: String? = null,
    val diterimaTanggal: Long? = null,
    val createdAt: Long = System.currentTimeMillis()
)

// =========================================================================
// 4. CASHFLOW MODERN INDUSTRIAL & HUTANG PIUTANG
// =========================================================================

@Entity(tableName = "expenses")
data class ExpenseEntity(
    @PrimaryKey
    val id: String,
    val tanggal: String,
    val kategori: String,
    val jumlah: Double,
    val keterangan: String = "",
    val createdAt: Long = System.currentTimeMillis()
)

@Entity(tableName = "initial_balance")
data class InitialBalanceEntity(
    @PrimaryKey
    val id: Int = 1,
    val tanggal: String,
    val jumlah: Double = 0.0,
    val updatedAt: Long = System.currentTimeMillis()
)

@Entity(
    tableName = "cashflow_transactions",
    indices = [Index(value = ["tanggal"]), Index(value = ["invoiceId"]), Index(value = ["hutangPiutangId"])]
)
data class CashflowTransactionEntity(
    @PrimaryKey
    val id: String,
    val tanggal: String,
    val timestamp: Long = System.currentTimeMillis(),
    val nominal: Double,
    val kategori: String,
    val tipe: String, // MASUK, KELUAR
    val metodePembayaran: String, // Transfer Bank, QRIS, Tunai, E-Wallet
    val sumberDana: String? = null, // BCA, Mandiri, Kas Gudang, dll
    val keterangan: String = "",
    val buktiPath: String? = null,
    val invoiceId: String? = null,
    val statusApproval: String = "Disetujui", // Disetujui, Menunggu Persetujuan, Ditolak
    val alasanPenolakan: String? = null,
    val referensiTransaksi: String? = null,
    val hutangPiutangId: String? = null, // pembayaran/cicilan utang-piutang manual
    val createdAt: Long = System.currentTimeMillis()
)

@Entity(tableName = "cashflow_categories")
data class CashflowCategoryEntity(
    @PrimaryKey
    val id: String,
    val nama: String,
    val tipe: String = "SEMUA", // MASUK, KELUAR, SEMUA
    val iconName: String = "category"
)

@Entity(tableName = "hutang_piutang")
data class HutangPiutangEntity(
    @PrimaryKey
    val id: String,
    val tipe: String, // HUTANG, PIUTANG
    val pihak: String,
    val keterangan: String = "",
    val nominal: Double,
    val tanggal: String,
    val jatuhTempo: String? = null,
    val status: String = "Belum Lunas", // Belum Lunas, Lunas
    // Utang supplier dari barang diterima: MENUNGGU (faktur belum datang) -> TERBIT. null = catatan biasa
    val statusFaktur: String? = null,
    val nomorFaktur: String? = null,
    val tanggalFaktur: String? = null,
    val poId: String? = null,
    val createdAt: Long = System.currentTimeMillis()
)

// =========================================================================
// 5. SCHEDULE PRODUKSI & MAKE-TO-ORDER
// =========================================================================

@Entity(
    tableName = "production_tasks",
    indices = [Index(value = ["status"]), Index(value = ["urgency"]), Index(value = ["deadlineTanggal"])]
)
data class ProductionTaskEntity(
    @PrimaryKey
    val id: String,
    val nomorTask: String,
    val kodeBarang: String,
    val namaBarang: String,
    val qtyTarget: Int,
    val deadlineTanggal: String,
    val deadlineJam: String = "17:00",
    val urgency: String = "Sedang", // Urgent, Tinggi, Sedang, Rendah
    val isAutoMTO: Boolean = false,
    val status: String = "Menunggu", // Menunggu, Proses, Selesai, Terkendala
    val catatan: String? = null,
    val operator: String? = null,
    val selesaiTimestamp: Long? = null,
    val alasanKendala: String? = null,
    val orderIndex: Int = 0,
    val buktiFotoSelesai: String? = null,
    val desainPath: String? = null,
    val mulaiTimestamp: Long? = null,
    val createdAt: Long = System.currentTimeMillis(),
    val logoBaru: Boolean = true, // screening: logo baru (bawaan 2 jam) atau screen sudah ada (1 jam)
    val alasanTelat: String? = null,
    val qtyReject: Int = 0,
    val alasanReject: String? = null,
    val qtyLebih: Int = 0, // cup tersablon lebih dari pesanan, disimpan untuk order customer yang sama berikutnya
    val qtyPakaiSisa: Int = 0 // pcs pesanan ini yang diambil dari sisa sablon customer (tidak disablon ulang)
)

@Entity(
    tableName = "production_task_invoices",
    primaryKeys = ["taskId", "invoiceId"],
    indices = [Index(value = ["invoiceId"])]
)
data class ProductionTaskInvoiceCrossRef(
    val taskId: String,
    val invoiceId: String,
    val qtyDefisit: Int
)

// =========================================================================
// 6. PURCHASE ORDER & SUPPLIER
// =========================================================================

@Entity(tableName = "suppliers")
data class SupplierEntity(
    @PrimaryKey
    val id: String,
    val nama: String,
    val kontak: String? = null, // nomor WhatsApp
    val alamat: String = "",
    val pic: String? = null,
    val npwp: String? = null,
    val rekening: String? = null, // "BCA 123456 a.n. ..."
    val terminHari: Int = 30, // jatuh tempo default faktur supplier
    val catatan: String? = null,
    val tarifSablonPerPcs: Double = 0.0, // > 0 = mitra jasa sablon (mis. Iqbal): utang otomatis saat produksi selesai
    val isMarketing: Boolean = false, // marketing penerima fee penjualan (mis. Muslim)
    val createdAt: Long = System.currentTimeMillis()
)

@Entity(
    tableName = "purchase_orders",
    indices = [Index(value = ["supplierId"]), Index(value = ["nomorPO"], unique = true)]
)
data class PurchaseOrderEntity(
    @PrimaryKey
    val id: String,
    val nomorPO: String,
    val supplierId: String,
    val tanggalPesan: String,
    val estimasiTerima: String? = null,
    val status: String = "Dipesan", // Dipesan, Dikirim Supplier, Diterima, Batal
    val totalHarga: Double = 0.0,
    val catatan: String? = null,
    val diterimaTanggal: String? = null,
    val ongkir: Double = 0.0, // ongkir dari pabrik untuk PO ini; ikut masuk modal per pcs (landed cost)
    val createdAt: Long = System.currentTimeMillis()
)

@Entity(
    tableName = "purchase_order_items",
    indices = [Index(value = ["poId"])]
)
data class PurchaseOrderItemEntity(
    @PrimaryKey
    val id: String,
    val poId: String,
    val kodeBarang: String,
    val namaBarang: String,
    val qty: Int,
    val hargaSatuan: Double = 0.0,
    val subtotal: Double = 0.0
)

// =========================================================================
// 7. MASTER LOOKUP (MATERIAL, WARNA, BOTTOM TYPE, MEREK, UKURAN)
// =========================================================================

@Entity(
    tableName = "master_lookups",
    indices = [Index(value = ["kategori", "nama"], unique = true)]
)
data class MasterLookupEntity(
    @PrimaryKey(autoGenerate = true)
    val id: Long = 0,
    val kategori: String, // MATERIAL, WARNA, BOTTOM_TYPE, MEREK, UKURAN, KATEGORI_PRODUK
    val nama: String
)

// =========================================================================
// 8. PENGATURAN & PROFIL PERUSAHAAN & AUDIT LOG
// =========================================================================

@Entity(tableName = "company_profile")
data class CompanyProfileEntity(
    @PrimaryKey
    val id: Int = 1,
    val namaPerusahaan: String = "INDOPACK LESTARI",
    val tagline: String = "Distributor Kemasan Minuman, Sablon Cup & Packaging Custom",
    val alamat: String = "Jln Edelweis Blok KA No. 27 Bumi Indah Tahap 5, Sukamantri, Pasarkemis, Tangerang 15560",
    val telepon: String = "+62 812-8888-0000",
    val email: String = "order@indopacklestari.com",
    val namaBank: String = "BANK BCA",
    val atasNama: String = "ANDRIANSYAH",
    val nomorRekening: String = "0450940534",
    val thresholdPiutangHari: Int = 7,
    val thresholdApprovalNominal: Double = 1000000.0, // Batas pengeluaran kas (Rp 1.000.000)
    val thresholdApprovalDiskonPersen: Double = 15.0,  // Batas diskon invoice (15%)
    val kapasitasProduksiPerHari: Int = 5, // tidak dipakai lagi sejak kapasitas dihitung dalam jam (v3.6.0)
    val logoPath: String? = null,
    val updatedAt: Long = System.currentTimeMillis(),
    val jamKerjaPerHari: Double = 10.0, // Senin-Jumat
    val jamKerjaKhusus: String = "", // lembur / libur per tanggal, format JadwalProduksi.tulisJamKhusus
    val jamScreenBaru: Double = 2.0,
    val jamScreenAda: Double = 1.0,
    val pcsPerJamCup: Int = 1000,
    val pcsPerJamBowl: Int = 500,
    val alasanTelat: String = "", // satu alasan per baris; kosong = daftar bawaan
    val alasanReject: String = ""
) {
    val thresholdApprovalPengeluaran: Double get() = thresholdApprovalNominal
}

@Entity(tableName = "activity_logs")
data class ActivityLogEntity(
    @PrimaryKey
    val id: String,
    val timestamp: Long = System.currentTimeMillis(),
    val tanggal: String,
    val tipe: String,
    val judul: String,
    val deskripsi: String,
    val referensiId: String? = null
)

// =========================================================================
// 9. RETUR BARANG
// =========================================================================

@Entity(
    tableName = "retur_barang",
    foreignKeys = [
        ForeignKey(
            entity = ProductEntity::class,
            parentColumns = ["kodeBarang"],
            childColumns = ["kodeBarang"],
            onDelete = ForeignKey.CASCADE
        )
    ],
    indices = [Index(value = ["kodeBarang"]), Index(value = ["tanggal"])]
)
data class ReturBarangEntity(
    @PrimaryKey
    val id: String = java.util.UUID.randomUUID().toString(),
    val kodeBarang: String,
    val qty: Int,
    val tanggal: String,
    val alasan: String,
    val invoiceIdAsal: String? = null,
    val status: String = "Diproses", // Diproses, Selesai
    // Retur customer: true = barang kembali ke stok jual; false = rusak/berlogo customer -> Scrap (kerugian)
    val bisaDijual: Boolean = false,
    val createdAt: Long = System.currentTimeMillis()
)

// =========================================================================
// 10. REKONSILIASI BANK (MUTASI BANK PERSISTEN)
// =========================================================================

@Entity(
    tableName = "bank_mutations",
    indices = [Index(value = ["tanggal"]), Index(value = ["isMatched"])]
)
data class BankMutationEntity(
    @PrimaryKey
    val id: String = java.util.UUID.randomUUID().toString(),
    val tanggal: String,
    val nominal: Double,
    val keterangan: String,
    val isMatched: Boolean = false,
    val matchedTransactionId: String? = null
)

// =========================================================================
// 11. JURNAL AKUNTANSI (DOUBLE-ENTRY, PERMANEN)
// =========================================================================

/** Jurnal tidak pernah diubah/dihapus. Koreksi = jurnal balik ([dibalikDari]) + versi baru untuk [kunci] yang sama. */
@Entity(tableName = "jurnal", indices = [Index(value = ["kunci"])])
data class JurnalEntity(
    @PrimaryKey
    val id: String,
    val kunci: String, // sumber jurnal, mis. INV-<invoiceId>, KAS-<cashflowId>, HP-<id>, STK-<movementId>
    val versi: Int,
    val tanggal: String, // yyyy-MM-dd
    val referensi: String,
    val keterangan: String,
    val dibalikDari: String? = null,
    val sidikJari: String,
    val createdAt: Long = System.currentTimeMillis()
)

@Entity(tableName = "jurnal_baris", indices = [Index(value = ["jurnalId"]), Index(value = ["akun"])])
data class JurnalBarisEntity(
    @PrimaryKey
    val id: String,
    val jurnalId: String,
    val akun: String,
    val debit: Double,
    val kredit: Double,
    val pesanan: String? = null // id invoice (analitik per pesanan)
)

// =========================================================================
// 12. CRM: PROSPEK (CALON CUSTOMER)
// =========================================================================

@Entity(tableName = "prospek")
data class ProspekEntity(
    @PrimaryKey
    val id: String,
    val nama: String,
    val wa: String? = null,
    val lokasi: String? = null,
    val sumber: String = "WA", // WA, Instagram, Referensi, Datang langsung
    val tahap: String = "Baru", // Baru, Dihubungi, Penawaran, Deal, Batal
    val catatan: String? = null,
    val followUp: String? = null, // yyyy-MM-dd
    val customerId: String? = null, // terisi setelah jadi customer
    val createdAt: Long = System.currentTimeMillis(),
    val updatedAt: Long = System.currentTimeMillis()
)

// =========================================================================
// 13. HPP PER CUSTOMER (Odoo: pricelist + costing per customer)
// =========================================================================

/**
 * Resep HPP & harga jual khusus satu customer untuk satu barang. Modal barang (cup & tutup) TIDAK disimpan di sini:
 * selalu diambil dari harga beli di stok, seperti cost produk di Odoo. Yang di sini hanya biaya per customer.
 */
@Entity(tableName = "hpp_customer", indices = [Index("customerId")])
data class HppCustomerEntity(
    @PrimaryKey
    val id: String, // "<customerId>|<kodeBarang>"
    val customerId: String,
    val kodeBarang: String,
    val kodeTutup: String? = null,
    val modalSablon: Double = 0.0,
    val feeMarketing: Double = 0.0,
    val ongkirKirim: Double = 0.0,
    val diskon: Double = 0.0,
    val hargaJual: Double = 0.0,
    // Target margin % untuk harga saran (Odoo pricelist: harga = HPP / (1 - margin)); 0 = pakai target bawaan
    @androidx.room.ColumnInfo(defaultValue = "0") val targetMargin: Double = 0.0,
    val catatan: String? = null, // catatan + biaya tambahan kustom (format BomPillarHelper, sama dengan resep standar)
    val updatedAt: Long = System.currentTimeMillis()
)
