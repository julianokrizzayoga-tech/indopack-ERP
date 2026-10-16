package com.gudangku.admin.utils

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.work.*
import com.gudangku.admin.GudangKuApp
import com.gudangku.admin.MainActivity
import com.gudangku.admin.R
import com.gudangku.admin.data.local.entities.ProductionTaskEntity
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.text.SimpleDateFormat
import java.util.*
import java.util.concurrent.TimeUnit

class IndopackAlertWorker(
    private val context: Context,
    workerParams: WorkerParameters
) : CoroutineWorker(context, workerParams) {

    companion object {
        const val CHANNEL_URGENT = "channel_indopack_urgent"
        const val CHANNEL_NORMAL = "channel_indopack_normal"
        private const val WORK_TAG = "indopack_alert_work"

        fun setupPeriodicWork(context: Context) {
            createNotificationChannels(context)

            val constraints = Constraints.Builder()
                .setRequiresBatteryNotLow(false)
                .build()

            val workRequest = PeriodicWorkRequestBuilder<IndopackAlertWorker>(
                20, TimeUnit.MINUTES, // Interval periodik 20 menit
                5, TimeUnit.MINUTES
            )
                .setConstraints(constraints)
                .addTag(WORK_TAG)
                .build()

            WorkManager.getInstance(context).enqueueUniquePeriodicWork(
                WORK_TAG,
                ExistingPeriodicWorkPolicy.KEEP,
                workRequest
            )
        }

        fun triggerImmediateCheck(context: Context) {
            createNotificationChannels(context)
            val workRequest = OneTimeWorkRequestBuilder<IndopackAlertWorker>()
                .addTag("indopack_alert_immediate")
                .build()
            WorkManager.getInstance(context).enqueue(workRequest)
        }

        fun notifyTaskStarted(context: Context, taskName: String, operatorName: String, qty: Int) {
            createNotificationChannels(context)
            val intent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK
            }
            val pendingIntent = PendingIntent.getActivity(
                context, 302, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val notification = NotificationCompat.Builder(context, CHANNEL_URGENT)
                .setSmallIcon(R.drawable.logo_cupprint)
                .setContentTitle("🏭 Produksi Dimulai: $taskName")
                .setContentText("Operator $operatorName sedang memproses $qty PCS.")
                .setStyle(NotificationCompat.BigTextStyle().bigText("Operator $operatorName telah memulai pengerjaan $taskName sebanyak $qty PCS di lini produksi."))
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setContentIntent(pendingIntent)
                .setAutoCancel(true)
                .build()

            try {
                NotificationManagerCompat.from(context).notify(302, notification)
            } catch (e: SecurityException) {
            }
        }

        fun notifyTaskCompleted(context: Context, taskName: String, qty: Int) {
            createNotificationChannels(context)
            val intent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK
            }
            val pendingIntent = PendingIntent.getActivity(
                context, 301, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val notification = NotificationCompat.Builder(context, CHANNEL_NORMAL)
                .setSmallIcon(R.drawable.logo_cupprint)
                .setContentTitle("✅ Produksi Selesai: $taskName")
                .setContentText("Target $qty PCS telah selesai diproduksi & bukti foto tersimpan.")
                .setStyle(NotificationCompat.BigTextStyle().bigText("Pengerjaan $taskName ($qty PCS) telah selesai diproduksi. Bukti foto hasil produksi siap ditinjau oleh Admin."))
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setContentIntent(pendingIntent)
                .setAutoCancel(true)
                .build()

            try {
                NotificationManagerCompat.from(context).notify(301, notification)
            } catch (e: SecurityException) {
            }
        }

        fun createNotificationChannels(context: Context) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val notificationManager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

                val urgentChannel = NotificationChannel(
                    CHANNEL_URGENT,
                    "Peringatan Urgent (Produksi & Stok)",
                    NotificationManager.IMPORTANCE_HIGH
                ).apply {
                    description = "Notifikasi task urgent, deadline mendekati, dan stok habis"
                    enableVibration(true)
                }

                val normalChannel = NotificationChannel(
                    CHANNEL_NORMAL,
                    "Info & Pengingat Piutang",
                    NotificationManager.IMPORTANCE_DEFAULT
                ).apply {
                    description = "Notifikasi stok menipis dan jatuh tempo piutang"
                }

                notificationManager.createNotificationChannel(urgentChannel)
                notificationManager.createNotificationChannel(normalChannel)
            }
        }
    }

    override suspend fun doWork(): Result = withContext(Dispatchers.IO) {
        try {
            val repository = (context.applicationContext as GudangKuApp).repository

            // 1. Cek Task Produksi: DEADLINE MEPET (< 2 Jam) / TERLEWAT & Jadwal Hari Ini
            val activeTasks = repository.getActiveProductionTasks()
            val now = System.currentTimeMillis()

            fun getMinutesToDeadline(t: ProductionTaskEntity): Long? {
                val cleanDate = t.deadlineTanggal.trim()
                val cleanTime = t.deadlineJam.trim().ifBlank { "17:00" }
                val formats = listOf("yyyy-MM-dd HH:mm", "dd/MM/yyyy HH:mm")
                for (fmt in formats) {
                    try {
                        val sdf = SimpleDateFormat(fmt, Locale.getDefault())
                        sdf.isLenient = false
                        val d = sdf.parse("$cleanDate $cleanTime")
                        if (d != null) return (d.time - now) / (60 * 1000)
                    } catch (_: Exception) {}
                }
                return null
            }

            // Task yang mepet (< 120 menit menuju deadline jam)
            val mepetTasks = activeTasks.mapNotNull { t ->
                val mins = getMinutesToDeadline(t)
                if (mins != null && mins in 0..120) Pair(t, mins) else null
            }.sortedBy { it.second }

            // Task yang terlewat batas jam (overdue dalam 4 jam terakhir)
            val overdueTasks = activeTasks.mapNotNull { t ->
                val mins = getMinutesToDeadline(t)
                if (mins != null && mins in -240..-1) Pair(t, mins) else null
            }.sortedByDescending { it.second }

            if (mepetTasks.isNotEmpty()) {
                val (t, mins) = mepetTasks.first()
                val sisaWaktuStr = if (mins <= 1) "Kurang dari 1 menit!" else if (mins < 60) "$mins menit lagi!" else "${mins / 60} jam ${mins % 60} menit lagi!"
                val title = if (mins <= 30) "🚨 DEADLINE SANGAT MEPET: ${t.namaBarang}" else "⏰ WAKTU MEPET: ${t.namaBarang}"
                val body = "Sisa waktu: $sisaWaktuStr (Batas: ${t.deadlineJam} WIB). Target ${t.qtyTarget} Pcs. Segera tuntaskan produksi!"
                showNotification(203, title, body, isUrgent = true)
            } else if (overdueTasks.isNotEmpty()) {
                val (t, mins) = overdueTasks.first()
                val lewatMins = -mins
                val lewatStr = if (lewatMins < 60) "$lewatMins menit" else "${lewatMins / 60} jam"
                val title = "⚠️ PRODUKSI MELEWATI DEADLINE!"
                val body = "Task ${t.namaBarang} (${t.qtyTarget} Pcs) telah melewati target pukul ${t.deadlineJam} WIB ($lewatStr yang lalu). Periksa kendala!"
                showNotification(204, title, body, isUrgent = true)
            } else {
                val todayIso = Formatters.getCurrentDateStr()
                val todayIndo = SimpleDateFormat("dd/MM/yyyy", Locale.getDefault()).format(Date())

                val todayTasks = activeTasks.filter { t ->
                    val dl = t.deadlineTanggal.trim()
                    dl == todayIso || dl == todayIndo
                }
                val urgentTasks = activeTasks.filter { it.urgency.equals("Urgent", ignoreCase = true) }

                if (todayTasks.isNotEmpty()) {
                    val count = todayTasks.size
                    val firstItems = todayTasks.take(2).joinToString(", ") { "${it.namaBarang} (${it.qtyTarget} Pcs)" }
                    val extra = if (count > 2) " +${count - 2} task lain" else ""
                    val title = "⚡ Jadwal Produksi Hari Ini ($count Task)"
                    val body = "$firstItems$extra dijadwalkan selesai hari ini. Periksa antrean mesin!"
                    showNotification(201, title, body, isUrgent = true)
                } else if (urgentTasks.isNotEmpty()) {
                    val count = urgentTasks.size
                    val title = "⚠️ Task Produksi URGENT ($count Task)"
                    val body = "Ada $count antrean produksi prioritas tinggi yang belum selesai."
                    showNotification(202, title, body, isUrgent = true)
                }
            }

            // 2. Cek Stok Menipis / Di Bawah Reorder Point
            val lowStockProducts = repository.getLowStockProducts()
            if (lowStockProducts.isNotEmpty()) {
                val countHabis = lowStockProducts.count { it.stockQty <= 0 }
                val title = if (countHabis > 0) "⚠️ PERHATIAN: $countHabis Barang Habis!" else "📦 Stok Gudang Menipis"
                val body = "Ada ${lowStockProducts.size} item mendekati atau di bawah batas reorder. Periksa stok untuk restock."
                showNotification(101, title, body, countHabis > 0)
            }

            // 3. Cek Deadline Pengiriman Invoice (HARI H & H-3)
            val allInvoices = repository.getAllInvoices()
            val activeInvoices = allInvoices.filter {
                !it.statusPesanan.equals("Selesai", ignoreCase = true) &&
                !it.statusPesanan.equals("Batal", ignoreCase = true) &&
                !it.statusPesanan.equals("Dibatalkan", ignoreCase = true) &&
                !it.deadlineTanggal.isNullOrBlank()
            }

            val todayShipments = mutableListOf<com.gudangku.admin.data.local.entities.InvoiceEntity>()
            val h3Shipments = mutableListOf<com.gudangku.admin.data.local.entities.InvoiceEntity>()

            for (inv in activeInvoices) {
                val days = Formatters.getDaysUntilDeadline(inv.deadlineTanggal) ?: continue
                if (days <= 0) {
                    todayShipments.add(inv)
                } else if (days in 1..3) {
                    h3Shipments.add(inv)
                }
            }

            if (todayShipments.isNotEmpty()) {
                val count = todayShipments.size
                val invNames = todayShipments.take(2).joinToString(", ") { it.nomorInvoice }
                val extra = if (count > 2) " (+${count - 2} pesanan lain)" else ""
                val title = "🚨 PENGIRIMAN HARI INI ($count Pesanan)"
                val body = "Invoice $invNames$extra harus dikirim hari ini. Pastikan barang siap dan resi/surat jalan terbit!"
                showNotification(401, title, body, isUrgent = true)
            } else if (h3Shipments.isNotEmpty()) {
                val count = h3Shipments.size
                val invNames = h3Shipments.take(2).joinToString(", ") { it.nomorInvoice }
                val extra = if (count > 2) " (+${count - 2} pesanan lain)" else ""
                val title = "⏳ PENGINGAT H-3 PENGIRIMAN ($count Pesanan)"
                val body = "Invoice $invNames$extra dijadwalkan kirim dalam 1-3 hari ke depan. Pastikan cetak sablon & packing siap."
                showNotification(402, title, body, isUrgent = false)
            }

            // 4. Jatuh tempo: utang yang harus segera dibayar & piutang customer yang sudah lewat
            val jt = repository.ringkasanJatuhTempo()
            if (jt.hutangJumlah > 0) {
                showNotification(
                    501,
                    "💸 Utang jatuh tempo (${jt.hutangJumlah})",
                    "Total ${Formatters.formatRupiah(jt.hutangTotal)} jatuh tempo dalam 2 hari atau sudah lewat. Cek tab Hutang Piutang.",
                    isUrgent = true
                )
            }
            if (jt.piutangJumlah > 0) {
                showNotification(
                    502,
                    "📌 Piutang lewat jatuh tempo (${jt.piutangJumlah})",
                    "Total ${Formatters.formatRupiah(jt.piutangTotal)} belum dibayar customer. Kirim pengingat lewat tombol Ingatkan WA.",
                    isUrgent = true
                )
            }

            Result.success()
        } catch (e: Exception) {
            Result.retry()
        }
    }

    private fun showNotification(id: Int, title: String, message: String, isUrgent: Boolean) {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK
        }
        val pendingIntent = PendingIntent.getActivity(
            context, id, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val channelId = if (isUrgent) CHANNEL_URGENT else CHANNEL_NORMAL
        val notification = NotificationCompat.Builder(context, channelId)
            .setSmallIcon(R.drawable.logo_cupprint)
            .setContentTitle(title)
            .setContentText(message)
            .setStyle(NotificationCompat.BigTextStyle().bigText(message))
            .setPriority(if (isUrgent) NotificationCompat.PRIORITY_HIGH else NotificationCompat.PRIORITY_DEFAULT)
            .setContentIntent(pendingIntent)
            .setAutoCancel(true)
            .build()

        try {
            NotificationManagerCompat.from(context).notify(id, notification)
        } catch (e: SecurityException) {
            // Permission POST_NOTIFICATIONS belum diberikan di Android 13+
        }
    }
}
