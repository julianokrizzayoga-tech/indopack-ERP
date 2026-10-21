package com.gudangku.admin.sync

import android.util.Log
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.ListenerRegistration
import com.google.firebase.firestore.SetOptions
import com.gudangku.admin.data.local.AppDatabase
import com.gudangku.admin.data.local.entities.*
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.withContext

/**
 * FirestoreSyncManager
 * Bertanggung jawab melakukan sinkronisasi data 2 arah antara Room Database lokal
 * dan Cloud Firestore (indopack-lestari).
 *
 * Mendukung mode Offline-First:
 * - Menulis ke Room lokal secara instan
 * - Mengunggah perubahan ke Firestore
 * - Mendengarkan perubahan dari perangkat lain secara real-time via SnapshotListener
 */
object FirestoreSyncManager {
    private const val TAG = "FirestoreSyncManager"

    private val firestore by lazy {
        FirebaseFirestore.getInstance()
    }

    private val listeners = mutableListOf<ListenerRegistration>()

    /**
     * Ambil urutan nomor dokumen berikutnya dari server (transaksi Firestore di system/nomor_<kunci>).
     * [minimal] = urutan terbesar di HP ini, supaya penghitung baru tidak mulai dari 1.
     * null kalau offline / gagal: pemanggil memakai nomor lokal.
     */
    suspend fun ambilUrutanNomor(kunci: String, minimal: Int): Int? = try {
        kotlinx.coroutines.withTimeoutOrNull(5_000) {
            val ref = firestore.collection("system").document("nomor_$kunci")
            firestore.runTransaction { tx ->
                val berikut = maxOf(tx.get(ref).getLong("seq")?.toInt() ?: 0, minimal) + 1
                tx.set(ref, mapOf("seq" to berikut))
                berikut
            }.await()
        }
    } catch (e: Exception) {
        Log.w(TAG, "Nomor dari server gagal, pakai nomor lokal: ${e.message}")
        null
    }
    @Volatile
    private var isListening = false

    // Flag untuk menghindari loop tak berujung saat menulis dari listener remote ke Room
    @Volatile
    var isApplyingRemoteChanges = false

    /**
     * Memulai pemantauan real-time untuk perubahan dari perangkat lain.
     */
    fun startRealtimeSync(database: AppDatabase, scope: CoroutineScope) {
        if (isListening) return
        isListening = true
        com.gudangku.admin.GudangKuApp.instance.getSharedPreferences("indopack_sync_prefs", android.content.Context.MODE_PRIVATE).let { prefs ->
            if (!prefs.contains("first_sync_timestamp")) prefs.edit().putLong("first_sync_timestamp", System.currentTimeMillis()).apply()
        }
        Log.d(TAG, "Memulai Realtime Firestore Sync Listener...")

        try {
            // 1. Listen Products
            val regProduct = firestore.collection("products").addSnapshotListener { snapshot, error ->
                if (error != null || snapshot == null) return@addSnapshotListener
                scope.launch(Dispatchers.IO) {
                    try {
                        isApplyingRemoteChanges = true
                        for (doc in snapshot.documentChanges) {
                            val data = doc.document.data
                            val kode = doc.document.id
                            val entity = ProductEntity(
                                kodeBarang = kode,
                                namaBarang = data["namaBarang"] as? String ?: "",
                                merk = data["merk"] as? String ?: "Indopack",
                                material = data["material"] as? String ?: "PP",
                                bottomType = data["bottomType"] as? String ?: "Flat",
                                model = data["model"] as? String ?: "-",
                                ukuran = data["ukuran"] as? String ?: "-",
                                warna = data["warna"] as? String ?: "BENING",
                                harga = (data["harga"] as? Number)?.toDouble() ?: 0.0,
                                stockQty = (data["stockQty"] as? Number)?.toInt() ?: 0,
                                kategori = data["kategori"] as? String ?: "BODY",
                                unit = data["unit"] as? String ?: "PCS",
                                reorderPoint = (data["reorderPoint"] as? Number)?.toInt() ?: 1000,
                                stokMaks = (data["stokMaks"] as? Number)?.toInt() ?: 0,
                                areaCetak = data["areaCetak"] as? String,
                                hargaBeli = (data["hargaBeli"] as? Number)?.toDouble() ?: 0.0,
                                hargaJual = (data["hargaJual"] as? Number)?.toDouble() ?: 0.0,
                                isHargaBeliEstimasi = data["isHargaBeliEstimasi"] as? Boolean ?: false,
                                uomDusToPcs = (data["uomDusToPcs"] as? Number)?.toInt() ?: 1000,
                                moq = (data["moq"] as? Number)?.toInt() ?: if ((data["kategori"] as? String).equals("TUTUP", ignoreCase = true)) 0 else 1000,

                                isArchived = data["isArchived"] as? Boolean ?: false,
                                updatedAt = (data["updatedAt"] as? Number)?.toLong() ?: System.currentTimeMillis()
                            )
                            database.productDao().insertProduct(
                        // Dokumen lama tanpa field isArchived tidak boleh memulihkan barang yang diarsip lokal
                        if (data.containsKey("isArchived")) entity.withStokSinkron(database)
                        else entity.withStokSinkron(database).copy(isArchived = database.productDao().getProductByKode(entity.kodeBarang)?.isArchived ?: false)
                    )
                        }
                    } catch (e: Exception) {
                        Log.e(TAG, "Error sync products: ${e.message}")
                    } finally {
                        isApplyingRemoteChanges = false
                    }
                }
            }
            listeners.add(regProduct)

            // 2. Listen Invoices
            val regInvoice = firestore.collection("invoices").addSnapshotListener { snapshot, error ->
                if (error != null || snapshot == null) return@addSnapshotListener
                scope.launch(Dispatchers.IO) {
                    try {
                        isApplyingRemoteChanges = true
                        for (doc in snapshot.documentChanges) {
                            val data = doc.document.data
                            if (doc.type == com.google.firebase.firestore.DocumentChange.Type.REMOVED) {
                                // Hanya draft yang boleh dihapus; invoice lain tidak pernah dihapus dari cloud
                                database.invoiceDao().getInvoiceById(doc.document.id)
                                    ?.takeIf { it.statusApproval == "Draft" }
                                    ?.let {
                                        database.invoiceItemDao().deleteItemsByInvoice(it.id)
                                        database.invoiceDao().deleteInvoice(it)
                                    }
                                continue
                            }
                            val entity = InvoiceEntity(
                                id = doc.document.id,
                                nomorInvoice = data["nomorInvoice"] as? String ?: "",
                                tanggal = data["tanggal"] as? String ?: "",
                                customerId = data["customerId"] as? String ?: "",
                                subtotal = (data["subtotal"] as? Number)?.toDouble() ?: 0.0,
                                diskonPersen = (data["diskonPersen"] as? Number)?.toDouble() ?: 0.0,
                                diskonNominal = (data["diskonNominal"] as? Number)?.toDouble() ?: 0.0,
                                downPayment = (data["downPayment"] as? Number)?.toDouble() ?: 0.0,
                                totalAkhir = (data["totalAkhir"] as? Number)?.toDouble() ?: 0.0,
                                statusPesanan = data["statusPesanan"] as? String ?: "Diproses",
                                catatan = data["catatan"] as? String,
                                deadlineTanggal = data["deadlineTanggal"] as? String,
                                jamDibutuhkan = data["jamDibutuhkan"] as? String ?: "17:00",
                                invoicePdfPath = data["invoicePdfPath"] as? String,
                                statusApproval = data["statusApproval"] as? String ?: "Disetujui",
                                alasanPenolakan = data["alasanPenolakan"] as? String,
                                desainPath = data["desainPath"] as? String,
                                alamatKirim = data["alamatKirim"] as? String,
                                marketing = data["marketing"] as? String,
                                createdAt = (data["createdAt"] as? Number)?.toLong() ?: System.currentTimeMillis()
                            )
                            database.invoiceDao().insertInvoice(entity.withPaymentFieldsFrom(data, database.invoiceDao().getInvoiceById(entity.id)))
                        }
                    } catch (e: Exception) {
                        Log.e(TAG, "Error sync invoices: ${e.message}")
                    } finally {
                        isApplyingRemoteChanges = false
                    }
                }
            }
            listeners.add(regInvoice)

            // 3. Listen Invoice Items
            val regInvoiceItems = firestore.collection("invoice_items").addSnapshotListener { snapshot, error ->
                if (error != null || snapshot == null) return@addSnapshotListener
                scope.launch(Dispatchers.IO) {
                    try {
                        isApplyingRemoteChanges = true
                        for (doc in snapshot.documentChanges) {
                            val data = doc.document.data
                            val entity = InvoiceItemEntity(
                                id = doc.document.id,
                                invoiceId = data["invoiceId"] as? String ?: "",
                                no = (data["no"] as? Number)?.toInt() ?: 1,
                                kodeBarang = data["kodeBarang"] as? String ?: "",
                                namaBarang = data["namaBarang"] as? String ?: "",
                                qty = (data["qty"] as? Number)?.toInt() ?: 1000,
                                unit = data["unit"] as? String ?: "PCS",
                                hargaSatuan = (data["hargaSatuan"] as? Number)?.toDouble() ?: 0.0,
                                subtotal = (data["subtotal"] as? Number)?.toDouble() ?: 0.0,
                                printSablon = data["printSablon"] as? String,
                                warnaSablon = data["warnaSablon"] as? String,
                                warnaSablon2 = data["warnaSablon2"] as? String,
                                warnaTutup = data["warnaTutup"] as? String,
                                qtyTutup = (data["qtyTutup"] as? Number)?.toInt() ?: 0,
                                pairedKodeBarang = data["pairedKodeBarang"] as? String,
                                itemType = data["itemType"] as? String ?: "BODY"
                            )
                            database.invoiceItemDao().insertItems(listOf(entity.withModalFrom(data, database.invoiceItemDao().getItemById(entity.id))))
                        }
                    } catch (e: Exception) {
                        Log.e(TAG, "Error sync invoice_items: ${e.message}")
                    } finally {
                        isApplyingRemoteChanges = false
                    }
                }
            }
            listeners.add(regInvoiceItems)

            // 4. Listen Payments
            val regPayments = firestore.collection("payments").addSnapshotListener { snapshot, error ->
                if (error != null || snapshot == null) return@addSnapshotListener
                scope.launch(Dispatchers.IO) {
                    try {
                        isApplyingRemoteChanges = true
                        for (doc in snapshot.documentChanges) {
                            val data = doc.document.data
                            val entity = PaymentEntity(
                                id = doc.document.id,
                                invoiceId = data["invoiceId"] as? String ?: "",
                                tanggal = data["tanggal"] as? String ?: "",
                                jumlah = (data["jumlah"] as? Number)?.toDouble() ?: 0.0,
                                metode = data["metode"] as? String ?: "Transfer Bank BCA",
                                catatan = data["catatan"] as? String,
                                buktiPath = data["buktiPath"] as? String,
                                createdAt = (data["createdAt"] as? Number)?.toLong() ?: System.currentTimeMillis()
                            )
                            database.paymentDao().insertPayment(entity)
                        }
                    } catch (e: Exception) {
                        Log.e(TAG, "Error sync payments: ${e.message}")
                    } finally {
                        isApplyingRemoteChanges = false
                    }
                }
            }
            listeners.add(regPayments)

            // 5. Listen Surat Jalan
            val regSuratJalan = firestore.collection("surat_jalan").addSnapshotListener { snapshot, error ->
                if (error != null || snapshot == null) return@addSnapshotListener
                scope.launch(Dispatchers.IO) {
                    try {
                        isApplyingRemoteChanges = true
                        for (doc in snapshot.documentChanges) {
                            val data = doc.document.data
                            val entity = SuratJalanEntity(
                                id = doc.document.id,
                                nomorSuratJalan = data["nomorSuratJalan"] as? String ?: "",
                                invoiceId = data["invoiceId"] as? String ?: "",
                                tanggal = data["tanggal"] as? String ?: "",
                                jamDatang = data["jamDatang"] as? String,
                                jamKeluar = data["jamKeluar"] as? String,
                                namaKurir = data["namaKurir"] as? String,
                                catatan = data["catatan"] as? String ?: "CLOSED",
                                namaPenerima = data["namaPenerima"] as? String,
                                namaKepalaGudang = data["namaKepalaGudang"] as? String ?: "Kepala Gudang Indopack",
                                createdAt = (data["createdAt"] as? Number)?.toLong() ?: System.currentTimeMillis()
                            )
                            database.suratJalanDao().insertSuratJalan(entity)
                        }
                    } catch (e: Exception) {
                        Log.e(TAG, "Error sync surat_jalan: ${e.message}")
                    } finally {
                        isApplyingRemoteChanges = false
                    }
                }
            }
            listeners.add(regSuratJalan)

            // 6. Listen Cashflow Transactions
            val regCashflow = firestore.collection("cashflow_transactions").addSnapshotListener { snapshot, error ->
                if (error != null || snapshot == null) return@addSnapshotListener
                scope.launch(Dispatchers.IO) {
                    try {
                        isApplyingRemoteChanges = true
                        for (doc in snapshot.documentChanges) {
                            val data = doc.document.data
                            val entity = CashflowTransactionEntity(
                                id = doc.document.id,
                                tanggal = data["tanggal"] as? String ?: "",
                                timestamp = (data["timestamp"] as? Number)?.toLong() ?: System.currentTimeMillis(),
                                nominal = (data["nominal"] as? Number)?.toDouble() ?: 0.0,
                                kategori = data["kategori"] as? String ?: "",
                                tipe = data["tipe"] as? String ?: "MASUK",
                                metodePembayaran = data["metodePembayaran"] as? String ?: "Transfer Bank",
                                sumberDana = data["sumberDana"] as? String,
                                keterangan = data["keterangan"] as? String ?: "",
                                buktiPath = data["buktiPath"] as? String,
                                invoiceId = data["invoiceId"] as? String,
                                statusApproval = data["statusApproval"] as? String ?: "Disetujui",
                                alasanPenolakan = data["alasanPenolakan"] as? String,
                                referensiTransaksi = data["referensiTransaksi"] as? String,
                                hutangPiutangId = data["hutangPiutangId"] as? String,
                                createdAt = (data["createdAt"] as? Number)?.toLong() ?: System.currentTimeMillis()
                            )
                            database.cashflowTransactionDao().insertTransaction(entity)
                        }
                    } catch (e: Exception) {
                        Log.e(TAG, "Error sync cashflow: ${e.message}")
                    } finally {
                        isApplyingRemoteChanges = false
                    }
                }
            }
            listeners.add(regCashflow)

            // 7. Listen Customers
            val regCustomers = firestore.collection("customers").addSnapshotListener { snapshot, error ->
                if (error != null || snapshot == null) return@addSnapshotListener
                scope.launch(Dispatchers.IO) {
                    try {
                        isApplyingRemoteChanges = true
                        for (doc in snapshot.documentChanges) {
                            val data = doc.document.data
                            val entity = CustomerEntity(
                                id = doc.document.id,
                                namaCustomer = data["namaCustomer"] as? String ?: "",
                                namaBisnis = data["namaBisnis"] as? String,
                                phone = data["phone"] as? String,
                                alamat = data["alamat"] as? String ?: "",
                                lokasi = data["lokasi"] as? String,
                                alamatLain = data["alamatLain"] as? String,
                                bolehTanpaDp = data["bolehTanpaDp"] as? Boolean ?: false,
                                createdAt = (data["createdAt"] as? Number)?.toLong() ?: System.currentTimeMillis()
                            )
                            database.customerDao().insertCustomer(entity)
                        }
                    } catch (e: Exception) {
                        Log.e(TAG, "Error sync customers: ${e.message}")
                    } finally {
                        isApplyingRemoteChanges = false
                    }
                }
            }
            listeners.add(regCustomers)

            // 8. Listen Debts (Hutang & Piutang Usaha)
            val regDebts = firestore.collection("debts").addSnapshotListener { snapshot, error ->
                if (error != null || snapshot == null) return@addSnapshotListener
                scope.launch(Dispatchers.IO) {
                    try {
                        isApplyingRemoteChanges = true
                        for (doc in snapshot.documentChanges) {
                            val data = doc.document.data
                            if (doc.type == com.google.firebase.firestore.DocumentChange.Type.REMOVED) {
                                database.hutangPiutangDao().deleteHutangPiutangById(doc.document.id)
                            } else {
                                val entity = HutangPiutangEntity(
                                    id = doc.document.id,
                                    tipe = data["tipe"] as? String ?: "HUTANG",
                                    pihak = data["pihak"] as? String ?: "",
                                    keterangan = data["keterangan"] as? String ?: "",
                                    nominal = (data["nominal"] as? Number)?.toDouble() ?: 0.0,
                                    tanggal = data["tanggal"] as? String ?: "",
                                    jatuhTempo = data["jatuhTempo"] as? String,
                                    status = data["status"] as? String ?: "Belum Lunas",

                                    statusFaktur = data["statusFaktur"] as? String,

                                    nomorFaktur = data["nomorFaktur"] as? String,

                                    tanggalFaktur = data["tanggalFaktur"] as? String,

                                    poId = data["poId"] as? String,
                                    createdAt = (data["createdAt"] as? Number)?.toLong() ?: System.currentTimeMillis()
                                )
                                database.hutangPiutangDao().insertHutangPiutang(entity)
                            }
                        }
                    } catch (e: Exception) {
                        Log.e(TAG, "Error sync debts: ${e.message}")
                    } finally {
                        isApplyingRemoteChanges = false
                    }
                }
            }
            listeners.add(regDebts)

            // 9. Listen Suppliers
            val regSuppliers = firestore.collection("suppliers").addSnapshotListener { snapshot, error ->
                if (error != null || snapshot == null) return@addSnapshotListener
                scope.launch(Dispatchers.IO) {
                    try {
                        isApplyingRemoteChanges = true
                        for (doc in snapshot.documentChanges) {
                            val data = doc.document.data
                            if (doc.type == com.google.firebase.firestore.DocumentChange.Type.REMOVED) {
                                val supp = database.supplierDao().getSupplierById(doc.document.id)
                                if (supp != null) database.supplierDao().deleteSupplier(supp)
                            } else {
                                val entity = SupplierEntity(
                                    id = doc.document.id,
                                    nama = data["nama"] as? String ?: "",
                                    kontak = data["kontak"] as? String,
                                    alamat = data["alamat"] as? String ?: "",

                                    pic = data["pic"] as? String,

                                    npwp = data["npwp"] as? String,

                                    rekening = data["rekening"] as? String,

                                    terminHari = (data["terminHari"] as? Number)?.toInt() ?: 30,
                                    tarifSablonPerPcs = (data["tarifSablonPerPcs"] as? Number)?.toDouble() ?: 0.0,
                                    isMarketing = data["isMarketing"] as? Boolean ?: false,

                                    catatan = data["catatan"] as? String,
                                    createdAt = (data["createdAt"] as? Number)?.toLong() ?: System.currentTimeMillis()
                                )
                                database.supplierDao().insertSupplier(entity)
                            }
                        }
                    } catch (e: Exception) {
                        Log.e(TAG, "Error sync suppliers: ${e.message}")
                    } finally {
                        isApplyingRemoteChanges = false
                    }
                }
            }
            listeners.add(regSuppliers)

            // 10. Listen Production Tasks (Antrean Jadwal Cetak & Sablon)
            val regProduction = firestore.collection("production_tasks").addSnapshotListener { snapshot, error ->
                if (error != null || snapshot == null) return@addSnapshotListener
                scope.launch(Dispatchers.IO) {
                    try {
                        isApplyingRemoteChanges = true
                        for (doc in snapshot.documentChanges) {
                            val data = doc.document.data
                            if (doc.type == com.google.firebase.firestore.DocumentChange.Type.REMOVED) {
                                val t = database.productionTaskDao().getTaskById(doc.document.id)
                                if (t != null) database.productionTaskDao().deleteTask(t)
                            } else {
                                val entity = ProductionTaskEntity(
                                    id = doc.document.id,
                                    nomorTask = data["nomorTask"] as? String ?: "",
                                    kodeBarang = data["kodeBarang"] as? String ?: "",
                                    namaBarang = data["namaBarang"] as? String ?: "",
                                    qtyTarget = (data["qtyTarget"] as? Number)?.toInt() ?: 0,
                                    deadlineTanggal = data["deadlineTanggal"] as? String ?: "",
                                    deadlineJam = data["deadlineJam"] as? String ?: "17:00",
                                    urgency = data["urgency"] as? String ?: "Sedang",
                                    isAutoMTO = data["isAutoMTO"] as? Boolean ?: false,
                                    status = data["status"] as? String ?: "Menunggu",
                                    catatan = data["catatan"] as? String,
                                    operator = data["operator"] as? String,
                                    selesaiTimestamp = (data["selesaiTimestamp"] as? Number)?.toLong(),
                                    alasanKendala = data["alasanKendala"] as? String,
                                    orderIndex = (data["orderIndex"] as? Number)?.toInt() ?: 0,
                                    buktiFotoSelesai = data["buktiFotoSelesai"] as? String,
                                    desainPath = data["desainPath"] as? String,
                                    mulaiTimestamp = (data["mulaiTimestamp"] as? Number)?.toLong(),
                                    createdAt = (data["createdAt"] as? Number)?.toLong() ?: System.currentTimeMillis()
                                )
                                database.productionTaskDao().insertTask(entity)
                            }
                        }
                    } catch (e: Exception) {
                        Log.e(TAG, "Error sync production_tasks: ${e.message}")
                    } finally {
                        isApplyingRemoteChanges = false
                    }
                }
            }
            listeners.add(regProduction)

            // 11. Listen Retur Barang
            val regRetur = firestore.collection("retur_barang").addSnapshotListener { snapshot, error ->
                if (error != null || snapshot == null) return@addSnapshotListener
                scope.launch(Dispatchers.IO) {
                    try {
                        isApplyingRemoteChanges = true
                        for (doc in snapshot.documentChanges) {
                            val data = doc.document.data
                            if (doc.type == com.google.firebase.firestore.DocumentChange.Type.REMOVED) {
                                val r = database.returBarangDao().getReturById(doc.document.id)
                                if (r != null) database.returBarangDao().deleteRetur(r)
                            } else {
                                val entity = ReturBarangEntity(
                                    id = doc.document.id,
                                    kodeBarang = data["kodeBarang"] as? String ?: "",
                                    qty = (data["qty"] as? Number)?.toInt() ?: 0,
                                    tanggal = data["tanggal"] as? String ?: "",
                                    alasan = data["alasan"] as? String ?: "",
                                    invoiceIdAsal = data["invoiceIdAsal"] as? String,
                                    status = data["status"] as? String ?: "Diproses",
                                    bisaDijual = data["bisaDijual"] as? Boolean ?: true,
                                    createdAt = (data["createdAt"] as? Number)?.toLong() ?: System.currentTimeMillis()
                                )
                                database.returBarangDao().insertRetur(entity)
                            }
                        }
                    } catch (e: Exception) {
                        Log.e(TAG, "Error sync retur_barang: ${e.message}")
                    } finally {
                        isApplyingRemoteChanges = false
                    }
                }
            }
            listeners.add(regRetur)

            // 11a. Listen Jurnal (hanya bertambah; dokumen tidak pernah diubah/dihapus)
            val regJurnal = firestore.collection("jurnal").addSnapshotListener { snapshot, error ->
                if (error != null || snapshot == null) return@addSnapshotListener
                scope.launch(Dispatchers.IO) {
                    try {
                        for (doc in snapshot.documentChanges) {
                            if (doc.type == com.google.firebase.firestore.DocumentChange.Type.REMOVED) continue
                            val data = doc.document.data
                            val id = doc.document.id
                            database.jurnalDao().insertJurnal(
                                JurnalEntity(
                                    id = id,
                                    kunci = data["kunci"] as? String ?: "",
                                    versi = (data["versi"] as? Number)?.toInt() ?: 1,
                                    tanggal = data["tanggal"] as? String ?: "",
                                    referensi = data["referensi"] as? String ?: "",
                                    keterangan = data["keterangan"] as? String ?: "",
                                    dibalikDari = data["dibalikDari"] as? String,
                                    sidikJari = data["sidikJari"] as? String ?: "",
                                    createdAt = (data["createdAt"] as? Number)?.toLong() ?: System.currentTimeMillis()
                                )
                            )
                            val baris = (data["baris"] as? List<*>).orEmpty().mapIndexedNotNull { i, b ->
                                val m = b as? Map<*, *> ?: return@mapIndexedNotNull null
                                JurnalBarisEntity(
                                    id = "$id-$i",
                                    jurnalId = id,
                                    akun = m["akun"] as? String ?: "",
                                    debit = (m["debit"] as? Number)?.toDouble() ?: 0.0,
                                    kredit = (m["kredit"] as? Number)?.toDouble() ?: 0.0,
                                    pesanan = m["pesanan"] as? String
                                )
                            }
                            database.jurnalDao().insertBaris(baris)
                        }
                    } catch (e: Exception) {
                        Log.e(TAG, "Error sync jurnal: ${e.message}")
                    }
                }
            }
            listeners.add(regJurnal)

            // 11c. Listen Prospek (CRM)
            val regProspek = firestore.collection("prospek").addSnapshotListener { snapshot, error ->
                if (error != null || snapshot == null) return@addSnapshotListener
                scope.launch(Dispatchers.IO) {
                    try {
                        isApplyingRemoteChanges = true
                        for (doc in snapshot.documentChanges) {
                            if (doc.type == com.google.firebase.firestore.DocumentChange.Type.REMOVED) {
                                database.prospekDao().deleteById(doc.document.id)
                                continue
                            }
                            val d = doc.document.data
                            database.prospekDao().insert(
                                ProspekEntity(
                                    id = doc.document.id,
                                    nama = d["nama"] as? String ?: "",
                                    wa = d["wa"] as? String,
                                    lokasi = d["lokasi"] as? String,
                                    sumber = d["sumber"] as? String ?: "WA",
                                    tahap = d["tahap"] as? String ?: "Baru",
                                    catatan = d["catatan"] as? String,
                                    followUp = d["followUp"] as? String,
                                    customerId = d["customerId"] as? String,
                                    createdAt = (d["createdAt"] as? Number)?.toLong() ?: System.currentTimeMillis(),
                                    updatedAt = (d["updatedAt"] as? Number)?.toLong() ?: System.currentTimeMillis()
                                )
                            )
                        }
                    } catch (e: Exception) {
                        Log.e(TAG, "Error sync prospek: ${e.message}")
                    } finally {
                        isApplyingRemoteChanges = false
                    }
                }
            }
            listeners.add(regProspek)

            // 11d. Listen HPP per customer
            val regHpp = firestore.collection("hpp_customer").addSnapshotListener { snapshot, error ->
                if (error != null || snapshot == null) return@addSnapshotListener
                scope.launch(Dispatchers.IO) {
                    try {
                        isApplyingRemoteChanges = true
                        for (doc in snapshot.documentChanges) {
                            if (doc.type == com.google.firebase.firestore.DocumentChange.Type.REMOVED) {
                                database.hppCustomerDao().deleteById(doc.document.id)
                                continue
                            }
                            val d = doc.document.data
                            fun num(k: String) = (d[k] as? Number)?.toDouble() ?: 0.0
                            database.hppCustomerDao().upsert(
                                HppCustomerEntity(
                                    id = doc.document.id,
                                    customerId = d["customerId"] as? String ?: continue,
                                    kodeBarang = d["kodeBarang"] as? String ?: continue,
                                    kodeTutup = d["kodeTutup"] as? String,
                                    modalSablon = num("modalSablon"),
                                    feeMarketing = num("feeMarketing"),
                                    ongkirKirim = num("ongkirKirim"),
                                    diskon = num("diskon"),
                                    hargaJual = num("hargaJual"),
                                    targetMargin = num("targetMargin"),
                                    catatan = d["catatan"] as? String,
                                    updatedAt = (d["updatedAt"] as? Number)?.toLong() ?: System.currentTimeMillis()
                                )
                            )
                        }
                    } catch (e: Exception) {
                        Log.e(TAG, "Error sync HPP customer: ${e.message}")
                    } finally {
                        isApplyingRemoteChanges = false
                    }
                }
            }
            listeners.add(regHpp)

            // 11e. Listen resep HPP standar (product_bom; dulu hanya di satu HP)
            val regHppStandar = firestore.collection("hpp_standar").addSnapshotListener { snapshot, error ->
                if (error != null || snapshot == null) return@addSnapshotListener
                scope.launch(Dispatchers.IO) {
                    try {
                        isApplyingRemoteChanges = true
                        for (doc in snapshot.documentChanges) {
                            if (doc.type == com.google.firebase.firestore.DocumentChange.Type.REMOVED) {
                                database.productBomDao().deleteBomByKode(doc.document.id)
                                continue
                            }
                            val d = doc.document.data
                            fun num(k: String) = (d[k] as? Number)?.toDouble() ?: 0.0
                            database.productBomDao().insertOrUpdateBom(
                                ProductBomEntity(
                                    kodeBarang = doc.document.id,
                                    modalCup = num("modalCup"), modalTutup = num("modalTutup"), modalSablon = num("modalSablon"),
                                    feeMarketing = num("feeMarketing"), ongkirEst = num("ongkirEst"), diskon = num("diskon"),
                                    totalHpp = num("totalHpp"), catatan = d["catatan"] as? String,
                                    updatedAt = (d["updatedAt"] as? Number)?.toLong() ?: System.currentTimeMillis()
                                )
                            )
                        }
                    } catch (e: Exception) {
                        Log.e(TAG, "Error sync HPP standar: ${e.message}")
                    } finally {
                        isApplyingRemoteChanges = false
                    }
                }
            }
            listeners.add(regHppStandar)

            // 11b. Listen Purchase Orders (dulu hanya lokal per HP)
            val regPo = firestore.collection("purchase_orders").addSnapshotListener { snapshot, error ->
                if (error != null || snapshot == null) return@addSnapshotListener
                scope.launch(Dispatchers.IO) {
                    try {
                        isApplyingRemoteChanges = true
                        for (doc in snapshot.documentChanges) {
                            if (doc.type != com.google.firebase.firestore.DocumentChange.Type.REMOVED) {
                                savePoFromCloud(database, doc.document.id, doc.document.data)
                            }
                        }
                    } catch (e: Exception) {
                        Log.e(TAG, "Error sync purchase_orders: ${e.message}")
                    } finally {
                        isApplyingRemoteChanges = false
                    }
                }
            }
            listeners.add(regPo)
            scope.launch(Dispatchers.IO) { uploadLocalOnlyPurchaseOrders(database) }

            // 12. Listen Global System Reset (Multi-Device Auto Wipe)
            val regMeta = firestore.collection("system").document("meta").addSnapshotListener { snapshot, error ->
                if (error != null || snapshot == null || !snapshot.exists()) return@addSnapshotListener
                val remoteResetTime = snapshot.getLong("lastResetTimestamp") ?: 0L
                try {
                    val ctx = com.gudangku.admin.GudangKuApp.instance
                    val prefs = ctx.getSharedPreferences("indopack_sync_prefs", android.content.Context.MODE_PRIVATE)
                    val localResetTime = prefs.getLong("last_local_reset_timestamp", 0L)
                    // Reset yang terjadi sebelum HP ini pertama kali sync tidak berlaku (data hasil pull jangan dihapus)
                    val firstSyncTime = prefs.getLong("first_sync_timestamp", Long.MAX_VALUE)
                    if (remoteResetTime > maxOf(localResetTime, firstSyncTime)) {
                        scope.launch(Dispatchers.IO) {
                            Log.w(TAG, "Menerima sinyal Global Factory Reset dari Cloud ($remoteResetTime). Mengosongkan data lokal...")
                            purgeRoomTables(database)
                            prefs.edit().putLong("last_local_reset_timestamp", remoteResetTime).apply()
                        }
                    }
                } catch (e: Exception) {
                    Log.e(TAG, "Error handling global reset signal: ${e.message}")
                }
            }
            listeners.add(regMeta)

        } catch (e: Exception) {
            Log.e(TAG, "Gagal menginisialisasi listener realtime: ${e.message}", e)
        }
    }

    fun stopRealtimeSync() {
        listeners.forEach { it.remove() }
        listeners.clear()
        isListening = false
    }

    // =========================================================================
    // UPLOAD LOCAL DATA TO FIRESTORE (PUSH)
    // =========================================================================

    /** Stok dikirim sebagai selisih sejak sync terakhir lewat increment atomik (ala stock move Odoo), bukan angka akhir. */
    suspend fun syncProduct(product: ProductEntity, deltaStok: Int) {
        if (isApplyingRemoteChanges) return
        try {
            val map = hashMapOf(
                "kodeBarang" to product.kodeBarang,
                "namaBarang" to product.namaBarang,
                "merk" to product.merk,
                "material" to product.material,
                "bottomType" to product.bottomType,
                "model" to product.model,
                "ukuran" to product.ukuran,
                "warna" to product.warna,
                "harga" to product.harga,
                "stockQty" to com.google.firebase.firestore.FieldValue.increment(deltaStok.toLong()),
                "kategori" to product.kategori,
                "unit" to product.unit,
                "reorderPoint" to product.reorderPoint,
                "stokMaks" to product.stokMaks,
                "areaCetak" to product.areaCetak,
                "hargaBeli" to product.hargaBeli,
                "hargaJual" to product.hargaJual,
                "isHargaBeliEstimasi" to product.isHargaBeliEstimasi,
                "uomDusToPcs" to product.uomDusToPcs,
                "moq" to product.moq,
                "isArchived" to product.isArchived,
                "updatedAt" to product.updatedAt
            )
            firestore.collection("products").document(product.kodeBarang)
                .set(map, SetOptions.merge()).await()
        } catch (e: Exception) {
            Log.e(TAG, "Failed to sync product: ${e.message}")
        }
    }

    /** Stok cloud + perubahan lokal yang belum terkirim; stokTersinkron = nilai cloud. */
    private suspend fun ProductEntity.withStokSinkron(database: AppDatabase): ProductEntity {
        val lokal = database.productDao().getProductByKode(kodeBarang)
        return copy(stockQty = gabungStok(stockQty, lokal?.stockQty, lokal?.stokTersinkron), stokTersinkron = stockQty)
    }

    /** Snapshot modal (HPP) per item; dokumen lama tanpa field ini mempertahankan nilai lokal. */
    private fun InvoiceItemEntity.withModalFrom(data: Map<String, Any?>, local: InvoiceItemEntity?): InvoiceItemEntity {
        fun num(key: String, fallback: Double) = (data[key] as? Number)?.toDouble() ?: fallback
        return copy(
            modalCup = num("modalCup", local?.modalCup ?: modalCup),
            modalTutup = num("modalTutup", local?.modalTutup ?: modalTutup),
            modalSablon = num("modalSablon", local?.modalSablon ?: modalSablon),
            feeMarketing = num("feeMarketing", local?.feeMarketing ?: feeMarketing),
            ongkirKirim = num("ongkirKirim", local?.ongkirKirim ?: ongkirKirim),
            diskonItem = num("diskonItem", local?.diskonItem ?: diskonItem),
            totalModalPerPcs = num("totalModalPerPcs", local?.totalModalPerPcs ?: totalModalPerPcs),
            hppFifoPerPcs = num("hppFifoPerPcs", local?.hppFifoPerPcs ?: hppFifoPerPcs),
            ukuranLogo = data["ukuranLogo"] as? String ?: local?.ukuranLogo ?: ukuranLogo
        )
    }

    /** Field tempo/piutang; dokumen lama di cloud belum punya field ini, jadi nilai lokal dipertahankan. */
    private fun InvoiceEntity.withPaymentFieldsFrom(data: Map<String, Any?>, local: InvoiceEntity?): InvoiceEntity = copy(
        paymentTerms = data["paymentTerms"] as? String ?: local?.paymentTerms ?: paymentTerms,
        remainingAmount = (data["remainingAmount"] as? Number)?.toDouble() ?: local?.remainingAmount ?: remainingAmount,
        deliveryReceivedDate = if (data.containsKey("deliveryReceivedDate")) (data["deliveryReceivedDate"] as? Number)?.toLong() else local?.deliveryReceivedDate,
        dueDate = if (data.containsKey("dueDate")) (data["dueDate"] as? Number)?.toLong() else local?.dueDate,
        isCreditLocked = data["isCreditLocked"] as? Boolean ?: local?.isCreditLocked ?: isCreditLocked,
        // Dokumen lama tanpa field ini: pesanan yang sudah disetujui stoknya sudah keluar saat ACC
        tanggalKirim = if (data.containsKey("tanggalKirim")) data["tanggalKirim"] as? String
            else local?.tanggalKirim ?: tanggal.takeIf { statusApproval == "Disetujui" },
        accOwner = data["accOwner"] as? Boolean ?: local?.accOwner ?: (statusApproval == "Disetujui")
    )

    suspend fun syncInvoice(invoice: InvoiceEntity) {
        if (isApplyingRemoteChanges) return
        try {
            val map = hashMapOf(
                "id" to invoice.id,
                "nomorInvoice" to invoice.nomorInvoice,
                "tanggal" to invoice.tanggal,
                "customerId" to invoice.customerId,
                "subtotal" to invoice.subtotal,
                "diskonPersen" to invoice.diskonPersen,
                "diskonNominal" to invoice.diskonNominal,
                "downPayment" to invoice.downPayment,
                "totalAkhir" to invoice.totalAkhir,
                "statusPesanan" to invoice.statusPesanan,
                "catatan" to invoice.catatan,
                "deadlineTanggal" to invoice.deadlineTanggal,
                "jamDibutuhkan" to invoice.jamDibutuhkan,
                "invoicePdfPath" to invoice.invoicePdfPath,
                "statusApproval" to invoice.statusApproval,
                "alasanPenolakan" to invoice.alasanPenolakan,
                "desainPath" to invoice.desainPath,
                "paymentTerms" to invoice.paymentTerms,
                "remainingAmount" to invoice.remainingAmount,
                "deliveryReceivedDate" to invoice.deliveryReceivedDate,
                "dueDate" to invoice.dueDate,
                "isCreditLocked" to invoice.isCreditLocked,
                "alamatKirim" to invoice.alamatKirim,
                "marketing" to invoice.marketing,
                "tanggalKirim" to invoice.tanggalKirim,
                "accOwner" to invoice.accOwner,
                "createdAt" to invoice.createdAt
            )
            firestore.collection("invoices").document(invoice.id)
                .set(map, SetOptions.merge()).await()
        } catch (e: Exception) {
            Log.e(TAG, "Failed to sync invoice: ${e.message}")
        }
    }

    suspend fun syncInvoiceItem(item: InvoiceItemEntity) {
        if (isApplyingRemoteChanges) return
        try {
            val map = hashMapOf(
                "id" to item.id,
                "invoiceId" to item.invoiceId,
                "no" to item.no,
                "kodeBarang" to item.kodeBarang,
                "namaBarang" to item.namaBarang,
                "qty" to item.qty,
                "unit" to item.unit,
                "hargaSatuan" to item.hargaSatuan,
                "subtotal" to item.subtotal,
                "printSablon" to item.printSablon,
                "warnaSablon" to item.warnaSablon,
                "warnaSablon2" to item.warnaSablon2,
                "warnaTutup" to item.warnaTutup,
                "qtyTutup" to item.qtyTutup,
                "pairedKodeBarang" to item.pairedKodeBarang,
                "itemType" to item.itemType,
                "modalCup" to item.modalCup,
                "modalTutup" to item.modalTutup,
                "modalSablon" to item.modalSablon,
                "feeMarketing" to item.feeMarketing,
                "ongkirKirim" to item.ongkirKirim,
                "diskonItem" to item.diskonItem,
                "totalModalPerPcs" to item.totalModalPerPcs,
                "hppFifoPerPcs" to item.hppFifoPerPcs,
                "ukuranLogo" to item.ukuranLogo
            )
            firestore.collection("invoice_items").document(item.id)
                .set(map, SetOptions.merge()).await()
        } catch (e: Exception) {
            Log.e(TAG, "Failed to sync invoice item: ${e.message}")
        }
    }

    suspend fun syncPayment(payment: PaymentEntity) {
        if (isApplyingRemoteChanges) return
        try {
            val map = hashMapOf(
                "id" to payment.id,
                "invoiceId" to payment.invoiceId,
                "tanggal" to payment.tanggal,
                "jumlah" to payment.jumlah,
                "metode" to payment.metode,
                "catatan" to payment.catatan,
                "buktiPath" to payment.buktiPath,
                "createdAt" to payment.createdAt
            )
            firestore.collection("payments").document(payment.id)
                .set(map, SetOptions.merge()).await()
        } catch (e: Exception) {
            Log.e(TAG, "Failed to sync payment: ${e.message}")
        }
    }

    suspend fun syncSuratJalan(sj: SuratJalanEntity) {
        if (isApplyingRemoteChanges) return
        try {
            val map = hashMapOf(
                "id" to sj.id,
                "nomorSuratJalan" to sj.nomorSuratJalan,
                "invoiceId" to sj.invoiceId,
                "tanggal" to sj.tanggal,
                "jamDatang" to sj.jamDatang,
                "jamKeluar" to sj.jamKeluar,
                "namaKurir" to sj.namaKurir,
                "catatan" to sj.catatan,
                "namaPenerima" to sj.namaPenerima,
                "namaKepalaGudang" to sj.namaKepalaGudang,
                "createdAt" to sj.createdAt
            )
            firestore.collection("surat_jalan").document(sj.id)
                .set(map, SetOptions.merge()).await()
        } catch (e: Exception) {
            Log.e(TAG, "Failed to sync surat_jalan: ${e.message}")
        }
    }

    suspend fun syncCashflowTransaction(tx: CashflowTransactionEntity) {
        if (isApplyingRemoteChanges) return
        try {
            val map = hashMapOf(
                "id" to tx.id,
                "tanggal" to tx.tanggal,
                "timestamp" to tx.timestamp,
                "nominal" to tx.nominal,
                "kategori" to tx.kategori,
                "tipe" to tx.tipe,
                "metodePembayaran" to tx.metodePembayaran,
                "sumberDana" to tx.sumberDana,
                "keterangan" to tx.keterangan,
                "buktiPath" to tx.buktiPath,
                "invoiceId" to tx.invoiceId,
                "statusApproval" to tx.statusApproval,
                "alasanPenolakan" to tx.alasanPenolakan,
                "referensiTransaksi" to tx.referensiTransaksi,
                "hutangPiutangId" to tx.hutangPiutangId,
                "createdAt" to tx.createdAt
            )
            firestore.collection("cashflow_transactions").document(tx.id)
                .set(map, SetOptions.merge()).await()
        } catch (e: Exception) {
            Log.e(TAG, "Failed to sync cashflow: ${e.message}")
        }
    }

    suspend fun syncCustomer(customer: CustomerEntity) {
        if (isApplyingRemoteChanges) return
        try {
            val map = hashMapOf(
                "id" to customer.id,
                "namaCustomer" to customer.namaCustomer,
                "namaBisnis" to customer.namaBisnis,
                "phone" to customer.phone,
                "alamat" to customer.alamat,
                "lokasi" to customer.lokasi,
                "alamatLain" to customer.alamatLain,
                "bolehTanpaDp" to customer.bolehTanpaDp,
                "createdAt" to customer.createdAt
            )
            firestore.collection("customers").document(customer.id)
                .set(map, SetOptions.merge()).await()
        } catch (e: Exception) {
            Log.e(TAG, "Failed to sync customer: ${e.message}")
        }
    }

    suspend fun deleteProductFromCloud(kodeBarang: String) {
        try {
            firestore.collection("products").document(kodeBarang).delete().await()
        } catch (e: Exception) {
            Log.e(TAG, "Failed to delete product from cloud: ${e.message}")
        }
    }

    suspend fun deleteInvoiceFromCloud(invoiceId: String) {
        try {
            // Item dihapus dulu: item yatim akan gagal FK saat listener device lain memprosesnya
            val items = firestore.collection("invoice_items").whereEqualTo("invoiceId", invoiceId).get().await()
            for (doc in items.documents) doc.reference.delete().await()
            firestore.collection("invoices").document(invoiceId).delete().await()
        } catch (e: Exception) {
            Log.e(TAG, "Failed to delete invoice from cloud: ${e.message}")
        }
    }

    suspend fun deleteCustomerFromCloud(customerId: String) {
        try {
            firestore.collection("customers").document(customerId).delete().await()
        } catch (e: Exception) {
            Log.e(TAG, "Failed to delete customer from cloud: ${e.message}")
        }
    }

    suspend fun syncHutangPiutang(item: HutangPiutangEntity) {
        if (isApplyingRemoteChanges) return
        try {
            val map = hashMapOf(
                "id" to item.id,
                "tipe" to item.tipe,
                "pihak" to item.pihak,
                "keterangan" to item.keterangan,
                "nominal" to item.nominal,
                "tanggal" to item.tanggal,
                "jatuhTempo" to item.jatuhTempo,
                "status" to item.status,
                "statusFaktur" to item.statusFaktur,
                "nomorFaktur" to item.nomorFaktur,
                "tanggalFaktur" to item.tanggalFaktur,
                "poId" to item.poId,
                "createdAt" to item.createdAt
            )
            firestore.collection("debts").document(item.id)
                .set(map, SetOptions.merge()).await()
        } catch (e: Exception) {
            Log.e(TAG, "Failed to sync debt: ${e.message}")
        }
    }

    suspend fun deleteHutangPiutangFromCloud(id: String) {
        try {
            firestore.collection("debts").document(id).delete().await()
        } catch (e: Exception) {
            Log.e(TAG, "Failed to delete debt from cloud: ${e.message}")
        }
    }

    suspend fun syncSupplier(supplier: SupplierEntity) {
        if (isApplyingRemoteChanges) return
        try {
            val map = hashMapOf(
                "id" to supplier.id,
                "nama" to supplier.nama,
                "kontak" to supplier.kontak,
                "alamat" to supplier.alamat,
                "pic" to supplier.pic,
                "npwp" to supplier.npwp,
                "rekening" to supplier.rekening,
                "terminHari" to supplier.terminHari,
                "tarifSablonPerPcs" to supplier.tarifSablonPerPcs,
                "isMarketing" to supplier.isMarketing,
                "catatan" to supplier.catatan,
                "createdAt" to supplier.createdAt
            )
            firestore.collection("suppliers").document(supplier.id)
                .set(map, SetOptions.merge()).await()
        } catch (e: Exception) {
            Log.e(TAG, "Failed to sync supplier: ${e.message}")
        }
    }

    suspend fun deleteSupplierFromCloud(id: String) {
        try {
            firestore.collection("suppliers").document(id).delete().await()
        } catch (e: Exception) {
            Log.e(TAG, "Failed to delete supplier from cloud: ${e.message}")
        }
    }

    suspend fun syncProductionTask(task: ProductionTaskEntity) {
        if (isApplyingRemoteChanges) return
        try {
            val map = hashMapOf(
                "id" to task.id,
                "nomorTask" to task.nomorTask,
                "kodeBarang" to task.kodeBarang,
                "namaBarang" to task.namaBarang,
                "qtyTarget" to task.qtyTarget,
                "deadlineTanggal" to task.deadlineTanggal,
                "deadlineJam" to task.deadlineJam,
                "urgency" to task.urgency,
                "isAutoMTO" to task.isAutoMTO,
                "status" to task.status,
                "catatan" to task.catatan,
                "operator" to task.operator,
                "selesaiTimestamp" to task.selesaiTimestamp,
                "alasanKendala" to task.alasanKendala,
                "orderIndex" to task.orderIndex,
                "buktiFotoSelesai" to task.buktiFotoSelesai,
                "desainPath" to task.desainPath,
                "mulaiTimestamp" to task.mulaiTimestamp,
                "createdAt" to task.createdAt
            )
            firestore.collection("production_tasks").document(task.id)
                .set(map, SetOptions.merge()).await()
        } catch (e: Exception) {
            Log.e(TAG, "Failed to sync production task: ${e.message}")
        }
    }

    suspend fun deleteProductionTaskFromCloud(id: String) {
        try {
            firestore.collection("production_tasks").document(id).delete().await()
        } catch (e: Exception) {
            Log.e(TAG, "Failed to delete production task from cloud: ${e.message}")
        }
    }

    /** Jurnal hanya dibuat, tidak pernah ditimpa (rules Firestore menolak update/delete). */
    suspend fun syncJurnal(jurnal: JurnalEntity, baris: List<JurnalBarisEntity>) {
        try {
            firestore.collection("jurnal").document(jurnal.id).set(
                mapOf(
                    "kunci" to jurnal.kunci,
                    "versi" to jurnal.versi,
                    "tanggal" to jurnal.tanggal,
                    "referensi" to jurnal.referensi,
                    "keterangan" to jurnal.keterangan,
                    "dibalikDari" to jurnal.dibalikDari,
                    "sidikJari" to jurnal.sidikJari,
                    "createdAt" to jurnal.createdAt,
                    "baris" to baris.map { mapOf("akun" to it.akun, "debit" to it.debit, "kredit" to it.kredit, "pesanan" to it.pesanan) }
                )
            ).await()
        } catch (e: Exception) {
            Log.e(TAG, "Gagal sync jurnal ${jurnal.id}: ${e.message}")
        }
    }

    suspend fun syncProspek(p: ProspekEntity) {
        if (isApplyingRemoteChanges) return
        try {
            firestore.collection("prospek").document(p.id).set(
                mapOf(
                    "nama" to p.nama, "wa" to p.wa, "lokasi" to p.lokasi, "sumber" to p.sumber, "tahap" to p.tahap,
                    "catatan" to p.catatan, "followUp" to p.followUp, "customerId" to p.customerId,
                    "createdAt" to p.createdAt, "updatedAt" to p.updatedAt
                )
            ).await()
        } catch (e: Exception) {
            Log.e(TAG, "Gagal sync prospek: ${e.message}")
        }
    }

    suspend fun syncHppCustomer(h: HppCustomerEntity) {
        if (isApplyingRemoteChanges) return
        try {
            firestore.collection("hpp_customer").document(h.id).set(
                mapOf(
                    "customerId" to h.customerId, "kodeBarang" to h.kodeBarang, "kodeTutup" to h.kodeTutup,
                    "modalSablon" to h.modalSablon, "feeMarketing" to h.feeMarketing, "ongkirKirim" to h.ongkirKirim,
                    "diskon" to h.diskon, "hargaJual" to h.hargaJual, "targetMargin" to h.targetMargin, "catatan" to h.catatan, "updatedAt" to h.updatedAt
                )
            ).await()
        } catch (e: Exception) {
            Log.e(TAG, "Gagal sync HPP customer: ${e.message}")
        }
    }

    suspend fun syncHppStandar(b: ProductBomEntity) {
        if (isApplyingRemoteChanges) return
        try {
            firestore.collection("hpp_standar").document(b.kodeBarang).set(
                mapOf(
                    "modalCup" to b.modalCup, "modalTutup" to b.modalTutup, "modalSablon" to b.modalSablon, "feeMarketing" to b.feeMarketing,
                    "ongkirEst" to b.ongkirEst, "diskon" to b.diskon, "totalHpp" to b.totalHpp, "catatan" to b.catatan, "updatedAt" to b.updatedAt
                )
            ).await()
        } catch (e: Exception) {
            Log.e(TAG, "Gagal sync HPP standar: ${e.message}")
        }
    }

    suspend fun deleteHppStandarFromCloud(kodeBarang: String) {
        try { firestore.collection("hpp_standar").document(kodeBarang).delete().await() } catch (e: Exception) { Log.e(TAG, "Gagal hapus HPP standar: ${e.message}") }
    }

    suspend fun deleteHppCustomerFromCloud(id: String) {
        try { firestore.collection("hpp_customer").document(id).delete().await() } catch (e: Exception) { Log.e(TAG, "Gagal hapus HPP customer: ${e.message}") }
    }

    suspend fun deleteProspekFromCloud(id: String) {
        try { firestore.collection("prospek").document(id).delete().await() } catch (e: Exception) { Log.e(TAG, "Gagal hapus prospek: ${e.message}") }
    }

    suspend fun syncReturBarang(retur: ReturBarangEntity) {
        if (isApplyingRemoteChanges) return
        try {
            val map = hashMapOf(
                "id" to retur.id,
                "kodeBarang" to retur.kodeBarang,
                "qty" to retur.qty,
                "tanggal" to retur.tanggal,
                "alasan" to retur.alasan,
                "invoiceIdAsal" to retur.invoiceIdAsal,
                "status" to retur.status,
                "bisaDijual" to retur.bisaDijual,
                "createdAt" to retur.createdAt
            )
            firestore.collection("retur_barang").document(retur.id)
                .set(map, SetOptions.merge()).await()
        } catch (e: Exception) {
            Log.e(TAG, "Failed to sync retur: ${e.message}")
        }
    }

    suspend fun deleteReturBarangFromCloud(id: String) {
        try {
            firestore.collection("retur_barang").document(id).delete().await()
        } catch (e: Exception) {
            Log.e(TAG, "Failed to delete retur from cloud: ${e.message}")
        }
    }

    private fun poToMap(po: PurchaseOrderEntity, items: List<PurchaseOrderItemEntity>) = hashMapOf(
        "id" to po.id,
        "nomorPO" to po.nomorPO,
        "supplierId" to po.supplierId,
        "tanggalPesan" to po.tanggalPesan,
        "estimasiTerima" to po.estimasiTerima,
        "status" to po.status,
        "totalHarga" to po.totalHarga,
        "catatan" to po.catatan,
        "diterimaTanggal" to po.diterimaTanggal,
        "ongkir" to po.ongkir,
        "createdAt" to po.createdAt,
        "items" to items.map {
            mapOf(
                "id" to it.id,
                "kodeBarang" to it.kodeBarang,
                "namaBarang" to it.namaBarang,
                "qty" to it.qty,
                "hargaSatuan" to it.hargaSatuan,
                "subtotal" to it.subtotal
            )
        }
    )

    suspend fun syncPurchaseOrder(po: PurchaseOrderEntity, items: List<PurchaseOrderItemEntity>) {
        if (isApplyingRemoteChanges) return
        try {
            firestore.collection("purchase_orders").document(po.id)
                .set(poToMap(po, items), SetOptions.merge()).await()
        } catch (e: Exception) {
            Log.e(TAG, "Failed to sync PO: ${e.message}")
        }
    }

    /** PO dulu hanya tersimpan lokal: unggah yang belum ada di cloud, tanpa menimpa PO yang sudah ada (status bisa lebih baru). */
    suspend fun uploadLocalOnlyPurchaseOrders(database: AppDatabase) {
        try {
            val dao = database.purchaseOrderDao()
            for (po in dao.getAllPurchaseOrders()) {
                val ref = firestore.collection("purchase_orders").document(po.id)
                if (!ref.get().await().exists()) ref.set(poToMap(po, dao.getPOItems(po.id))).await()
            }
        } catch (e: Exception) {
            Log.e(TAG, "Upload PO lokal gagal: ${e.message}")
        }
    }

    private suspend fun savePoFromCloud(database: AppDatabase, id: String, data: Map<String, Any?>) {
        val dao = database.purchaseOrderDao()
        val nomor = data["nomorPO"] as? String ?: ""
        // Nomor PO unik: kalau HP lain membuat nomor yang sama (offline), jangan sampai REPLACE menghapus PO lokal
        if (dao.getAllPurchaseOrders().any { it.nomorPO == nomor && it.id != id }) {
            Log.w(TAG, "PO $nomor dari cloud bentrok dengan PO lokal lain, dilewati")
            return
        }
        dao.insertPO(
            PurchaseOrderEntity(
                id = id,
                nomorPO = nomor,
                supplierId = data["supplierId"] as? String ?: "",
                tanggalPesan = data["tanggalPesan"] as? String ?: "",
                estimasiTerima = data["estimasiTerima"] as? String,
                status = data["status"] as? String ?: "Dipesan",
                totalHarga = (data["totalHarga"] as? Number)?.toDouble() ?: 0.0,
                catatan = data["catatan"] as? String,
                diterimaTanggal = data["diterimaTanggal"] as? String,
                ongkir = (data["ongkir"] as? Number)?.toDouble() ?: 0.0,
                createdAt = (data["createdAt"] as? Number)?.toLong() ?: System.currentTimeMillis()
            )
        )
        val items = (data["items"] as? List<*>).orEmpty().mapNotNull { raw ->
            val m = raw as? Map<*, *> ?: return@mapNotNull null
            PurchaseOrderItemEntity(
                id = m["id"] as? String ?: return@mapNotNull null,
                poId = id,
                kodeBarang = m["kodeBarang"] as? String ?: "",
                namaBarang = m["namaBarang"] as? String ?: "",
                qty = (m["qty"] as? Number)?.toInt() ?: 0,
                hargaSatuan = (m["hargaSatuan"] as? Number)?.toDouble() ?: 0.0,
                subtotal = (m["subtotal"] as? Number)?.toDouble() ?: 0.0
            )
        }
        if (items.isNotEmpty()) dao.insertPOItems(items)
    }

    suspend fun syncCompanyProfile(profile: CompanyProfileEntity) {
        if (isApplyingRemoteChanges) return
        try {
            val map = hashMapOf(
                "namaPerusahaan" to profile.namaPerusahaan,
                "tagline" to profile.tagline,
                "alamat" to profile.alamat,
                "telepon" to profile.telepon,
                "email" to profile.email,
                "namaBank" to profile.namaBank,
                "atasNama" to profile.atasNama,
                "nomorRekening" to profile.nomorRekening,
                "thresholdPiutangHari" to profile.thresholdPiutangHari,
                "thresholdApprovalNominal" to profile.thresholdApprovalNominal,
                "thresholdApprovalDiskonPersen" to profile.thresholdApprovalDiskonPersen,
                "kapasitasProduksiPerHari" to profile.kapasitasProduksiPerHari,
                "logoPath" to profile.logoPath,
                "updatedAt" to profile.updatedAt
            )
            firestore.collection("company_profile").document("main")
                .set(map, SetOptions.merge()).await()
        } catch (e: Exception) {
            Log.e(TAG, "Failed to sync company_profile: ${e.message}")
        }
    }

    data class SyncSummary(
        val products: Int = 0,
        val customers: Int = 0,
        val invoices: Int = 0,
        val payments: Int = 0,
        val suratJalan: Int = 0,
        val cashflow: Int = 0,
        val debts: Int = 0,
        val suppliers: Int = 0,
        val productionTasks: Int = 0,
        val returBarang: Int = 0
    ) {
        val totalDocuments: Int get() = products + customers + invoices + payments + suratJalan + cashflow + debts + suppliers + productionTasks + returBarang
    }

    /**
     * Menarik seluruh data lengkap dari Cloud Firestore ke Room database lokal.
     * Sangat penting untuk perangkat baru yang baru saja menginstal aplikasi
     * atau setelah pengguna berhasil login di perangkat baru.
     */
    suspend fun pullAllDataFromCloud(database: AppDatabase): Result<SyncSummary> = withContext(Dispatchers.IO) {
        try {
            isApplyingRemoteChanges = true
            var pCount = 0
            var cCount = 0
            var iCount = 0
            var payCount = 0
            var sjCount = 0
            var cfCount = 0
            var dCount = 0
            var sCount = 0
            var prodCount = 0
            var rCount = 0

            // 0. Company Profile
            try {
                val cpDoc = firestore.collection("company_profile").document("main").get().await()
                if (cpDoc.exists()) {
                    val data = cpDoc.data ?: emptyMap()
                    val entity = CompanyProfileEntity(
                        id = 1,
                        namaPerusahaan = data["namaPerusahaan"] as? String ?: "INDOPACK LESTARI",
                        tagline = data["tagline"] as? String ?: "Distributor Kemasan Minuman, Sablon Cup & Packaging Custom",
                        alamat = data["alamat"] as? String ?: "",
                        telepon = data["telepon"] as? String ?: "",
                        email = data["email"] as? String ?: "",
                        namaBank = data["namaBank"] as? String ?: "BANK BCA",
                        atasNama = data["atasNama"] as? String ?: "ANDRIANSYAH",
                        nomorRekening = data["nomorRekening"] as? String ?: "0450940534",
                        thresholdPiutangHari = (data["thresholdPiutangHari"] as? Number)?.toInt() ?: 7,
                        thresholdApprovalNominal = (data["thresholdApprovalNominal"] as? Number)?.toDouble() ?: 1000000.0,
                        thresholdApprovalDiskonPersen = (data["thresholdApprovalDiskonPersen"] as? Number)?.toDouble() ?: 15.0,
                        kapasitasProduksiPerHari = (data["kapasitasProduksiPerHari"] as? Number)?.toInt() ?: 5,
                        logoPath = data["logoPath"] as? String,
                        updatedAt = (data["updatedAt"] as? Number)?.toLong() ?: System.currentTimeMillis()
                    )
                    database.companyProfileDao().saveCompanyProfile(entity)
                }
            } catch (e: Exception) {
                Log.e(TAG, "Pull company_profile error: ${e.message}")
            }

            // 1. Products
            try {
                val snap = firestore.collection("products").get().await()
                for (doc in snap.documents) {
                    val data = doc.data ?: continue
                    val entity = ProductEntity(
                        kodeBarang = doc.id,
                        namaBarang = data["namaBarang"] as? String ?: "",
                        merk = data["merk"] as? String ?: "Indopack",
                        material = data["material"] as? String ?: "PP",
                        bottomType = data["bottomType"] as? String ?: "Flat",
                        model = data["model"] as? String ?: "-",
                        ukuran = data["ukuran"] as? String ?: "-",
                        warna = data["warna"] as? String ?: "BENING",
                        harga = (data["harga"] as? Number)?.toDouble() ?: 0.0,
                        stockQty = (data["stockQty"] as? Number)?.toInt() ?: 0,
                        kategori = data["kategori"] as? String ?: "BODY",
                        unit = data["unit"] as? String ?: "PCS",
                        reorderPoint = (data["reorderPoint"] as? Number)?.toInt() ?: 1000,
                        stokMaks = (data["stokMaks"] as? Number)?.toInt() ?: 0,
                        areaCetak = data["areaCetak"] as? String,
                        hargaBeli = (data["hargaBeli"] as? Number)?.toDouble() ?: 0.0,
                        hargaJual = (data["hargaJual"] as? Number)?.toDouble() ?: 0.0,
                        isHargaBeliEstimasi = data["isHargaBeliEstimasi"] as? Boolean ?: false,
                        uomDusToPcs = (data["uomDusToPcs"] as? Number)?.toInt() ?: 1000,
                        moq = (data["moq"] as? Number)?.toInt() ?: if ((data["kategori"] as? String).equals("TUTUP", ignoreCase = true)) 0 else 1000,

                        isArchived = data["isArchived"] as? Boolean ?: false,
                        updatedAt = (data["updatedAt"] as? Number)?.toLong() ?: System.currentTimeMillis()
                    )
                    database.productDao().insertProduct(
                        // Dokumen lama tanpa field isArchived tidak boleh memulihkan barang yang diarsip lokal
                        if (data.containsKey("isArchived")) entity.withStokSinkron(database)
                        else entity.withStokSinkron(database).copy(isArchived = database.productDao().getProductByKode(entity.kodeBarang)?.isArchived ?: false)
                    )
                    pCount++
                }
            } catch (e: Exception) {
                Log.e(TAG, "Pull products error: ${e.message}")
            }

            // 2. Customers
            try {
                val snap = firestore.collection("customers").get().await()
                for (doc in snap.documents) {
                    val data = doc.data ?: continue
                    val entity = CustomerEntity(
                        id = doc.id,
                        namaCustomer = data["namaCustomer"] as? String ?: "",
                        namaBisnis = data["namaBisnis"] as? String,
                        phone = data["phone"] as? String,
                        alamat = data["alamat"] as? String ?: "",
                        lokasi = data["lokasi"] as? String,
                        alamatLain = data["alamatLain"] as? String,
                                bolehTanpaDp = data["bolehTanpaDp"] as? Boolean ?: false,
                        createdAt = (data["createdAt"] as? Number)?.toLong() ?: System.currentTimeMillis()
                    )
                    database.customerDao().insertCustomer(entity)
                    cCount++
                }
            } catch (e: Exception) {
                Log.e(TAG, "Pull customers error: ${e.message}")
            }

            // 3. Invoices
            try {
                val snap = firestore.collection("invoices").get().await()
                for (doc in snap.documents) {
                    val data = doc.data ?: continue
                    val entity = InvoiceEntity(
                        id = doc.id,
                        nomorInvoice = data["nomorInvoice"] as? String ?: "",
                        tanggal = data["tanggal"] as? String ?: "",
                        customerId = data["customerId"] as? String ?: "",
                        subtotal = (data["subtotal"] as? Number)?.toDouble() ?: 0.0,
                        diskonPersen = (data["diskonPersen"] as? Number)?.toDouble() ?: 0.0,
                        diskonNominal = (data["diskonNominal"] as? Number)?.toDouble() ?: 0.0,
                        downPayment = (data["downPayment"] as? Number)?.toDouble() ?: 0.0,
                        totalAkhir = (data["totalAkhir"] as? Number)?.toDouble() ?: 0.0,
                        statusPesanan = data["statusPesanan"] as? String ?: "Diproses",
                        catatan = data["catatan"] as? String,
                        deadlineTanggal = data["deadlineTanggal"] as? String,
                        jamDibutuhkan = data["jamDibutuhkan"] as? String ?: "17:00",
                        invoicePdfPath = data["invoicePdfPath"] as? String,
                        statusApproval = data["statusApproval"] as? String ?: "Disetujui",
                        alasanPenolakan = data["alasanPenolakan"] as? String,
                        desainPath = data["desainPath"] as? String,
                        alamatKirim = data["alamatKirim"] as? String,
                        marketing = data["marketing"] as? String,
                        createdAt = (data["createdAt"] as? Number)?.toLong() ?: System.currentTimeMillis()
                    )
                    database.invoiceDao().insertInvoice(entity.withPaymentFieldsFrom(data, database.invoiceDao().getInvoiceById(entity.id)))
                    iCount++
                }
            } catch (e: Exception) {
                Log.e(TAG, "Pull invoices error: ${e.message}")
            }

            // 4. Invoice Items
            try {
                val snap = firestore.collection("invoice_items").get().await()
                val items = mutableListOf<InvoiceItemEntity>()
                for (doc in snap.documents) {
                    val data = doc.data ?: continue
                    items.add(
                        InvoiceItemEntity(
                            id = doc.id,
                            invoiceId = data["invoiceId"] as? String ?: "",
                            no = (data["no"] as? Number)?.toInt() ?: 1,
                            kodeBarang = data["kodeBarang"] as? String ?: "",
                            namaBarang = data["namaBarang"] as? String ?: "",
                            qty = (data["qty"] as? Number)?.toInt() ?: 1000,
                            unit = data["unit"] as? String ?: "PCS",
                            hargaSatuan = (data["hargaSatuan"] as? Number)?.toDouble() ?: 0.0,
                            subtotal = (data["subtotal"] as? Number)?.toDouble() ?: 0.0,
                            printSablon = data["printSablon"] as? String,
                            warnaSablon = data["warnaSablon"] as? String,
                            warnaSablon2 = data["warnaSablon2"] as? String,
                            warnaTutup = data["warnaTutup"] as? String,
                            qtyTutup = (data["qtyTutup"] as? Number)?.toInt() ?: 0,
                            pairedKodeBarang = data["pairedKodeBarang"] as? String,
                            itemType = data["itemType"] as? String ?: "BODY"
                        )
                    )
                }
                if (items.isNotEmpty()) {
                    database.invoiceItemDao().insertItems(items)
                }
            } catch (e: Exception) {
                Log.e(TAG, "Pull invoice_items error: ${e.message}")
            }

            // 5. Payments
            try {
                val snap = firestore.collection("payments").get().await()
                for (doc in snap.documents) {
                    val data = doc.data ?: continue
                    val entity = PaymentEntity(
                        id = doc.id,
                        invoiceId = data["invoiceId"] as? String ?: "",
                        tanggal = data["tanggal"] as? String ?: "",
                        jumlah = (data["jumlah"] as? Number)?.toDouble() ?: 0.0,
                        metode = data["metode"] as? String ?: "Transfer Bank BCA",
                        catatan = data["catatan"] as? String,
                        buktiPath = data["buktiPath"] as? String,
                        createdAt = (data["createdAt"] as? Number)?.toLong() ?: System.currentTimeMillis()
                    )
                    database.paymentDao().insertPayment(entity)
                    payCount++
                }
            } catch (e: Exception) {
                Log.e(TAG, "Pull payments error: ${e.message}")
            }

            // 6. Surat Jalan
            try {
                val snap = firestore.collection("surat_jalan").get().await()
                for (doc in snap.documents) {
                    val data = doc.data ?: continue
                    val entity = SuratJalanEntity(
                        id = doc.id,
                        nomorSuratJalan = data["nomorSuratJalan"] as? String ?: "",
                        invoiceId = data["invoiceId"] as? String ?: "",
                        tanggal = data["tanggal"] as? String ?: "",
                        jamDatang = data["jamDatang"] as? String,
                        jamKeluar = data["jamKeluar"] as? String,
                        namaKurir = data["namaKurir"] as? String,
                        catatan = data["catatan"] as? String ?: "CLOSED",
                        namaPenerima = data["namaPenerima"] as? String,
                        namaKepalaGudang = data["namaKepalaGudang"] as? String ?: "Kepala Gudang Indopack",
                        createdAt = (data["createdAt"] as? Number)?.toLong() ?: System.currentTimeMillis()
                    )
                    database.suratJalanDao().insertSuratJalan(entity)
                    sjCount++
                }
            } catch (e: Exception) {
                Log.e(TAG, "Pull surat_jalan error: ${e.message}")
            }

            // 7. Cashflow Transactions
            try {
                val snap = firestore.collection("cashflow_transactions").get().await()
                for (doc in snap.documents) {
                    val data = doc.data ?: continue
                    val entity = CashflowTransactionEntity(
                        id = doc.id,
                        tanggal = data["tanggal"] as? String ?: "",
                        timestamp = (data["timestamp"] as? Number)?.toLong() ?: System.currentTimeMillis(),
                        nominal = (data["nominal"] as? Number)?.toDouble() ?: 0.0,
                        kategori = data["kategori"] as? String ?: "",
                        tipe = data["tipe"] as? String ?: "MASUK",
                        metodePembayaran = data["metodePembayaran"] as? String ?: "Transfer Bank",
                        sumberDana = data["sumberDana"] as? String,
                        keterangan = data["keterangan"] as? String ?: "",
                        buktiPath = data["buktiPath"] as? String,
                        invoiceId = data["invoiceId"] as? String,
                        statusApproval = data["statusApproval"] as? String ?: "Disetujui",
                        alasanPenolakan = data["alasanPenolakan"] as? String,
                        referensiTransaksi = data["referensiTransaksi"] as? String,
                        hutangPiutangId = data["hutangPiutangId"] as? String,
                        createdAt = (data["createdAt"] as? Number)?.toLong() ?: System.currentTimeMillis()
                    )
                    database.cashflowTransactionDao().insertTransaction(entity)
                    cfCount++
                }
            } catch (e: Exception) {
                Log.e(TAG, "Pull cashflow error: ${e.message}")
            }

            // 8. Debts
            try {
                val snap = firestore.collection("debts").get().await()
                for (doc in snap.documents) {
                    val data = doc.data ?: continue
                    val entity = HutangPiutangEntity(
                        id = doc.id,
                        tipe = data["tipe"] as? String ?: "HUTANG",
                        pihak = data["pihak"] as? String ?: "",
                        keterangan = data["keterangan"] as? String ?: "",
                        nominal = (data["nominal"] as? Number)?.toDouble() ?: 0.0,
                        tanggal = data["tanggal"] as? String ?: "",
                        jatuhTempo = data["jatuhTempo"] as? String,
                        status = data["status"] as? String ?: "Belum Lunas",

                        statusFaktur = data["statusFaktur"] as? String,

                        nomorFaktur = data["nomorFaktur"] as? String,

                        tanggalFaktur = data["tanggalFaktur"] as? String,

                        poId = data["poId"] as? String,
                        createdAt = (data["createdAt"] as? Number)?.toLong() ?: System.currentTimeMillis()
                    )
                    database.hutangPiutangDao().insertHutangPiutang(entity)
                    dCount++
                }
            } catch (e: Exception) {
                Log.e(TAG, "Pull debts error: ${e.message}")
            }

            // 9. Suppliers
            try {
                val snap = firestore.collection("suppliers").get().await()
                for (doc in snap.documents) {
                    val data = doc.data ?: continue
                    val entity = SupplierEntity(
                        id = doc.id,
                        nama = data["nama"] as? String ?: "",
                        kontak = data["kontak"] as? String,
                        alamat = data["alamat"] as? String ?: "",

                        pic = data["pic"] as? String,

                        npwp = data["npwp"] as? String,

                        rekening = data["rekening"] as? String,

                        terminHari = (data["terminHari"] as? Number)?.toInt() ?: 30,
                        tarifSablonPerPcs = (data["tarifSablonPerPcs"] as? Number)?.toDouble() ?: 0.0,
                        isMarketing = data["isMarketing"] as? Boolean ?: false,

                        catatan = data["catatan"] as? String,
                        createdAt = (data["createdAt"] as? Number)?.toLong() ?: System.currentTimeMillis()
                    )
                    database.supplierDao().insertSupplier(entity)
                    sCount++
                }
            } catch (e: Exception) {
                Log.e(TAG, "Pull suppliers error: ${e.message}")
            }

            // 10. Production Tasks
            try {
                val snap = firestore.collection("production_tasks").get().await()
                for (doc in snap.documents) {
                    val data = doc.data ?: continue
                    val entity = ProductionTaskEntity(
                        id = doc.id,
                        nomorTask = data["nomorTask"] as? String ?: "",
                        kodeBarang = data["kodeBarang"] as? String ?: "",
                        namaBarang = data["namaBarang"] as? String ?: "",
                        qtyTarget = (data["qtyTarget"] as? Number)?.toInt() ?: 0,
                        deadlineTanggal = data["deadlineTanggal"] as? String ?: "",
                        deadlineJam = data["deadlineJam"] as? String ?: "17:00",
                        urgency = data["urgency"] as? String ?: "Sedang",
                        isAutoMTO = data["isAutoMTO"] as? Boolean ?: false,
                        status = data["status"] as? String ?: "Menunggu",
                        catatan = data["catatan"] as? String,
                        operator = data["operator"] as? String,
                        selesaiTimestamp = (data["selesaiTimestamp"] as? Number)?.toLong(),
                        alasanKendala = data["alasanKendala"] as? String,
                        orderIndex = (data["orderIndex"] as? Number)?.toInt() ?: 0,
                        buktiFotoSelesai = data["buktiFotoSelesai"] as? String,
                        desainPath = data["desainPath"] as? String,
                        mulaiTimestamp = (data["mulaiTimestamp"] as? Number)?.toLong(),
                        createdAt = (data["createdAt"] as? Number)?.toLong() ?: System.currentTimeMillis()
                    )
                    database.productionTaskDao().insertTask(entity)
                    prodCount++
                }
            } catch (e: Exception) {
                Log.e(TAG, "Pull production_tasks error: ${e.message}")
            }

            // 11. Retur Barang
            try {
                val snap = firestore.collection("retur_barang").get().await()
                for (doc in snap.documents) {
                    val data = doc.data ?: continue
                    val entity = ReturBarangEntity(
                        id = doc.id,
                        kodeBarang = data["kodeBarang"] as? String ?: "",
                        qty = (data["qty"] as? Number)?.toInt() ?: 0,
                        tanggal = data["tanggal"] as? String ?: "",
                        alasan = data["alasan"] as? String ?: "",
                        invoiceIdAsal = data["invoiceIdAsal"] as? String,
                        status = data["status"] as? String ?: "Diproses",
                        bisaDijual = data["bisaDijual"] as? Boolean ?: true,
                        createdAt = (data["createdAt"] as? Number)?.toLong() ?: System.currentTimeMillis()
                    )
                    database.returBarangDao().insertRetur(entity)
                    rCount++
                }
            } catch (e: Exception) {
                Log.e(TAG, "Pull retur_barang error: ${e.message}")
            }

            // 12. Purchase Orders
            try {
                val snap = firestore.collection("purchase_orders").get().await()
                for (doc in snap.documents) savePoFromCloud(database, doc.id, doc.data ?: continue)
            } catch (e: Exception) {
                Log.e(TAG, "Pull purchase_orders error: ${e.message}")
            }

            val summary = SyncSummary(
                products = pCount,
                customers = cCount,
                invoices = iCount,
                payments = payCount,
                suratJalan = sjCount,
                cashflow = cfCount,
                debts = dCount,
                suppliers = sCount,
                productionTasks = prodCount,
                returBarang = rCount
            )
            Log.d(TAG, "pullAllDataFromCloud berhasil! Total dokumen: ${summary.totalDocuments}")
            Result.success(summary)
        } catch (e: Exception) {
            Log.e(TAG, "pullAllDataFromCloud error: ${e.message}", e)
            Result.failure(e)
        } finally {
            isApplyingRemoteChanges = false
        }
    }

    /**
     * Membersihkan seluruh data dummy / seed awal bawaan uji coba,
     * baik dari Room Database lokal maupun dari Cloud Firestore.
     * Memastikan aplikasi masuk ke Mode Produksi Bersih (Clean Production State).
     */
    suspend fun purgeKnownDummyDataIfPresent(database: AppDatabase) {
        try {
            val dummyProductCodes = listOf(
                "PP-PP22-C001-F-BNG", "PP-PP22-C002-F-BNG", "PP-PP12-C003-O-BNG",
                "PP-PP14-C004-O-BNG", "PP-PP16-C005-O-BNG", "PP-PP18-C006-O-BNG",
                "PP-PP22-C007-O-BNG", "CAP-PP93-L001-BNG", "CAP-PP93-L002-BNG",
                "PET-PET12-C008-F-BNG", "PET-PET14-C009-F-BNG", "PET-PET16-C010-F-BNG",
                "PET-PET18-C011-F-BNG", "PET-PET20-C012-F-BNG", "PET-PET12-C013-O-BNG",
                "PET-PET14-C014-O-BNG", "PET-PET16-C015-O-BNG", "LID-PET92.5-L003-BNG",
                "LID-PET92.5-L004-BNG"
            )
            val dummyCustomerIds = listOf("CUST-001", "CUST-002", "CUST-003")
            val dummySupplierIds = listOf("SUPP-01", "SUPP-02", "SUPP-03")

            // 1. Bersihkan dari Room Database Lokal
            val writableDb = database.openHelper.writableDatabase
            writableDb.execSQL("DELETE FROM stock_movements WHERE referensi = 'Saldo Awal Gudang' OR catatan LIKE '%Inisialisasi%'")
            
            val prodPlaceholders = dummyProductCodes.joinToString(",") { "'$it'" }
            writableDb.execSQL("DELETE FROM products WHERE kodeBarang IN ($prodPlaceholders)")
            
            val custPlaceholders = dummyCustomerIds.joinToString(",") { "'$it'" }
            writableDb.execSQL("DELETE FROM customers WHERE id IN ($custPlaceholders)")
            
            val suppPlaceholders = dummySupplierIds.joinToString(",") { "'$it'" }
            writableDb.execSQL("DELETE FROM suppliers WHERE id IN ($suppPlaceholders)")
            
            writableDb.execSQL("DELETE FROM initial_balance WHERE jumlah = 75000000.0")
            writableDb.execSQL("DELETE FROM activity_logs WHERE id = 'ACT-INIT'")

            Log.d(TAG, "Pembersihan Room Lokal untuk data dummy selesai.")

            // 2. Bersihkan dari Cloud Firestore
            for (code in dummyProductCodes) {
                try {
                    firestore.collection("products").document(code).delete().await()
                } catch (_: Exception) {}
            }
            for (cid in dummyCustomerIds) {
                try {
                    firestore.collection("customers").document(cid).delete().await()
                } catch (_: Exception) {}
            }
            Log.d(TAG, "Pembersihan Cloud Firestore untuk data dummy selesai.")
        } catch (e: Exception) {
            Log.e(TAG, "Gagal membersihkan data dummy: ${e.message}")
        }
    }

    /**
     * Mengosongkan seluruh tabel operasional dari Room SQLite lokal.
     * Master dropdown (material, warna, ukuran) dan profil perusahaan tetap dipertahankan.
     */
    fun purgeRoomTables(database: AppDatabase) {
        val writableDb = database.openHelper.writableDatabase
        writableDb.beginTransaction()
        try {
            writableDb.execSQL("DELETE FROM stock_movements")
            writableDb.execSQL("DELETE FROM invoice_items")
            writableDb.execSQL("DELETE FROM payments")
            writableDb.execSQL("DELETE FROM invoices")
            writableDb.execSQL("DELETE FROM surat_jalan")
            writableDb.execSQL("DELETE FROM cashflow_transactions")
            writableDb.execSQL("DELETE FROM hutang_piutang")
            writableDb.execSQL("DELETE FROM production_task_invoice_cross_ref")
            writableDb.execSQL("DELETE FROM production_tasks")
            writableDb.execSQL("DELETE FROM purchase_order_items")
            writableDb.execSQL("DELETE FROM purchase_orders")
            writableDb.execSQL("DELETE FROM retur_barang")
            writableDb.execSQL("DELETE FROM prospek")
            writableDb.execSQL("DELETE FROM hpp_customer")
            writableDb.execSQL("DELETE FROM bank_mutations")
            writableDb.execSQL("DELETE FROM price_history")
            writableDb.execSQL("DELETE FROM expenses")
            writableDb.execSQL("DELETE FROM initial_balance")
            writableDb.execSQL("DELETE FROM activity_logs")
            writableDb.execSQL("DELETE FROM customer_special_prices")
            writableDb.execSQL("DELETE FROM products")
            writableDb.execSQL("DELETE FROM customers")
            writableDb.execSQL("DELETE FROM suppliers")
            writableDb.setTransactionSuccessful()
            Log.d(TAG, "purgeRoomTables: Seluruh tabel transaksi & stok lokal berhasil dikosongkan.")
        } catch (e: Exception) {
            Log.e(TAG, "purgeRoomTables error: ${e.message}")
        } finally {
            writableDb.endTransaction()
        }
    }

    /**
     * RESET TOTAL DATABASE & CLOUD FIRESTORE UNTUK MODE PRODUKSI BERSIH
     * 1. Mengosongkan seluruh SQLite lokal
     * 2. Menghapus seluruh dokumen transaksi di Cloud Firestore
     * 3. Mengirim sinyal Global Reset agar semua HP lain otomatis ikut bersih
     * 4. Menyetel peran akun ke Super Admin
     */
    suspend fun factoryResetForProduction(context: android.content.Context, database: AppDatabase) {
        try {
            isApplyingRemoteChanges = true

            // 1. Kosongkan Room lokal
            purgeRoomTables(database)

            // 2. Kosongkan seluruh koleksi di Cloud Firestore
            val collections = listOf(
                "products", "customers", "suppliers", "invoices",
                "invoice_items", "payments", "surat_jalan",
                "cashflow_transactions", "debts", "production_tasks",
                "retur_barang", "prospek", "hpp_customer", "hpp_standar"
            )

            for (colName in collections) {
                try {
                    val snapshot = firestore.collection(colName).get().await()
                    for (doc in snapshot.documents) {
                        try {
                            doc.reference.delete().await()
                        } catch (_: Exception) {}
                    }
                    Log.d(TAG, "Pembersihan Cloud koleksi $colName selesai (${snapshot.size()} dokumen).")
                } catch (e: Exception) {
                    Log.e(TAG, "Gagal mengosongkan koleksi Cloud $colName: ${e.message}")
                }
            }

            // 3. Kirimkan sinyal Global Reset ke Cloud Firestore
            val resetTime = System.currentTimeMillis()
            try {
                firestore.collection("system").document("meta").set(
                    mapOf(
                        "lastResetTimestamp" to resetTime,
                        "resetBy" to com.gudangku.admin.auth.FirebaseAuthManager.getCurrentUserEmail()
                    ),
                    SetOptions.merge()
                ).await()
            } catch (e: Exception) {
                Log.e(TAG, "Gagal menulis sinyal reset ke Firestore: ${e.message}")
            }

            // Simpan timestamp reset lokal
            val prefs = context.getSharedPreferences("indopack_sync_prefs", android.content.Context.MODE_PRIVATE)
            prefs.edit().putLong("last_local_reset_timestamp", resetTime).apply()

            // 4. Pastikan peran pengguna menjadi Super Admin
            com.gudangku.admin.auth.FirebaseAuthManager.setCurrentRole(
                context,
                com.gudangku.admin.auth.UserRole.SUPER_ADMIN
            )

            Log.d(TAG, "Factory reset untuk mode produksi berhasil!")
        } catch (e: Exception) {
            Log.e(TAG, "Gagal melakukan factory reset: ${e.message}")
            throw e
        } finally {
            isApplyingRemoteChanges = false
        }
    }
}

/** Stok gabungan: nilai cloud + perubahan lokal yang belum terkirim (stok lokal - stok terakhir yang sama dengan cloud). */
internal fun gabungStok(remote: Int, lokal: Int?, lokalTersinkron: Int?): Int =
    remote + ((lokal ?: 0) - (lokalTersinkron ?: lokal ?: 0))
