package com.gudangku.admin.ui.components

import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import com.gudangku.admin.data.local.entities.InvoiceEntity

/** Desain sablon yang pernah dipakai customer (terbaru dulu, satu per file). */
fun galeriDesain(invoices: List<InvoiceEntity>): List<InvoiceEntity> =
    invoices.filter { !it.desainPath.isNullOrBlank() }
        .sortedByDescending { it.createdAt }
        .distinctBy { it.desainPath }

/** Path desain bisa URL cloud atau file lokal HP. */
fun modelGambar(path: String): Any = if (path.startsWith("http")) path else java.io.File(path)

/** Deretan thumbnail desain customer; [onPilih] null = hanya lihat. */
@Composable
fun GaleriDesain(daftar: List<InvoiceEntity>, dipilih: String? = null, onPilih: ((String) -> Unit)? = null) {
    LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        items(daftar, key = { it.id }) { inv ->
            val path = inv.desainPath ?: return@items
            Column(
                modifier = Modifier
                    .width(96.dp)
                    .then(if (onPilih != null) Modifier.clickable { onPilih(path) } else Modifier)
            ) {
                AsyncImage(
                    model = modelGambar(path),
                    contentDescription = "Desain ${inv.nomorInvoice}",
                    contentScale = ContentScale.Crop,
                    modifier = Modifier
                        .size(96.dp)
                        .clip(RoundedCornerShape(10.dp))
                        .border(if (path == dipilih) 2.dp else 1.dp, if (path == dipilih) Color(0xFFB61722) else Color(0xFFE5E7EB), RoundedCornerShape(10.dp))
                )
                Text(inv.nomorInvoice, fontSize = 9.sp, maxLines = 1, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Text(inv.tanggal, fontSize = 9.sp, maxLines = 1, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    }
}
