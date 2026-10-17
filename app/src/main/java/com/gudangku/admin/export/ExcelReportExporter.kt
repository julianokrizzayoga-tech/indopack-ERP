package com.gudangku.admin.export

import com.gudangku.admin.utils.ExcelStyleHelper
import org.apache.poi.ss.usermodel.CellStyle
import org.apache.poi.ss.usermodel.HorizontalAlignment
import org.apache.poi.xssf.usermodel.XSSFWorkbook
import java.io.OutputStream
import java.text.SimpleDateFormat
import java.util.Locale

/**
 * Export 8 modul laporan Excel. Setiap fungsi berdiri sendiri, dipanggil
 * sesuai kebutuhan fitur masing-masing (tombol "Export" di tiap
 * screen). Semua pakai ExcelStyleHelper supaya formatnya konsisten:
 * polos (tanpa fill warna), header bold + border, freeze pane, kolom
 * auto-resize, format Rupiah/tanggal/qty konsisten, TANPA baris judul
 * laporan di atas tabel (header kolom langsung di baris pertama).
 */
object ExcelReportExporter {

    private val dateFmt = SimpleDateFormat("dd/MM/yyyy", Locale("in", "ID"))

    // ============ MODUL 1: Masterlist Order & Analisis HPP BOM ============
    fun exportMasterlistHppBom(rows: List<MasterlistHppBomRow>, out: OutputStream) {
        XSSFWorkbook().use { wb ->
            val sheet = wb.createSheet("Masterlist HPP BOM")
            val columns = listOf(
                "No", "No. Order/Invoice", "Tanggal Order", "Deadline", "Tahun", "Bulan",
                "Customer", "Nama Brand/Kafe", "Lokasi/Kota",
                "Material Body", "Warna Body", "Material Tutup", "Warna Tutup",
                "Size Cup", "Jenis Sablon", "Warna Sablon", "Jml Dus", "Jml Qty Pcs",
                "Modal Cup", "Modal Tutup", "Modal Sablon", "Fee Marketing",
                "Ongkir Ekspedisi", "Diskon Item", "Pilar Kustom Tambahan",
                "Total HPP/Pcs", "Total HPP/Dus", "Total Modal Orderan",
                "Harga Jual/Pcs", "Harga Jual/Dus", "Omset Orderan",
                "Profit/Pcs", "Total Profit Orderan", "Margin (%)",
                "Status Bayar", "Pembayaran 1 (DP)", "Pembayaran 2", "Pembayaran 3", "Sisa Piutang",
                "Catatan Analisis",
            )
            ExcelStyleHelper.writeHeader(sheet, columns, wb, headerRowIndex = 1)

            val textS = ExcelStyleHelper.textStyle(wb)
            val centerS = ExcelStyleHelper.textStyle(wb, HorizontalAlignment.CENTER)
            val rupiahS = ExcelStyleHelper.rupiahStyle(wb)
            val qtyS = ExcelStyleHelper.qtyStyle(wb)
            val dateS = ExcelStyleHelper.dateStyle(wb)
            val pctS = ExcelStyleHelper.percentStyle(wb)
            val cal = java.util.Calendar.getInstance()

            rows.forEachIndexed { idx, r ->
                val row = sheet.createRow(idx + 2)
                row.heightInPoints = 22f
                cal.time = r.tanggalOrder
                var c = 0
                fun qty(v: Number) = row.createCell(c++).apply { setCellValue(v.toDouble()); setCellStyle(qtyS) }
                fun text(v: String) = row.createCell(c++).apply { setCellValue(v); setCellStyle(textS) }
                fun date(v: java.util.Date) = row.createCell(c++).apply { setCellValue(v); setCellStyle(dateS) }
                fun rupiah(v: Long) = row.createCell(c++).apply { setCellValue(v.toDouble()); setCellStyle(rupiahS) }
                fun pct(v: Double) = row.createCell(c++).apply { setCellValue(v); setCellStyle(pctS) }

                qty(idx + 1)
                text(r.noOrder)
                date(r.tanggalOrder)
                date(r.deadline)
                qty(cal.get(java.util.Calendar.YEAR))
                text(SimpleDateFormat("MMMM", Locale("in", "ID")).format(r.tanggalOrder))
                text(r.customer)
                text(r.namaBrand)
                text(r.lokasiKota)
                text(r.materialBody.takeIf { it != "-" } ?: "")
                text(r.warnaBody.takeIf { it != "-" } ?: "")
                text(r.materialTutup.takeIf { it != "-" } ?: "")
                text(r.warnaTutup.takeIf { it != "-" } ?: "")
                text(r.sizeCup)
                text(r.jenisSablon)
                text(r.warnaSablon.takeIf { it != "-" } ?: "")
                qty(r.jumlahDus)
                qty(r.jumlahQtyPcs)
                rupiah(r.modalCup)
                rupiah(r.modalTutup)
                rupiah(r.modalSablon)
                rupiah(r.feeMarketing)
                rupiah(r.ongkirEkspedisi)
                rupiah(r.diskonItem)
                rupiah(r.pilarKustomTambahan)
                rupiah(r.totalHppPerPcs)
                rupiah(r.totalHppPerDus)
                rupiah(r.totalModalOrderan)
                rupiah(r.hargaJualPcs)
                rupiah(r.hargaJualDus)
                rupiah(r.omsetOrderan)
                rupiah(r.profitPerPcs)
                rupiah(r.totalProfitOrderan)
                pct(r.marginPersen)
                text(r.statusBayar)
                rupiah(r.pembayaran1Dp)
                rupiah(r.pembayaran2)
                rupiah(r.pembayaran3)
                rupiah(r.sisaPiutang)
                text(r.catatanAnalisis ?: "-")
            }

            if (rows.isNotEmpty()) {
                ExcelStyleHelper.writeTotalRow(
                    sheet, wb, totalRowIndex = rows.size + 2,
                    firstDataRow = 2, lastDataRow = rows.size + 1,
                    labelColumn = 1,
                    qtyColumns = setOf(16, 17),
                    rupiahColumns = setOf(27, 30, 32, 35, 36, 37, 38)
                )
            }

            ExcelStyleHelper.autosizeColumns(sheet, columns.size)
            wb.write(out)
        }
    }

    // ============ MODUL 2: Rekap Mutasi Stok Gudang ============
    fun exportRekapMutasiStok(rows: List<RekapMutasiStokRow>, out: OutputStream) {
        XSSFWorkbook().use { wb ->
            val sheet = wb.createSheet("Rekap Mutasi Stok")
            val columns = listOf(
                "Kode Barang", "Nama Barang", "Kategori", "Distributor", "Stok Awal", "Total Masuk",
                "Total Keluar", "Stok Akhir", "Harga Beli (Modal)", "Total Valuasi Modal",
                "Harga Jual", "Potensi Omset", "Potensi Margin",
            )
            ExcelStyleHelper.writeHeader(sheet, columns, wb)

            val textS = ExcelStyleHelper.textStyle(wb)
            val qtyS = ExcelStyleHelper.qtyStyle(wb)
            val rupiahS = ExcelStyleHelper.rupiahStyle(wb)

            rows.forEachIndexed { idx, r ->
                val row = sheet.createRow(idx + 2)
                row.heightInPoints = 22f
                row.createCell(0).apply { setCellValue(r.kodeBarang); setCellStyle(textS) }
                row.createCell(1).apply { setCellValue(r.namaBarang); setCellStyle(textS) }
                row.createCell(2).apply { setCellValue(r.kategori); setCellStyle(textS) }
                row.createCell(3).apply { setCellValue(r.distributor); setCellStyle(textS) }
                row.createCell(4).apply { setCellValue(r.stokAwal.toDouble()); setCellStyle(qtyS) }
                row.createCell(5).apply { setCellValue(r.totalMasuk.toDouble()); setCellStyle(qtyS) }
                row.createCell(6).apply { setCellValue(r.totalKeluar.toDouble()); setCellStyle(qtyS) }
                row.createCell(7).apply { setCellValue(r.stokAkhir.toDouble()); setCellStyle(qtyS) }
                row.createCell(8).apply { setCellValue(r.hargaBeli.toDouble()); setCellStyle(rupiahS) }
                row.createCell(9).apply { setCellValue(r.totalValuasiModal.toDouble()); setCellStyle(rupiahS) }
                row.createCell(10).apply { setCellValue(r.hargaJual.toDouble()); setCellStyle(rupiahS) }
                row.createCell(11).apply { setCellValue(r.totalPotensiOmset.toDouble()); setCellStyle(rupiahS) }
                row.createCell(12).apply { setCellValue(r.potensiMargin.toDouble()); setCellStyle(rupiahS) }
            }

            if (rows.isNotEmpty()) {
                ExcelStyleHelper.writeTotalRow(
                    sheet, wb, totalRowIndex = rows.size + 2,
                    firstDataRow = 2, lastDataRow = rows.size + 1,
                    labelColumn = 1,
                    qtyColumns = setOf(4, 5, 6, 7),
                    rupiahColumns = setOf(9, 11, 12),
                )
            }
            ExcelStyleHelper.autosizeColumns(sheet, columns.size)
            wb.write(out)
        }
    }

    // ============ MODUL 3: Kartu Stok ============
    fun exportKartuStok(rows: List<KartuStokRow>, out: OutputStream) {
        XSSFWorkbook().use { wb ->
            val sheet = wb.createSheet("Kartu Stok")
            val columns = listOf(
                "Tanggal & Waktu", "Kode Barang", "Nama Barang", "Tipe Mutasi", "Qty",
                "Harga Beli", "Total Modal", "Harga Jual", "Total Nilai Jual",
                "Supplier/Asal", "Customer/Tujuan", "No. Dokumen Ref", "Keterangan", "Saldo Berjalan",
            )
            ExcelStyleHelper.writeHeader(sheet, columns, wb)

            val textS = ExcelStyleHelper.textStyle(wb)
            val qtyS = ExcelStyleHelper.qtyStyle(wb)
            val rupiahS = ExcelStyleHelper.rupiahStyle(wb)
            val dateTimeFmt = SimpleDateFormat("dd/MM/yyyy HH:mm", Locale("in", "ID"))

            rows.forEachIndexed { idx, r ->
                val row = sheet.createRow(idx + 2)
                row.heightInPoints = 22f
                row.createCell(0).apply { setCellValue(dateTimeFmt.format(r.tanggalWaktu)); setCellStyle(textS) }
                row.createCell(1).apply { setCellValue(r.kodeBarang); setCellStyle(textS) }
                row.createCell(2).apply { setCellValue(r.namaBarang); setCellStyle(textS) }
                row.createCell(3).apply { setCellValue(r.tipeMutasi); setCellStyle(textS) }
                row.createCell(4).apply { setCellValue(r.qty.toDouble()); setCellStyle(qtyS) }
                row.createCell(5).apply { setCellValue(r.hargaBeli.toDouble()); setCellStyle(rupiahS) }
                row.createCell(6).apply { setCellValue(r.totalNilaiModal.toDouble()); setCellStyle(rupiahS) }
                row.createCell(7).apply { setCellValue(r.hargaJual.toDouble()); setCellStyle(rupiahS) }
                row.createCell(8).apply { setCellValue(r.totalNilaiJual.toDouble()); setCellStyle(rupiahS) }
                row.createCell(9).apply { setCellValue(r.supplierAsal ?: "-"); setCellStyle(textS) }
                row.createCell(10).apply { setCellValue(r.customerTujuan ?: "-"); setCellStyle(textS) }
                row.createCell(11).apply { setCellValue(r.noDokumenRef ?: "-"); setCellStyle(textS) }
                row.createCell(12).apply { setCellValue(r.keterangan ?: "-"); setCellStyle(textS) }
                row.createCell(13).apply { setCellValue(r.saldoBerjalan.toDouble()); setCellStyle(qtyS) }
            }

            if (rows.isNotEmpty()) {
                ExcelStyleHelper.writeTotalRow(
                    sheet, wb, totalRowIndex = rows.size + 2,
                    firstDataRow = 2, lastDataRow = rows.size + 1,
                    labelColumn = 2,
                    qtyColumns = setOf(4),
                    rupiahColumns = setOf(6, 8),
                )
            }
            ExcelStyleHelper.autosizeColumns(sheet, columns.size)
            wb.write(out)
        }
    }

    // ============ MODUL 4: Master Katalog Barang ============
    fun exportMasterKatalogBarang(rows: List<MasterKatalogBarangRow>, out: OutputStream) {
        XSSFWorkbook().use { wb ->
            val sheet = wb.createSheet("Master Katalog Barang")
            val columns = listOf(
                "No", "Kode Barang", "Nama Barang", "Kategori", "Merk", "Material",
                "Bottom Type", "Model", "Ukuran", "Warna", "Rasio UOM (Dus:Pcs)",
                "Harga Beli", "Harga Jual", "Stok Dus", "Stok Pcs", "Reorder Point",
                "Status Stok", "Total Valuasi",
            )
            ExcelStyleHelper.writeHeader(sheet, columns, wb)

            val textS = ExcelStyleHelper.textStyle(wb)
            val qtyS = ExcelStyleHelper.qtyStyle(wb)
            val rupiahS = ExcelStyleHelper.rupiahStyle(wb)

            rows.forEachIndexed { idx, r ->
                val row = sheet.createRow(idx + 2)
                row.heightInPoints = 22f
                var c = 0
                row.createCell(c++).apply { setCellValue((idx + 1).toDouble()); setCellStyle(qtyS) }
                row.createCell(c++).apply { setCellValue(r.kodeBarang); setCellStyle(textS) }
                row.createCell(c++).apply { setCellValue(r.namaBarang); setCellStyle(textS) }
                row.createCell(c++).apply { setCellValue(r.kategori); setCellStyle(textS) }
                row.createCell(c++).apply { setCellValue(r.merk ?: "-"); setCellStyle(textS) }
                row.createCell(c++).apply { setCellValue(r.materialBahan); setCellStyle(textS) }
                row.createCell(c++).apply { setCellValue(r.bottomType ?: "-"); setCellStyle(textS) }
                row.createCell(c++).apply { setCellValue(r.model); setCellStyle(textS) }
                row.createCell(c++).apply { setCellValue(r.ukuran); setCellStyle(textS) }
                row.createCell(c++).apply { setCellValue(r.warna); setCellStyle(textS) }
                row.createCell(c++).apply { setCellValue(r.rasioUom); setCellStyle(textS) }
                row.createCell(c++).apply { setCellValue(r.hargaBeli.toDouble()); setCellStyle(rupiahS) }
                row.createCell(c++).apply { setCellValue(r.hargaJual.toDouble()); setCellStyle(rupiahS) }
                row.createCell(c++).apply { setCellValue(r.stokDus.toDouble()); setCellStyle(qtyS) }
                row.createCell(c++).apply { setCellValue(r.stokPcs.toDouble()); setCellStyle(qtyS) }
                row.createCell(c++).apply { setCellValue(r.reorderPoint.toDouble()); setCellStyle(qtyS) }

                val statusStyle = if (r.statusStok.equals("Habis", true) || r.statusStok.equals("Menipis", true))
                    ExcelStyleHelper.warningStyle(wb, HorizontalAlignment.CENTER) else
                    ExcelStyleHelper.textStyle(wb, HorizontalAlignment.CENTER)
                row.createCell(c++).apply { setCellValue(r.statusStok); setCellStyle(statusStyle) }
                row.createCell(c++).apply { setCellValue(r.totalValuasi.toDouble()); setCellStyle(rupiahS) }
            }

            if (rows.isNotEmpty()) {
                ExcelStyleHelper.writeTotalRow(
                    sheet, wb, totalRowIndex = rows.size + 2,
                    firstDataRow = 2, lastDataRow = rows.size + 1,
                    labelColumn = 2,
                    qtyColumns = setOf(13, 14),
                    rupiahColumns = setOf(17)
                )
            }

            ExcelStyleHelper.autosizeColumns(sheet, columns.size)
            wb.write(out)
        }
    }

    // ============ MODUL 5: Buku Kas & Arus Kas (1 sheet per bulan) ============
    /** Sheet laporan keuangan dari jurnal (format standar akuntan): laba rugi, neraca, neraca saldo, jurnal umum, buku besar, cek. */
    private fun tulisLaporanJurnal(wb: XSSFWorkbook, lj: com.gudangku.admin.data.repository.LaporanJurnal) {
        val textS = ExcelStyleHelper.textStyle(wb)
        val rupiahS = ExcelStyleHelper.rupiahStyle(wb)
        fun tulis(sheet: org.apache.poi.ss.usermodel.Sheet, r: Int, vararg nilai: Any?) {
            val row = sheet.createRow(r)
            nilai.forEachIndexed { i, v ->
                row.createCell(i).apply {
                    when (v) {
                        is Double -> { setCellValue(v); setCellStyle(rupiahS) }
                        null -> setCellStyle(textS)
                        else -> { setCellValue(v.toString()); setCellStyle(textS) }
                    }
                }
            }
        }
        val lap = lj.laporan
        val namaAkun = com.gudangku.admin.data.repository.Akun.NAMA

        wb.createSheet("Laba Rugi").let { sh ->
            ExcelStyleHelper.writeHeader(sh, listOf("Akun", "Nama Akun", "Nilai"), wb)
            var r = 2
            tulis(sh, r++, "Periode", "${lap.dari} s/d ${lap.sampai}", null)
            lap.labaRugi.filter { it.akun.startsWith("4") }.forEach { tulis(sh, r++, it.akun, it.nama, -it.saldo) }
            tulis(sh, r++, "", "TOTAL PENDAPATAN", lap.pendapatan)
            lap.labaRugi.filter { it.akun.first() in '5'..'9' }.forEach { tulis(sh, r++, it.akun, it.nama, it.saldo) }
            tulis(sh, r++, "", "TOTAL BEBAN", lap.beban)
            tulis(sh, r, "", "LABA BERSIH", lap.labaPeriode)
            ExcelStyleHelper.autosizeColumns(sh, 3)
        }

        wb.createSheet("Neraca").let { sh ->
            ExcelStyleHelper.writeHeader(sh, listOf("Akun", "Nama Akun", "Nilai"), wb)
            var r = 2
            tulis(sh, r++, "Per tanggal", lap.sampai, null)
            lap.neracaSaldo.filter { it.akun.startsWith("1") }.forEach { tulis(sh, r++, it.akun, it.nama, it.saldo) }
            tulis(sh, r++, "", "TOTAL ASET", lap.aset)
            lap.neracaSaldo.filter { it.akun.startsWith("2") }.forEach { tulis(sh, r++, it.akun, it.nama, -it.saldo) }
            tulis(sh, r++, "", "TOTAL KEWAJIBAN", lap.kewajiban)
            lap.neracaSaldo.filter { it.akun.startsWith("3") }.forEach { tulis(sh, r++, it.akun, it.nama, -it.saldo) }
            tulis(sh, r++, "", "Laba ditahan & laba berjalan", lap.labaDitahan)
            tulis(sh, r++, "", "TOTAL EKUITAS", lap.ekuitas + lap.labaDitahan)
            tulis(sh, r, "", "TOTAL KEWAJIBAN + EKUITAS", lap.kewajiban + lap.ekuitas + lap.labaDitahan)
            ExcelStyleHelper.autosizeColumns(sh, 3)
        }

        wb.createSheet("Neraca Saldo").let { sh ->
            ExcelStyleHelper.writeHeader(sh, listOf("Akun", "Nama Akun", "Debit", "Kredit", "Saldo"), wb)
            var r = 2
            lap.neracaSaldo.forEach { tulis(sh, r++, it.akun, it.nama, it.debit, it.kredit, it.saldo) }
            tulis(sh, r, "", "TOTAL", lap.neracaSaldo.sumOf { it.debit }, lap.neracaSaldo.sumOf { it.kredit }, lap.neracaSaldo.sumOf { it.saldo })
            ExcelStyleHelper.autosizeColumns(sh, 5)
        }

        wb.createSheet("Jurnal Umum").let { sh ->
            ExcelStyleHelper.writeHeader(sh, listOf("Tanggal", "No Jurnal", "Referensi", "Keterangan", "Akun", "Nama Akun", "Debit", "Kredit"), wb)
            var r = 2
            for (j in lj.jurnal) {
                for (b in j.baris) {
                    tulis(sh, r++, j.jurnal.tanggal, j.jurnal.id, j.jurnal.referensi, j.jurnal.keterangan, b.akun, namaAkun[b.akun] ?: b.akun, b.debit, b.kredit)
                }
            }
            ExcelStyleHelper.autosizeColumns(sh, 8)
        }

        wb.createSheet("Buku Besar").let { sh ->
            ExcelStyleHelper.writeHeader(sh, listOf("Akun", "Tanggal", "No Jurnal", "Keterangan", "Debit", "Kredit", "Saldo"), wb)
            var r = 2
            val perAkun = lj.jurnal.flatMap { j -> j.baris.map { j.jurnal to it } }.groupBy { it.second.akun }
            for (akun in (perAkun.keys + lj.saldoAwal.keys).toSortedSet()) {
                var saldo = lj.saldoAwal[akun] ?: 0.0
                tulis(sh, r++, "$akun ${namaAkun[akun] ?: ""}", lap.dari, "", "Saldo awal", null, null, saldo)
                for ((j, b) in perAkun[akun].orEmpty().sortedBy { it.first.tanggal }) {
                    saldo += b.debit - b.kredit
                    tulis(sh, r++, akun, j.tanggal, j.id, j.keterangan, b.debit, b.kredit, saldo)
                }
            }
            ExcelStyleHelper.autosizeColumns(sh, 7)
        }

        wb.createSheet("Cek Konsistensi").let { sh ->
            ExcelStyleHelper.writeHeader(sh, listOf("Pemeriksaan", "Menurut Jurnal", "Menurut Data", "Selisih", "Status", "Catatan"), wb)
            var r = 2
            lj.cek.forEach { tulis(sh, r++, it.nama, it.menurutJurnal, it.menurutData, it.selisih, if (it.cocok) "Cocok" else "PERIKSA", it.catatan) }
            ExcelStyleHelper.autosizeColumns(sh, 6)
        }
    }

    fun exportBukuKas(
        rowsByBulan: Map<String, List<BukuKasRow>>,
        out: OutputStream,
        neraca: com.gudangku.admin.data.repository.Neraca? = null,
        laporanJurnal: com.gudangku.admin.data.repository.LaporanJurnal? = null
    ) {
        XSSFWorkbook().use { wb ->
            laporanJurnal?.let { tulisLaporanJurnal(wb, it) }
            // Neraca sederhana per hari ini: Aset = Utang + Ekuitas
            neraca?.let { n ->
                val sheet = wb.createSheet("Neraca")
                ExcelStyleHelper.writeHeader(sheet, listOf("Pos", "Nilai"), wb)
                val textS = ExcelStyleHelper.textStyle(wb)
                val rupiahS = ExcelStyleHelper.rupiahStyle(wb)
                listOf(
                    "ASET: Kas & Bank" to n.kas,
                    "ASET: Piutang Customer" to n.piutang,
                    "ASET: Persediaan (FIFO)" to n.persediaan,
                    "TOTAL ASET" to n.totalAset,
                    "KEWAJIBAN: Utang" to n.utang,
                    "EKUITAS: Modal Disetor" to n.modalDisetor,
                    "EKUITAS: Laba Ditahan" to n.labaDitahan,
                    "TOTAL KEWAJIBAN + EKUITAS" to (n.utang + n.ekuitas)
                ).forEachIndexed { idx, (pos, nilai) ->
                    val row = sheet.createRow(idx + 2)
                    row.createCell(0).apply { setCellValue(pos); setCellStyle(textS) }
                    row.createCell(1).apply { setCellValue(nilai); setCellStyle(rupiahS) }
                }
                ExcelStyleHelper.autosizeColumns(sheet, 2)
            }
            // Ringkasan per bulan: laba kas tanpa modal (Setoran / Pengembalian Modal) & tanpa pindah dana antar rekening
            run {
                val sheet = wb.createSheet("Ringkasan")
                val kolom = listOf("Bulan", "Saldo Awal", "Pendapatan", "Biaya", "Laba Kas", "Modal Masuk", "Modal Keluar / Bagi Hasil", "Saldo Akhir")
                ExcelStyleHelper.writeHeader(sheet, kolom, wb)
                val textS = ExcelStyleHelper.textStyle(wb)
                val rupiahS = ExcelStyleHelper.rupiahStyle(wb)
                rowsByBulan.entries.forEachIndexed { idx, (bulan, rows) ->
                    val transaksi = rows.filter { it.kategori != "Saldo Awal" }
                    val laba = transaksi.filter { com.gudangku.admin.data.repository.dihitungDiLaba(it.kategori) }
                    val ekuitas = transaksi.filter { it.kategori in com.gudangku.admin.data.repository.KATEGORI_EKUITAS }
                    val pendapatan = laba.sumOf { it.debit }
                    val biaya = laba.sumOf { it.kredit }
                    val nilai = listOf(
                        rows.firstOrNull { it.kategori == "Saldo Awal" }?.saldoBerjalan ?: 0L,
                        pendapatan, biaya, pendapatan - biaya,
                        ekuitas.sumOf { it.debit }, ekuitas.sumOf { it.kredit },
                        rows.lastOrNull()?.saldoBerjalan ?: 0L
                    )
                    val row = sheet.createRow(idx + 2)
                    row.createCell(0).apply { setCellValue(bulan); setCellStyle(textS) }
                    nilai.forEachIndexed { i, v -> row.createCell(i + 1).apply { setCellValue(v.toDouble()); setCellStyle(rupiahS) } }
                }
                ExcelStyleHelper.autosizeColumns(sheet, kolom.size)
            }

            val columns = listOf("Tanggal", "Kategori", "Item/Keterangan", "Akun Kas", "Debit", "Kredit", "Saldo Berjalan")
            rowsByBulan.forEach { (namaBulan, rows) ->
                val sheet = wb.createSheet(namaBulan.take(31))
                ExcelStyleHelper.writeHeader(sheet, columns, wb)

                val textS = ExcelStyleHelper.textStyle(wb)
                val rupiahS = ExcelStyleHelper.rupiahStyle(wb)
                val dateS = ExcelStyleHelper.dateStyle(wb)

                rows.forEachIndexed { idx, r ->
                    val row = sheet.createRow(idx + 2)
                    row.heightInPoints = 22f
                    row.createCell(0).apply { setCellValue(r.tanggal); setCellStyle(dateS) }
                    row.createCell(1).apply { setCellValue(r.kategori); setCellStyle(textS) }
                    row.createCell(2).apply { setCellValue(r.itemKeterangan); setCellStyle(textS) }
                    row.createCell(3).apply { setCellValue(r.akunKas); setCellStyle(textS) }
                    row.createCell(4).apply { setCellValue(r.debit.toDouble()); setCellStyle(rupiahS) }
                    row.createCell(5).apply { setCellValue(r.kredit.toDouble()); setCellStyle(rupiahS) }
                    row.createCell(6).apply { setCellValue(r.saldoBerjalan.toDouble()); setCellStyle(rupiahS) }
                }

                if (rows.isNotEmpty()) {
                    ExcelStyleHelper.writeTotalRow(
                        sheet, wb, totalRowIndex = rows.size + 2,
                        firstDataRow = 2, lastDataRow = rows.size + 1,
                        labelColumn = 1, rupiahColumns = setOf(4, 5),
                    )
                }
                ExcelStyleHelper.autosizeColumns(sheet, columns.size)
            }
            wb.write(out)
        }
    }

    // ============ MODUL 6: Restock Barang Masuk ============
    fun exportRestockBarangMasuk(rows: List<RestockBarangMasukRow>, out: OutputStream) {
        XSSFWorkbook().use { wb ->
            val sheet = wb.createSheet("Restock Barang Masuk")
            val columns = listOf(
                "Tanggal Masuk", "No. PO", "No. SJ Supplier", "Nama Supplier",
                "Daftar Barang", "Jml Dus", "Jml Pcs", "Harga Beli Satuan",
                "Total Tagihan", "Metode Bayar", "Tgl Jatuh Tempo", "Sumber Dana Kas",
                "Admin/Penerima",
            )
            ExcelStyleHelper.writeHeader(sheet, columns, wb)

            val textS = ExcelStyleHelper.textStyle(wb)
            val qtyS = ExcelStyleHelper.qtyStyle(wb)
            val rupiahS = ExcelStyleHelper.rupiahStyle(wb)
            val dateS = ExcelStyleHelper.dateStyle(wb)

            rows.forEachIndexed { idx, r ->
                val row = sheet.createRow(idx + 2)
                row.heightInPoints = 22f
                row.createCell(0).apply { setCellValue(r.tanggalMasuk); setCellStyle(dateS) }
                row.createCell(1).apply { setCellValue(r.noPo); setCellStyle(textS) }
                row.createCell(2).apply { setCellValue(r.noSuratJalanSupplier ?: "-"); setCellStyle(textS) }
                row.createCell(3).apply { setCellValue(r.namaSupplier); setCellStyle(textS) }
                row.createCell(4).apply { setCellValue(r.daftarBarang); setCellStyle(textS) }
                row.createCell(5).apply { setCellValue(r.jumlahDus.toDouble()); setCellStyle(qtyS) }
                row.createCell(6).apply { setCellValue(r.jumlahPcs.toDouble()); setCellStyle(qtyS) }
                row.createCell(7).apply { setCellValue(r.hargaBeliSatuan.toDouble()); setCellStyle(rupiahS) }
                row.createCell(8).apply { setCellValue(r.totalTagihan.toDouble()); setCellStyle(rupiahS) }
                row.createCell(9).apply { setCellValue(r.metodeBayar); setCellStyle(textS) }
                val tempoCell = row.createCell(10)
                if (r.tanggalJatuhTempo != null) { tempoCell.setCellValue(r.tanggalJatuhTempo); tempoCell.setCellStyle(dateS) }
                else { tempoCell.setCellValue("-"); tempoCell.setCellStyle(textS) }
                row.createCell(11).apply { setCellValue(r.sumberDanaKas ?: "-"); setCellStyle(textS) }
                row.createCell(12).apply { setCellValue(r.adminPenerima); setCellStyle(textS) }
            }

            if (rows.isNotEmpty()) {
                ExcelStyleHelper.writeTotalRow(
                    sheet, wb, totalRowIndex = rows.size + 2,
                    firstDataRow = 2, lastDataRow = rows.size + 1,
                    labelColumn = 3,
                    qtyColumns = setOf(5, 6),
                    rupiahColumns = setOf(8)
                )
            }

            ExcelStyleHelper.autosizeColumns(sheet, columns.size)
            wb.write(out)
        }
    }

    // ============ MODUL 7: Stock Opname ============
    fun exportStockOpname(rows: List<StockOpnameRow>, out: OutputStream) {
        XSSFWorkbook().use { wb ->
            val sheet = wb.createSheet("Stock Opname")
            val columns = listOf(
                "Tanggal Audit", "Kode Barang", "Nama Barang", "Stok Sistem (Pcs)",
                "Stok Fisik (Pcs)", "Selisih", "HPP/Pcs", "Dampak Finansial (Rp)",
                "Alasan/Keterangan", "Petugas",
            )
            ExcelStyleHelper.writeHeader(sheet, columns, wb)

            val textS = ExcelStyleHelper.textStyle(wb)
            val qtyS = ExcelStyleHelper.qtyStyle(wb)
            val rupiahS = ExcelStyleHelper.rupiahStyle(wb)
            val dateS = ExcelStyleHelper.dateStyle(wb)
            val warnS = ExcelStyleHelper.warningStyle(wb)

            rows.forEachIndexed { idx, r ->
                val row = sheet.createRow(idx + 2)
                row.heightInPoints = 22f
                row.createCell(0).apply { setCellValue(r.tanggalAudit); setCellStyle(dateS) }
                row.createCell(1).apply { setCellValue(r.kodeBarang); setCellStyle(textS) }
                row.createCell(2).apply { setCellValue(r.namaBarang); setCellStyle(textS) }
                row.createCell(3).apply { setCellValue(r.stokSistemPcs.toDouble()); setCellStyle(qtyS) }
                row.createCell(4).apply { setCellValue(r.stokFisikPcs.toDouble()); setCellStyle(qtyS) }
                row.createCell(5).apply { setCellValue(r.selisih.toDouble()); setCellStyle(if (r.selisih < 0) warnS else qtyS) }
                row.createCell(6).apply { setCellValue(r.hppPerPcs.toDouble()); setCellStyle(rupiahS) }
                row.createCell(7).apply { setCellValue(r.dampakFinansial.toDouble()); setCellStyle(if (r.dampakFinansial < 0) warnS else rupiahS) }
                row.createCell(8).apply { setCellValue(r.alasanKeterangan ?: "-"); setCellStyle(textS) }
                row.createCell(9).apply { setCellValue(r.petugas); setCellStyle(textS) }
            }

            if (rows.isNotEmpty()) {
                ExcelStyleHelper.writeTotalRow(
                    sheet, wb, totalRowIndex = rows.size + 2,
                    firstDataRow = 2, lastDataRow = rows.size + 1,
                    labelColumn = 2,
                    qtyColumns = setOf(3, 4, 5),
                    rupiahColumns = setOf(7)
                )
            }

            ExcelStyleHelper.autosizeColumns(sheet, columns.size)
            wb.write(out)
        }
    }

    // ============ MODUL 8: Jadwal & Kinerja Operator Produksi ============
    fun exportKinerjaOperator(rows: List<KinerjaOperatorRow>, out: OutputStream) {
        XSSFWorkbook().use { wb ->
            val sheet = wb.createSheet("Kinerja Operator")
            val columns = listOf(
                "No. SPK", "Tanggal", "Nama Operator", "No. Mesin", "Item & Ukuran",
                "Warna Tinta", "Target Cetak (Pcs)", "Selesai (Pcs)", "Jam Mulai",
                "Jam Selesai", "Durasi", "Status Task",
            )
            ExcelStyleHelper.writeHeader(sheet, columns, wb)

            val textS = ExcelStyleHelper.textStyle(wb)
            val qtyS = ExcelStyleHelper.qtyStyle(wb)
            val dateS = ExcelStyleHelper.dateStyle(wb)
            val centerS = ExcelStyleHelper.textStyle(wb, HorizontalAlignment.CENTER)

            rows.forEachIndexed { idx, r ->
                val row = sheet.createRow(idx + 2)
                row.heightInPoints = 22f
                row.createCell(0).apply { setCellValue(r.noSpk); setCellStyle(textS) }
                row.createCell(1).apply { setCellValue(r.tanggal); setCellStyle(dateS) }
                row.createCell(2).apply { setCellValue(r.namaOperator); setCellStyle(textS) }
                row.createCell(3).apply { setCellValue(r.noMesin); setCellStyle(textS) }
                row.createCell(4).apply { setCellValue(r.itemUkuran); setCellStyle(textS) }
                row.createCell(5).apply { setCellValue(r.warnaTinta); setCellStyle(textS) }
                row.createCell(6).apply { setCellValue(r.targetCetakPcs.toDouble()); setCellStyle(qtyS) }
                row.createCell(7).apply { setCellValue(r.selesaiPcs.toDouble()); setCellStyle(qtyS) }
                row.createCell(8).apply { setCellValue(r.jamMulai); setCellStyle(centerS) }
                row.createCell(9).apply { setCellValue(r.jamSelesai); setCellStyle(centerS) }
                row.createCell(10).apply { setCellValue(r.durasi); setCellStyle(centerS) }
                row.createCell(11).apply { setCellValue(r.statusTask); setCellStyle(centerS) }
            }

            if (rows.isNotEmpty()) {
                ExcelStyleHelper.writeTotalRow(
                    sheet, wb, totalRowIndex = rows.size + 2,
                    firstDataRow = 2, lastDataRow = rows.size + 1,
                    labelColumn = 0,
                    qtyColumns = setOf(6, 7)
                )
            }

            ExcelStyleHelper.autosizeColumns(sheet, columns.size)
            wb.write(out)
        }
    }
}
