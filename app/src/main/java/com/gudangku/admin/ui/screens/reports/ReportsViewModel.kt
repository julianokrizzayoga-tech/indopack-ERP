package com.gudangku.admin.ui.screens.reports

import android.app.Application
import android.content.Context
import android.os.Environment
import androidx.lifecycle.AndroidViewModel
import com.gudangku.admin.GudangKuApp
import com.gudangku.admin.export.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.withContext
import java.io.File
import java.io.FileOutputStream
import com.gudangku.admin.data.local.entities.CashflowTransactionEntity
import java.text.SimpleDateFormat
import java.util.*

class ReportsViewModel(application: Application) : AndroidViewModel(application) {
    private val repository = (application as GudangKuApp).repository

    suspend fun tanggalTutupBuku(): String? = repository.tanggalTutupBuku()

    private fun rentang(bulan: java.time.YearMonth) =
        bulan.atDay(1).toString() to minOf(bulan.atEndOfMonth(), java.time.LocalDate.now()).toString()

    /** Laba rugi, neraca & cek konsistensi dari jurnal untuk satu bulan. */
    suspend fun laporanBulan(bulan: java.time.YearMonth): com.gudangku.admin.data.repository.LaporanJurnal? {
        val (dari, sampai) = rentang(bulan)
        return repository.laporanJurnal(dari, sampai)
    }

    suspend fun labaPesananBulan(bulan: java.time.YearMonth) = rentang(bulan).let { (dari, sampai) -> repository.labaPesananPeriode(dari, sampai) }

    suspend fun tutupBuku(sampai: String) {
        require(com.gudangku.admin.auth.FirebaseAuthManager.isOwner()) { "Hanya Owner yang boleh tutup buku" }
        repository.tutupBuku(sampai)
    }
    private val db = (application as GudangKuApp).database

    private val _isExporting = MutableStateFlow(false)
    val isExporting: StateFlow<Boolean> = _isExporting.asStateFlow()

    private val _exportedFile = MutableStateFlow<File?>(null)
    val exportedFile: StateFlow<File?> = _exportedFile.asStateFlow()

    suspend fun exportReport(
        context: Context,
        reportType: Int, // 0: Master Katalog, 1: Rekap Mutasi, 2: Kartu Stok, 3: Buku Kas, 4: Masterlist HPP BOM, 5: Restock Masuk, 6: Stock Opname, 7: Kinerja Operator
        presetPeriod: String,
        basisHarga: String = "BELI", // "BELI" atau "JUAL"
        customStart: String? = null, // "yyyy-MM-dd"
        customEnd: String? = null
    ): File = withContext(Dispatchers.IO) {
        val useCustom = customStart != null && customEnd != null
        val (startDate, endDate) = if (useCustom) customStart!! to customEnd!! else getDatesForPreset(presetPeriod)
        val periodLabel = if (useCustom) "$customStart s.d. $customEnd" else presetPeriod

        when (reportType) {
            0 -> {
                // Modul 4 Template: Master Katalog Barang (18 Kolom Atribut & Saldo)
                val products = repository.getAllProductsFlow().first()
                val rows = products.map { prod ->
                    val status = when {
                        prod.stockQty <= 0 -> "Habis"
                        prod.stockQty <= prod.reorderPoint -> "Menipis"
                        else -> "Aman"
                    }
                    MasterKatalogBarangRow(
                        kodeBarang = prod.kodeBarang,
                        namaBarang = prod.namaBarang,
                        kategori = prod.kategori,
                        merk = prod.merk,
                        materialBahan = prod.material,
                        bottomType = prod.bottomType,
                        model = prod.model,
                        ukuran = prod.ukuran,
                        warna = prod.warna,
                        rasioUom = "1:${prod.uomDusToPcs}",
                        hargaBeli = prod.hargaBeli.toLong(),
                        hargaJual = prod.hargaJual.toLong(),
                        stokDus = prod.stockQty / maxOf(prod.uomDusToPcs, 1),
                        stokPcs = prod.stockQty,
                        reorderPoint = prod.reorderPoint,
                        statusStok = status
                    )
                }
                val file = createExportFile(context, "Master_Katalog_Barang", periodLabel)
                FileOutputStream(file).use { out -> ExcelReportExporter.exportMasterKatalogBarang(rows, out) }
                file
            }
            1 -> {
                // Modul 2 Template: Rekap Mutasi Stok Gudang (Kombinasi Nilai Modal & Potensi Jual)
                val products = repository.getAllProductsFlow().first()
                val movements = db.stockMovementDao().getMovementsInRange(startDate, endDate)
                val allMovements = db.stockMovementDao().getAllMovements()
                val movByProd = movements.groupBy { it.kodeBarang }
                val allMovByProd = allMovements.groupBy { it.kodeBarang }
                val suppliers = db.supplierDao().getAllSuppliers().associateBy { it.id }

                val rows = products.map { prod ->
                    val prodMovs = movByProd[prod.kodeBarang] ?: emptyList()
                    fun qtyOf(tipe: String) = prodMovs.filter { it.tipe == tipe }.sumOf { it.qty }
                    // Pembatalan invoice & hasil produksi dicatat sebagai mutasi tersendiri, bukan dihapus
                    val masuk = qtyOf("MASUK") + qtyOf("STOK_AWAL") + qtyOf("PRODUKSI") - qtyOf("PRODUKSI_BATAL") - qtyOf("RETUR_KELUAR")
                    val keluar = qtyOf("KELUAR") - qtyOf("BATAL_INVOICE") - qtyOf("RETUR_MASUK") + qtyOf("REJECT")
                    val akhir = prod.stockQty
                    val awal = akhir - masuk + keluar

                    val prodAllMovs = allMovByProd[prod.kodeBarang] ?: emptyList()
                    val suppId = prodMovs.lastOrNull { it.tipe == "MASUK" && !it.supplierId.isNullOrBlank() }?.supplierId
                        ?: prodAllMovs.lastOrNull { it.tipe == "MASUK" && !it.supplierId.isNullOrBlank() }?.supplierId
                    val distName = suppId?.let { suppliers[it]?.nama }
                        ?: prod.merk.takeIf { it.isNotBlank() && it != "Indopack" && it != "-" }
                        ?: "Pabrik / Distributor"

                    RekapMutasiStokRow(
                        kodeBarang = prod.kodeBarang,
                        namaBarang = prod.namaBarang,
                        kategori = prod.kategori,
                        distributor = distName,
                        stokAwal = awal,
                        totalMasuk = masuk,
                        totalKeluar = keluar,
                        hargaBeli = prod.hargaBeli.toLong(),
                        hargaJual = prod.hargaJual.toLong()
                    )
                }
                val file = createExportFile(context, "Rekap_Mutasi_Stok", periodLabel)
                FileOutputStream(file).use { out -> ExcelReportExporter.exportRekapMutasiStok(rows, out) }
                file
            }
            2 -> {
                // Modul 3 Template: Kartu Stok (Audit Detail)
                val products = repository.getAllProductsFlow().first().associateBy { it.kodeBarang }
                val movements = db.stockMovementDao().getMovementsInRange(startDate, endDate)
                val suppliers = db.supplierDao().getAllSuppliers().associateBy { it.id }
                val customers = db.customerDao().getAllCustomers().associateBy { it.id }
                val invoices = db.invoiceDao().getAllInvoices().associateBy { it.id }

                val rows = movements.map { mov ->
                    val prod = products[mov.kodeBarang]
                    val custName = mov.invoiceId?.let { invoices[it]?.customerId?.let { cid -> customers[cid]?.namaCustomer } } ?: mov.tujuanManual
                    val suppName = mov.supplierId?.let { suppliers[it]?.nama }
                    val beliPrice = if (mov.hargaSatuan > 0) mov.hargaSatuan.toLong() else (prod?.hargaBeli ?: 0.0).toLong()
                    val jualPrice = (prod?.hargaJual ?: 0.0).toLong()

                    KartuStokRow(
                        tanggalWaktu = Date(mov.timestamp),
                        kodeBarang = mov.kodeBarang,
                        namaBarang = prod?.namaBarang ?: mov.kodeBarang,
                        tipeMutasi = mov.tipe,
                        qty = if (mov.tipe == "KELUAR") -mov.qty else mov.qty,
                        hargaBeli = beliPrice,
                        hargaJual = jualPrice,
                        supplierAsal = suppName,
                        customerTujuan = custName,
                        noDokumenRef = mov.referensi,
                        keterangan = mov.catatan ?: mov.kategoriKeluarManual,
                        saldoBerjalan = mov.saldoSetelah
                    )
                }
                val file = createExportFile(context, "Kartu_Stok_Audit", periodLabel)
                FileOutputStream(file).use { out -> ExcelReportExporter.exportKartuStok(rows, out) }
                file
            }
            3 -> {
                // Modul 5 Template: Buku Kas & Arus Kas (Sheet per bulan)
                // Hanya transaksi yang sudah sah (bukan menunggu ACC / ditolak)
                fun sah(tx: CashflowTransactionEntity) = tx.statusApproval !in setOf("Menunggu Persetujuan", "Ditolak", "PENDING", "REJECTED")
                val sampaiAkhir = db.cashflowTransactionDao().getTransactionsInRange("2000-01-01", endDate).filter { sah(it) }
                val transactions = sampaiAkhir.filter { it.tanggal >= startDate }
                // Tutup buku otomatis: sisa kas sebelum periode = saldo awal
                val saldoSebelumPeriode = sampaiAkhir.filter { it.tanggal < startDate }
                    .sumOf { if (it.tipe == "MASUK") it.nominal else -it.nominal }.toLong()
                val payments = db.paymentDao().getPaymentsInRange(startDate, endDate)
                val expenses = db.expenseDao().getExpensesInRange(startDate, endDate)

                val combinedList = mutableListOf<BukuKasRow>()
                var runningBalance = saldoSebelumPeriode
                val bulanFmt = SimpleDateFormat("MMMM yyyy", Locale("in", "ID"))
                var bulanBerjalan: String? = null

                if (transactions.isNotEmpty()) {
                    transactions.sortedBy { it.tanggal }.forEach { tx ->
                        val tgl = parseDateOrFallback(tx.tanggal)
                        // Tiap bulan dibuka dengan Saldo Awal = sisa kas bulan sebelumnya (seperti Pencatatan Bulanan)
                        val bulan = bulanFmt.format(tgl)
                        if (bulan != bulanBerjalan) {
                            bulanBerjalan = bulan
                            combinedList.add(BukuKasRow(tgl, "Saldo Awal", "Sisa kas bulan sebelumnya", "-", 0L, 0L, runningBalance))
                        }
                        val debit = if (tx.tipe == "MASUK") tx.nominal.toLong() else 0L
                        val kredit = if (tx.tipe == "KELUAR") tx.nominal.toLong() else 0L
                        runningBalance += (debit - kredit)
                        combinedList.add(
                            BukuKasRow(
                                tanggal = parseDateOrFallback(tx.tanggal),
                                kategori = tx.kategori,
                                itemKeterangan = tx.keterangan.ifBlank { "Transaksi Kas" },
                                akunKas = tx.sumberDana ?: tx.metodePembayaran,
                                debit = debit,
                                kredit = kredit,
                                saldoBerjalan = runningBalance
                            )
                        )
                    }
                } else {
                    val entries = mutableListOf<Triple<Date, String, Pair<Long, Long>>>()
                    payments.forEach { p ->
                        entries.add(Triple(parseDateOrFallback(p.tanggal), "Pelunasan Invoice - ${p.metode}", Pair(p.jumlah.toLong(), 0L)))
                    }
                    expenses.forEach { e ->
                        entries.add(Triple(parseDateOrFallback(e.tanggal), "Biaya: ${e.kategori} - ${e.keterangan}", Pair(0L, e.jumlah.toLong())))
                    }
                    entries.sortBy { it.first }
                    entries.forEach { (date, desc, amount) ->
                        runningBalance += (amount.first - amount.second)
                        combinedList.add(
                            BukuKasRow(
                                tanggal = date,
                                kategori = if (amount.first > 0) "Penerimaan Kas" else "Pengeluaran Kas",
                                itemKeterangan = desc,
                                akunKas = "Kas Utama",
                                debit = amount.first,
                                kredit = amount.second,
                                saldoBerjalan = runningBalance
                            )
                        )
                    }
                }

                val monthFormatter = SimpleDateFormat("MMMM yyyy", Locale("in", "ID"))
                val rowsByBulan = if (combinedList.isNotEmpty()) {
                    combinedList.groupBy { monthFormatter.format(it.tanggal) }
                } else {
                    mapOf(monthFormatter.format(Date()) to listOf(
                        BukuKasRow(Date(), "Saldo Awal", "Kas Saldo Awal", "Kas Utama", 0L, 0L, 0L)
                    ))
                }

                val file = createExportFile(context, "Buku_Kas_Arus_Kas", periodLabel)
                val neraca = repository.neraca()
                val laporanJurnal = repository.laporanJurnal(startDate, endDate)
                val namaPerusahaan = repository.getCompanyProfile()?.namaPerusahaan ?: "INDOPACK LESTARI"
                FileOutputStream(file).use { out -> ExcelReportExporter.exportBukuKas(rowsByBulan, out, neraca, laporanJurnal, namaPerusahaan) }
                file
            }
            4 -> {
                // Modul 1 Template: Masterlist Order & Analisis HPP BOM
                val products = repository.getAllProductsFlow().first().associateBy { it.kodeBarang }
                val boms = repository.getAllBoms().associateBy { it.kodeBarang }
                // Satu baris = cup + tutupnya (seperti Master List Excel); modal dari biaya nyata, estimasi BOM kalau belum ada
                val invoicesWithDetails = repository.getAllInvoicesWithDetailsInRange(startDate, endDate)
                    .map { it.copy(items = com.gudangku.admin.data.repository.gabungTutupKeCup(it.items)) }
                val biayaNyata = repository.biayaNyataPerBaris(invoicesWithDetails.map { it.invoice.id })

                val rows = mutableListOf<MasterlistHppBomRow>()
                invoicesWithDetails.forEach { invDet ->
                    val inv = invDet.invoice
                    val cust = invDet.customer
                    val dateOrder = parseDateOrFallback(inv.tanggal)
                    val deadlineOrder = parseDateOrFallback(inv.deadlineTanggal ?: inv.tanggal)

                    invDet.items.forEach { itm ->
                        val prod = products[itm.kodeBarang]
                        val bom = boms[itm.kodeBarang]
                        val uomDus = prod?.uomDusToPcs?.takeIf { it > 0 } ?: 1000
                        val jmlDus = (itm.qty / uomDus).coerceAtLeast(1)

                        val mCup = biayaNyata[itm.id]?.cup ?: (if (itm.modalCup > 0) itm.modalCup else (bom?.modalCup ?: (prod?.hargaBeli ?: 0.0)))
                        val mTutup = biayaNyata[itm.id]?.tutup ?: (if (itm.modalTutup > 0) itm.modalTutup else (bom?.modalTutup ?: 0.0))
                        val mSablon = biayaNyata[itm.id]?.sablon ?: (if (itm.modalSablon > 0) itm.modalSablon else (bom?.modalSablon ?: 0.0))
                        val mMarketing = biayaNyata[itm.id]?.marketing ?: (if (itm.feeMarketing > 0) itm.feeMarketing else (bom?.feeMarketing ?: 0.0))
                        val mOngkir = biayaNyata[itm.id]?.ongkir ?: (if (itm.ongkirKirim > 0) itm.ongkirKirim else (bom?.ongkirEst ?: 0.0))
                        val mDiskon = if (itm.diskonItem > 0) itm.diskonItem else (bom?.diskon ?: 0.0)

                        val isItemTutup = itm.itemType == "TUTUP" || itm.namaBarang.contains("Tutup", ignoreCase = true) || itm.namaBarang.contains("Lid", ignoreCase = true)
                        val prodTutup = itm.pairedKodeBarang?.let { products[it] }
                            ?: invDet.items.find { (it.itemType == "TUTUP" || it.namaBarang.contains("Tutup", ignoreCase = true) || it.namaBarang.contains("Lid", ignoreCase = true)) && it.id != itm.id }?.let { products[it.kodeBarang] }

                        val matBody = if (isItemTutup) "" else (prod?.material?.takeIf { it != "-" } ?: "PP")
                        val wrnBody = if (isItemTutup) "" else (prod?.warna?.takeIf { it != "-" } ?: "")

                        val matTutup = if (isItemTutup) {
                            prod?.material?.takeIf { it != "-" } ?: (prod?.namaBarang ?: "")
                        } else {
                            prodTutup?.material?.takeIf { it != "-" } ?: (prodTutup?.namaBarang ?: "")
                        }
                        val wrnTutup = if (isItemTutup) {
                            prod?.warna?.takeIf { it != "-" } ?: ""
                        } else {
                            prodTutup?.warna?.takeIf { it != "-" } ?: ""
                        }

                        val pay1 = (invDet.payments.getOrNull(0)?.jumlah ?: invDet.totalPaid).toLong()
                        val pay2 = (invDet.payments.getOrNull(1)?.jumlah ?: 0.0).toLong()
                        val pay3 = (invDet.payments.getOrNull(2)?.jumlah ?: 0.0).toLong()

                        rows.add(
                            MasterlistHppBomRow(
                                noOrder = inv.nomorInvoice,
                                tanggalOrder = dateOrder,
                                deadline = deadlineOrder,
                                customer = cust?.namaCustomer ?: "-",
                                namaBrand = cust?.namaBisnis ?: cust?.namaCustomer ?: "-",
                                lokasiKota = cust?.lokasi ?: cust?.alamat ?: "-",
                                materialBody = matBody,
                                warnaBody = wrnBody,
                                materialTutup = matTutup,
                                warnaTutup = itm.warnaTutup?.takeIf { it.isNotBlank() && it != "-" } ?: wrnTutup,
                                sizeCup = prod?.ukuran ?: "-",
                                jenisSablon = itm.printSablon?.takeIf { it.isNotBlank() } ?: "Polos",
                                warnaSablon = itm.warnaSablon?.takeIf { it.isNotBlank() && it != "-" } ?: "-",
                                jumlahDus = jmlDus,
                                jumlahQtyPcs = itm.qty,
                                modalCup = mCup.toLong(),
                                modalTutup = mTutup.toLong(),
                                modalSablon = mSablon.toLong(),
                                feeMarketing = mMarketing.toLong(),
                                ongkirEkspedisi = mOngkir.toLong(),
                                diskonItem = mDiskon.toLong(),
                                pilarKustomTambahan = 0L,
                                hargaJualPcs = itm.hargaSatuan.toLong(),
                                statusBayar = invDet.paymentStatus,
                                pembayaran1Dp = pay1,
                                pembayaran2 = pay2,
                                pembayaran3 = pay3,
                                catatanAnalisis = inv.catatan
                            )
                        )
                    }
                }

                com.gudangku.admin.utils.ExcelService.exportMasterlistIndopack(
                    context = context,
                    invoicesWithDetails = invoicesWithDetails,
                    productMap = products,
                    bomMap = boms,
                    periode = periodLabel,
                    biayaNyata = biayaNyata
                )
            }
            5 -> {
                // Modul 6 Template: Restock Barang Masuk
                val movements = db.stockMovementDao().getMovementsInRange(startDate, endDate).filter { it.tipe == "MASUK" }
                val suppliers = db.supplierDao().getAllSuppliers().associateBy { it.id }
                val products = repository.getAllProductsFlow().first().associateBy { it.kodeBarang }

                val rows = movements.map { mov ->
                    val prod = products[mov.kodeBarang]
                    val supp = mov.supplierId?.let { suppliers[it] }
                    val uom = prod?.uomDusToPcs?.takeIf { it > 0 } ?: 1000

                    RestockBarangMasukRow(
                        tanggalMasuk = parseDateOrFallback(mov.tanggal),
                        noPo = mov.referensi,
                        noSuratJalanSupplier = mov.catatan?.takeIf { it.contains("SJ", true) },
                        namaSupplier = supp?.nama ?: "Supplier Utama",
                        daftarBarang = prod?.namaBarang ?: mov.kodeBarang,
                        jumlahDus = (mov.qty / uom).coerceAtLeast(1),
                        jumlahPcs = mov.qty,
                        hargaBeliSatuan = if (mov.hargaSatuan > 0) mov.hargaSatuan.toLong() else (prod?.hargaBeli ?: 0.0).toLong(),
                        metodeBayar = "Transfer BCA",
                        tanggalJatuhTempo = null,
                        sumberDanaKas = "Kas Utama",
                        adminPenerima = "Kepala Gudang"
                    )
                }

                val file = createExportFile(context, "Restock_Barang_Masuk", periodLabel)
                FileOutputStream(file).use { out -> ExcelReportExporter.exportRestockBarangMasuk(rows, out) }
                file
            }
            6 -> {
                // Modul 7 Template: Stock Opname (Audit Fisik vs Sistem)
                val movements = db.stockMovementDao().getMovementsInRange(startDate, endDate).filter { it.tipe == "OPNAME" || it.referensi.contains("OPNAME", true) }
                val products = repository.getAllProductsFlow().first()
                val prodMap = products.associateBy { it.kodeBarang }

                val rows = if (movements.isNotEmpty()) {
                    movements.map { mov ->
                        val prod = prodMap[mov.kodeBarang]
                        StockOpnameRow(
                            tanggalAudit = parseDateOrFallback(mov.tanggal),
                            kodeBarang = mov.kodeBarang,
                            namaBarang = prod?.namaBarang ?: mov.kodeBarang,
                            stokSistemPcs = mov.saldoSetelah - mov.qty,
                            stokFisikPcs = mov.saldoSetelah,
                            hppPerPcs = (prod?.hargaBeli ?: 0.0).toLong(),
                            alasanKeterangan = mov.catatan ?: "Penyesuaian Fisik",
                            petugas = "Tim Auditor Gudang"
                        )
                    }
                } else {
                    val today = Date()
                    products.map { prod ->
                        StockOpnameRow(
                            tanggalAudit = today,
                            kodeBarang = prod.kodeBarang,
                            namaBarang = prod.namaBarang,
                            stokSistemPcs = prod.stockQty,
                            stokFisikPcs = prod.stockQty,
                            hppPerPcs = prod.hargaBeli.toLong(),
                            alasanKeterangan = "Audit Rutin Sesuai Sistem",
                            petugas = "Kepala Gudang"
                        )
                    }
                }

                val file = createExportFile(context, "Stock_Opname", periodLabel)
                FileOutputStream(file).use { out -> ExcelReportExporter.exportStockOpname(rows, out) }
                file
            }
            else -> {
                // 7 (Modul 8 Template): Jadwal & Kinerja Operator Produksi
                val tasks = db.productionTaskDao().getAllTasksFlow().first()
                val filteredTasks = tasks.filter { task ->
                    val tgl = task.deadlineTanggal
                    if (tgl.length >= 10 && startDate.length >= 10 && endDate.length >= 10) {
                        tgl in startDate..endDate
                    } else true
                }

                val targetTasks = if (filteredTasks.isNotEmpty()) filteredTasks else tasks
                val aturan = repository.aturanJadwal(db.companyProfileDao().getCompanyProfile())
                val rows = targetTasks.map { task ->
                    val mulaiStr = task.mulaiTimestamp?.takeIf { it > 0 }?.let { com.gudangku.admin.utils.Formatters.formatTime(it) } ?: "-"
                    val selesaiStr = task.selesaiTimestamp?.takeIf { it > 0 }?.let { com.gudangku.admin.utils.Formatters.formatTime(it) } ?: "-"
                    val screening = if (task.logoBaru) aturan.jamScreenBaru else aturan.jamScreenAda
                    val deadline = com.gudangku.admin.data.repository.tanggalLokal(task.deadlineTanggal)
                    val selesaiTgl = task.selesaiTimestamp?.let { java.time.Instant.ofEpochMilli(it).atZone(java.time.ZoneId.systemDefault()).toLocalDate() }
                    val telat = task.status == "Selesai" && deadline != null && selesaiTgl != null && selesaiTgl > deadline

                    val durasiStr = if (task.mulaiTimestamp != null && task.selesaiTimestamp != null) {
                        com.gudangku.admin.utils.Formatters.formatDuration(task.mulaiTimestamp, task.selesaiTimestamp)
                    } else if (task.status == "Selesai") {
                        "Selesai"
                    } else {
                        "-"
                    }

                    KinerjaOperatorRow(
                        noSpk = task.nomorTask,
                        tanggal = parseDateOrFallback(task.deadlineTanggal),
                        namaOperator = task.operator ?: "-",
                        itemUkuran = task.namaBarang,
                        targetCetakPcs = task.qtyTarget,
                        selesaiPcs = if (task.status == "Selesai") task.qtyTarget else 0,
                        rejectPcs = task.qtyReject,
                        estScreeningJam = screening,
                        estPrintingJam = task.qtyTarget.toDouble() / com.gudangku.admin.utils.JadwalProduksi.kecepatan(task.namaBarang, aturan),
                        jamMulai = mulaiStr,
                        jamSelesai = selesaiStr,
                        durasi = durasiStr,
                        statusTask = when {
                            task.status != "Selesai" -> task.status
                            telat -> "Telat"
                            else -> "Tepat waktu"
                        },
                        alasanTelat = task.alasanTelat.orEmpty()
                    )
                }

                val file = createExportFile(context, "Kinerja_Operator", periodLabel)
                FileOutputStream(file).use { out -> ExcelReportExporter.exportKinerjaOperator(rows, out) }
                file
            }
        }
    }

    private fun createExportFile(context: Context, prefix: String, periodStr: String): File {
        val dir = context.getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS) ?: context.cacheDir
        val safePeriod = periodStr.replace(" ", "_").replace(".", "_").replace("/", "-")
        val fileName = "${prefix}_${safePeriod}_${System.currentTimeMillis()}.xlsx"
        return File(dir, fileName)
    }

    private fun parseDateOrFallback(dateStr: String?, fallback: Date = Date()): Date {
        if (dateStr.isNullOrBlank()) return fallback
        return try {
            SimpleDateFormat("yyyy-MM-dd", Locale.getDefault()).parse(dateStr) ?: fallback
        } catch (_: Exception) {
            fallback
        }
    }

    private fun getDatesForPreset(preset: String): Pair<String, String> {
        val cal = Calendar.getInstance()
        val sdf = SimpleDateFormat("yyyy-MM-dd", Locale.getDefault())
        val today = sdf.format(cal.time)

        return when (preset) {
            "7 Hari Terakhir" -> {
                cal.add(Calendar.DAY_OF_YEAR, -7)
                val start = sdf.format(cal.time)
                Pair(start, today)
            }
            "Bulan Lalu" -> {
                cal.add(Calendar.MONTH, -1)
                cal.set(Calendar.DAY_OF_MONTH, 1)
                val start = sdf.format(cal.time)
                cal.set(Calendar.DAY_OF_MONTH, cal.getActualMaximum(Calendar.DAY_OF_MONTH))
                val end = sdf.format(cal.time)
                Pair(start, end)
            }
            "Bulan Ini" -> {
                cal.set(Calendar.DAY_OF_MONTH, 1)
                val start = sdf.format(cal.time)
                Pair(start, today)
            }
            else -> Pair("2020-01-01", "2030-12-31")
        }
    }
}
