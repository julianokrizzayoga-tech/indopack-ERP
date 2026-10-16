package com.gudangku.admin

import com.gudangku.admin.sync.gabungStok
import org.junit.Assert.assertEquals
import org.junit.Test

class SyncStokTest {

    @Test
    fun twoPhonesSellingOfflineDoNotOverwriteEachOther() {
        // Stok awal 5.000 di cloud & kedua HP. HP A jual 1.000 offline, HP B jual 500 offline.
        // Cloud menerima selisih dari B lebih dulu (-500) -> 4.500. Lalu HP A menerima data cloud
        // sebelum selisihnya (-1.000) terkirim: stok A harus 3.500, bukan 4.500.
        assertEquals(3500, gabungStok(remote = 4500, lokal = 4000, lokalTersinkron = 5000))
    }

    @Test
    fun newProductFromCloudTakesCloudStock() {
        assertEquals(1200, gabungStok(remote = 1200, lokal = null, lokalTersinkron = null))
    }

    @Test
    fun noPendingChangeMeansCloudValue() {
        assertEquals(800, gabungStok(remote = 800, lokal = 900, lokalTersinkron = 900))
    }
}
