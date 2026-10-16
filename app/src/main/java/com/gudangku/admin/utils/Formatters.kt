package com.gudangku.admin.utils

import java.text.DecimalFormat
import java.text.DecimalFormatSymbols
import java.text.SimpleDateFormat
import java.util.*

object Formatters {

    fun formatRupiah(amount: Double): String {
        val symbols = DecimalFormatSymbols(Locale("id", "ID")).apply {
            groupingSeparator = '.'
            decimalSeparator = ','
        }
        val formatter = DecimalFormat("#,##0", symbols)
        return "Rp " + formatter.format(amount)
    }

    fun formatCurrency(amount: Number): String = formatRupiah(amount.toDouble())

    fun formatNumber(number: Number): String {
        val symbols = DecimalFormatSymbols(Locale("id", "ID")).apply {
            groupingSeparator = '.'
        }
        val formatter = DecimalFormat("#,##0", symbols)
        return formatter.format(number)
    }

    /**
     * Memformat string input angka menjadi bertitik ribuan secara live (misal: "1000000" -> "1.000.000").
     * Aman dari karakter non-digit dan mencegah crash pada angka besar.
     */
    fun formatInputRibuan(input: String): String {
        val cleanDigits = input.filter { it.isDigit() }
        if (cleanDigits.isEmpty()) return ""
        val parsed = cleanDigits.toLongOrNull() ?: return cleanDigits
        val symbols = DecimalFormatSymbols(Locale("id", "ID")).apply {
            groupingSeparator = '.'
        }
        val formatter = DecimalFormat("#,##0", symbols)
        return formatter.format(parsed)
    }

    /**
     * Membersihkan string berformat ribuan bertitik menjadi Double murni (misal: "1.000.000" -> 1000000.0).
     */
    fun parseInputRibuan(input: String): Double {
        val cleanDigits = input.filter { it.isDigit() }
        return cleanDigits.toDoubleOrNull() ?: 0.0
    }

    data class PackagingBreakdown(
        val dus: Int,
        val slop: Int,
        val pcs: Int
    ) {
        fun toDisplayString(): String = "$dus Dus, $slop Slop, $pcs Pcs"
    }

    /**
     * Konversi stok gudang: 1 Dus = [dusToPcs] Pcs (default 1000), 1 Slop = 50 Pcs.
     * Contoh: 12.550 Pcs -> 12 Dus, 11 Slop, 0 Pcs.
     */
    fun breakdownPackaging(qty: Int, dusToPcs: Int = 1000, slopToPcs: Int = 50): PackagingBreakdown {
        val safeQty = qty.coerceAtLeast(0)
        val dusDiv = if (dusToPcs > 0) dusToPcs else 1000
        val slopDiv = if (slopToPcs > 0) slopToPcs else 50
        val dus = safeQty / dusDiv
        val remainder = safeQty % dusDiv
        val slop = remainder / slopDiv
        val pcs = remainder % slopDiv
        return PackagingBreakdown(dus, slop, pcs)
    }

    fun formatPackaging(qty: Int, dusToPcs: Int = 1000, slopToPcs: Int = 50): String {
        return breakdownPackaging(qty, dusToPcs, slopToPcs).toDisplayString()
    }

    fun needsOwnerApproval(
        nominal: Double,
        diskonPersen: Double = 0.0,
        thresholdNominal: Double = 5_000_000.0,
        thresholdDiskon: Double = 15.0
    ): Boolean {
        return nominal >= thresholdNominal || diskonPersen >= thresholdDiskon
    }

    /** Margin (dari harga jual) di bawah batas ini wajib persetujuan Owner. */
    const val MARGIN_MIN_PERSEN = 10.0

    /** margin = (jual - modal) / jual; null kalau belum ada penjualan atau modal belum diisi. */
    fun marginPersen(pendapatan: Double, modal: Double): Double? =
        if (pendapatan <= 0.0 || modal <= 0.0) null else (pendapatan - modal) / pendapatan * 100.0

    fun marginTier(persen: Double): String = when {
        persen < MARGIN_MIN_PERSEN -> "PERLU ACC OWNER"
        persen < 15.0 -> "TIPIS"
        persen <= 25.0 -> "NORMAL"
        else -> "BAGUS"
    }

    /** Fee marketing (% dari harga jual) bertingkat menurut nilai pesanan, sesuai tabel Sheet1 Pencatatan Bulanan. */
    fun feeMarketingPersen(hargaJual: Double): Double = when {
        hargaJual < 2_500_000.0 -> 6.0
        hargaJual <= 5_000_000.0 -> 5.0
        hargaJual <= 10_000_000.0 -> 4.0
        hargaJual <= 25_000_000.0 -> 3.0
        else -> 2.0
    }

    fun getCurrentDateStr(): String {
        val sdf = SimpleDateFormat("yyyy-MM-dd", Locale.getDefault())
        return sdf.format(Date())
    }

    fun getCurrentDateTimeStr(): String {
        val sdf = SimpleDateFormat("yyyy-MM-dd HH:mm", Locale.getDefault())
        return sdf.format(Date())
    }

    fun formatDateIndo(dateStr: String): String {
        return try {
            val parser = SimpleDateFormat("yyyy-MM-dd", Locale.getDefault())
            val date = parser.parse(dateStr) ?: return dateStr
            val formatter = SimpleDateFormat("dd MMMM yyyy", Locale("id", "ID"))
            formatter.format(date)
        } catch (e: Exception) {
            dateStr
        }
    }

    fun formatDateShortIndo(dateStr: String): String {
        return try {
            val parser = SimpleDateFormat("yyyy-MM-dd", Locale.getDefault())
            val date = parser.parse(dateStr) ?: return dateStr
            val formatter = SimpleDateFormat("dd MMM yyyy", Locale("id", "ID"))
            formatter.format(date)
        } catch (e: Exception) {
            dateStr
        }
    }

    private val SATUAN = arrayOf(
        "", "Satu", "Dua", "Tiga", "Empat", "Lima", "Enam", "Tujuh", "Delapan", "Sembilan", "Sepuluh", "Sebelas"
    )

    fun terbilang(nilai: Long): String {
        val n = Math.abs(nilai)
        return when {
            n < 12 -> SATUAN[n.toInt()]
            n < 20 -> terbilang(n - 10) + " Belas"
            n < 100 -> terbilang(n / 10) + " Puluh " + terbilang(n % 10)
            n < 200 -> "Seratus " + terbilang(n - 100)
            n < 1000 -> terbilang(n / 100) + " Ratus " + terbilang(n % 100)
            n < 2000 -> "Seribu " + terbilang(n - 1000)
            n < 1000000 -> terbilang(n / 1000) + " Ribu " + terbilang(n % 1000)
            n < 1000000000 -> terbilang(n / 1000000) + " Juta " + terbilang(n % 1000000)
            n < 1000000000000L -> terbilang(n / 1000000000L) + " Miliar " + terbilang(n % 1000000000L)
            else -> terbilang(n / 1000000000000L) + " Triliun " + terbilang(n % 1000000000000L)
        }.replace("\\s+".toRegex(), " ").trim()
    }

    fun formatTerbilangRupiah(amount: Double): String {
        val roundVal = Math.round(amount)
        if (roundVal == 0L) return "Nol Rupiah"
        return terbilang(roundVal) + " Rupiah"
    }

    /**
     * Mengecek apakah deadline sudah mendekati (urgent) atau sudah lewat (overdue).
     * @param deadlineTanggal format tanggal "dd/MM/yyyy", boleh null/kosong.
     * @param hDayThreshold jumlah hari ambang batas dianggap "urgent" (default H-2).
     * @return true jika deadline sudah lewat atau tersisa <= hDayThreshold hari.
     */
    fun isDeadlineUrgentOrOverdue(deadlineTanggal: String?, hDayThreshold: Int = 2): Boolean {
        val days = getDaysUntilDeadline(deadlineTanggal) ?: return false
        return days <= hDayThreshold
    }

    /**
     * Menghitung sisa hari menuju deadline (kalender hari, 0 = Hari H, <0 = lewat tenggat, >0 = H-x).
     */
    fun getDaysUntilDeadline(deadlineTanggal: String?): Int? {
        if (deadlineTanggal.isNullOrBlank()) return null
        return try {
            val clean = deadlineTanggal.trim()
            val formats = listOf("dd/MM/yyyy", "yyyy-MM-dd")
            for (fmt in formats) {
                try {
                    val sdf = SimpleDateFormat(fmt, Locale.getDefault()).apply { isLenient = false }
                    val d = sdf.parse(clean) ?: continue
                    val targetCal = Calendar.getInstance().apply {
                        time = d
                        set(Calendar.HOUR_OF_DAY, 0)
                        set(Calendar.MINUTE, 0)
                        set(Calendar.SECOND, 0)
                        set(Calendar.MILLISECOND, 0)
                    }
                    val todayCal = Calendar.getInstance().apply {
                        set(Calendar.HOUR_OF_DAY, 0)
                        set(Calendar.MINUTE, 0)
                        set(Calendar.SECOND, 0)
                        set(Calendar.MILLISECOND, 0)
                    }
                    val diffMillis = targetCal.timeInMillis - todayCal.timeInMillis
                    return (diffMillis / (1000 * 60 * 60 * 24)).toInt()
                } catch (_: Exception) {}
            }
            null
        } catch (_: Exception) {
            null
        }
    }

    fun formatTime(timestamp: Long?): String {
        if (timestamp == null || timestamp <= 0) return "-"
        val sdf = SimpleDateFormat("HH:mm", Locale.getDefault())
        return sdf.format(Date(timestamp))
    }

    fun formatDuration(startMillis: Long?, endMillis: Long? = System.currentTimeMillis()): String {
        if (startMillis == null || startMillis <= 0) return "-"
        val end = endMillis ?: System.currentTimeMillis()
        val diffMillis = (end - startMillis).coerceAtLeast(0)
        val minutes = diffMillis / (1000 * 60)
        val hours = minutes / 60
        val remMinutes = minutes % 60
        return if (hours > 0) {
            "${hours}j ${remMinutes}m"
        } else {
            "${minutes} menit"
        }
    }
}