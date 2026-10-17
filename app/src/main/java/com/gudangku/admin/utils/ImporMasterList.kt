package com.gudangku.admin.utils

import org.apache.poi.ss.usermodel.DataFormatter
import org.apache.poi.ss.usermodel.WorkbookFactory
import java.io.InputStream

/**
 * Baca customer dari Excel Master List lama (sheet yang punya header "Customer", opsional "Lokasi").
 * Hanya customer yang diambil; order lama tidak dijadikan invoice supaya stok, produksi & jurnal tidak berubah.
 */
object ImporMasterList {
    data class CustomerLama(val nama: String, val lokasi: String?)

    fun bacaCustomer(input: InputStream): List<CustomerLama> {
        val fmt = DataFormatter()
        val hasil = linkedMapOf<String, CustomerLama>()
        WorkbookFactory.create(input).use { wb ->
            for (sheet in wb) {
                // Header bisa di baris mana saja di 10 baris pertama
                val header = (0..minOf(10, sheet.lastRowNum)).mapNotNull { sheet.getRow(it) }.firstOrNull { row ->
                    row.any { fmt.formatCellValue(it).trim().equals("Customer", ignoreCase = true) }
                } ?: continue
                val kolom = header.associate { fmt.formatCellValue(it).trim().lowercase() to it.columnIndex }
                val kNama = kolom["customer"] ?: continue
                val kLokasi = kolom["lokasi"]
                for (r in header.rowNum + 1..sheet.lastRowNum) {
                    val row = sheet.getRow(r) ?: continue
                    val nama = fmt.formatCellValue(row.getCell(kNama)).trim()
                    if (nama.isBlank() || nama.equals("Customer", ignoreCase = true)) continue
                    val lokasi = kLokasi?.let { fmt.formatCellValue(row.getCell(it)).trim() }?.ifBlank { null }
                    hasil.putIfAbsent(nama.lowercase(), CustomerLama(nama, lokasi))
                }
            }
        }
        return hasil.values.toList()
    }
}
