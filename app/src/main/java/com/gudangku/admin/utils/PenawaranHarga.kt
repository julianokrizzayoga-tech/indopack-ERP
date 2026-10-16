package com.gudangku.admin.utils

import com.gudangku.admin.data.repository.InvoiceWithDetails

/**
 * Penawaran harga (Quotation ala Odoo) dari pesanan Draft: dikirim ke customer lewat WA
 * sebelum pesanan dikonfirmasi. Tidak mengubah stok, kas, atau status apa pun.
 */
object PenawaranHarga {

    const val BERLAKU_HARI = 7

    fun buildPesan(d: InvoiceWithDetails, berlakuSampai: String): String = buildString {
        val inv = d.invoice
        appendLine("*PENAWARAN HARGA - INDOPACK LESTARI*")
        d.customer?.let { c ->
            appendLine("Kepada: ${c.namaCustomer}" + (c.namaBisnis?.takeIf { it.isNotBlank() }?.let { " ($it)" } ?: ""))
        }
        appendLine("Ref: ${inv.nomorInvoice}")
        appendLine("--------------------------------")

        // Tutup yang dipasang ke cup ditampilkan di bawah cup-nya
        val lidPasangan = d.items
            .filterNot { it.itemType.equals("TUTUP", ignoreCase = true) }
            .mapNotNull { it.pairedKodeBarang }
            .toSet()
        var no = 0
        for (itm in d.items) {
            if (itm.itemType.equals("TUTUP", ignoreCase = true) && itm.kodeBarang in lidPasangan) continue
            no++
            appendLine("$no. ${itm.namaBarang}")
            appendLine("   ${Formatters.formatNumber(itm.qty)} pcs x ${Formatters.formatRupiah(itm.hargaSatuan)} = ${Formatters.formatRupiah(itm.subtotal)}")
            if (!itm.printSablon.isNullOrBlank() && itm.printSablon != "Polos") {
                val warna = listOfNotNull(itm.warnaSablon, itm.warnaSablon2).filter { it.isNotBlank() && it != "-" }.joinToString(" + ")
                appendLine("   Sablon: ${itm.printSablon}" + if (warna.isNotEmpty()) " ($warna)" else "")
            }
            d.items.firstOrNull { it.kodeBarang == itm.pairedKodeBarang && it.itemType.equals("TUTUP", ignoreCase = true) }?.let { lid ->
                appendLine("   + Tutup ${lid.namaBarang}: ${Formatters.formatNumber(lid.qty)} pcs x ${Formatters.formatRupiah(lid.hargaSatuan)} = ${Formatters.formatRupiah(lid.subtotal)}")
            }
        }

        appendLine("--------------------------------")
        if (inv.diskonNominal > 0) {
            appendLine("Subtotal: ${Formatters.formatRupiah(inv.subtotal)}")
            appendLine("Diskon: -${Formatters.formatRupiah(inv.diskonNominal)}")
        }
        appendLine("*Total: ${Formatters.formatRupiah(inv.totalAkhir)}*")
        if (inv.downPayment > 0) appendLine("DP: ${Formatters.formatRupiah(inv.downPayment)}")
        inv.deadlineTanggal?.takeIf { it.isNotBlank() }?.let { appendLine("Estimasi kirim: $it") }

        val catatan = inv.catatan?.lines()?.map { it.trim() }?.filter { it.isNotEmpty() }.orEmpty()
        if (catatan.isNotEmpty()) {
            appendLine("--------------------------------")
            appendLine("Catatan:")
            catatan.forEachIndexed { i, c -> appendLine("${i + 1}. $c") }
        }
        appendLine("--------------------------------")
        appendLine("Penawaran berlaku sampai $berlakuSampai.")
        append("Balas *OKE* untuk lanjut produksi. Terima kasih.")
    }

    /** Nomor HP Indonesia -> format wa.me (62...). Kosong kalau tidak ada nomor. */
    fun normalisasiNomor(phone: String?): String {
        val digit = phone?.filter { it.isDigit() }.orEmpty()
        return when {
            digit.startsWith("0") -> "62" + digit.substring(1)
            digit.startsWith("8") -> "62$digit"
            else -> digit
        }
    }
}

/** Teks WA penagihan: pengingat satu tagihan & rekap semua tagihan customer. Tujuan transfer = rekening Utama. */
object PengingatTagihan {

    data class Rekening(val bank: String, val nomor: String, val atasNama: String)

    private fun tujuanTransfer(rek: Rekening?) =
        rek?.let { "Pembayaran bisa ditransfer ke ${it.bank} ${it.nomor}" + (if (it.atasNama.isNotBlank()) " a.n. ${it.atasNama}" else "") + "." }

    /** [jatuhTempo] & [hariIni] format yyyy-MM-dd. */
    fun pesanPengingat(pihak: String, keterangan: String, sisa: Double, jatuhTempo: String?, hariIni: String, rekening: Rekening?): String = buildString {
        append("Halo $pihak, kami dari Indopack Lestari ingin mengingatkan tagihan $keterangan sebesar *${Formatters.formatRupiah(sisa)}*")
        when {
            jatuhTempo.isNullOrBlank() -> append(".")
            jatuhTempo < hariIni -> append(", sudah melewati jatuh tempo $jatuhTempo.")
            else -> append(", jatuh tempo $jatuhTempo.")
        }
        tujuanTransfer(rekening)?.let { append("\n$it") }
        append("\nAbaikan pesan ini jika sudah membayar. Terima kasih.")
    }

    /** [tagihan] = (nomor invoice, tanggal, sisa). */
    fun pesanRekap(namaCustomer: String, tagihan: List<Triple<String, String, Double>>, rekening: Rekening?): String = buildString {
        appendLine("*REKAP TAGIHAN - INDOPACK LESTARI*")
        appendLine("Kepada: $namaCustomer")
        appendLine("--------------------------------")
        tagihan.forEachIndexed { i, (nomor, tanggal, sisa) ->
            appendLine("${i + 1}. $nomor ($tanggal): ${Formatters.formatRupiah(sisa)}")
        }
        appendLine("--------------------------------")
        appendLine("*Total belum dibayar: ${Formatters.formatRupiah(tagihan.sumOf { it.third })}*")
        tujuanTransfer(rekening)?.let { appendLine(it) }
        append("Terima kasih.")
    }

    /** Rekening Utama dari Pengaturan > Metode Pembayaran (null kalau belum diisi nomornya). */
    fun rekeningUtama(context: android.content.Context): Rekening? =
        PaymentMethodStore.utama(context)?.takeIf { it.nomorRekening.isNotBlank() }?.let { Rekening(it.nama, it.nomorRekening, it.atasNama) }
}
