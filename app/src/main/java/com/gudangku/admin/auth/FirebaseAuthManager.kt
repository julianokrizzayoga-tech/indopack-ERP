package com.gudangku.admin.auth

import android.content.Context
import android.util.Log
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.auth.FirebaseUser
import kotlinx.coroutines.tasks.await

enum class UserRole(val displayName: String, val description: String) {
    SUPER_ADMIN("Super Admin", "Akses penuh seluruh sistem: omset, kas, stok, SPK, approval, dan invoice"),
    OPERATOR("Operator", "Akses operasional stok gudang, schedule SPK produksi, dan invoice"),
    AKUNTAN("Akuntan", "Akses pengelolaan arus kas (cashflow), stok barang, verifikasi bukti transaksi, dan surat jalan")
}

object FirebaseAuthManager {
    private const val TAG = "FirebaseAuthManager"
    private const val PREFS_NAME = "gudangku_auth_prefs"
    private const val KEY_ROLE = "user_role"

    private val auth: FirebaseAuth by lazy {
        FirebaseAuth.getInstance()
    }

    fun getCurrentUser(): FirebaseUser? = auth.currentUser

    fun isLoggedIn(): Boolean = auth.currentUser != null

    /** Owner: satu-satunya akun yang boleh ACC (margin, MOQ, diskon, pengeluaran) & memberi izin produksi tanpa DP. */
    // Operator tetap dari daftar (samakan dengan operatorEmails Flutter & isStaff() firestore.rules)
    private val OPERATOR_EMAILS = setOf("indopacklestari56@gmail.com")
    private val OWNER_EMAILS = setOf("andrisyah484@gmail.com", "julianokrizzayoga@gmail.com") // samakan dengan isOwner() di firestore.rules

    fun isOwner(): Boolean = auth.currentUser?.email?.trim()?.lowercase() in OWNER_EMAILS

    fun getCurrentUserEmail(): String {
        return auth.currentUser?.email ?: "Guest"
    }

    fun determineRoleForEmail(email: String): UserRole {
        val clean = email.trim().lowercase()
        return when {
            clean in OPERATOR_EMAILS -> UserRole.OPERATOR
            clean.contains("operator") || clean.contains("gudang") || clean.contains("staff") || clean.contains("produksi") -> UserRole.OPERATOR
            clean.contains("akuntan") || clean.contains("finance") || clean.contains("keuangan") || clean.contains("kasir") || clean.contains("accounting") -> UserRole.AKUNTAN
            else -> UserRole.SUPER_ADMIN
        }
    }

    fun getCurrentRole(context: Context): UserRole {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val roleStr = prefs.getString(KEY_ROLE, null)
        if (roleStr != null) {
            try {
                // Kembalikan role yang tersimpan secara langsung (SUPER_ADMIN, OPERATOR, atau AKUNTAN)
                return UserRole.valueOf(roleStr)
            } catch (e: Exception) {
                // roleStr tidak valid, fallback ke SUPER_ADMIN
            }
        }
        // Belum ada role tersimpan → default SUPER_ADMIN
        prefs.edit().putString(KEY_ROLE, UserRole.SUPER_ADMIN.name).apply()
        return UserRole.SUPER_ADMIN
    }

    fun resetRoleToSuperAdmin(context: Context) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().putString(KEY_ROLE, UserRole.SUPER_ADMIN.name).apply()
    }

    fun setCurrentRole(context: Context, role: UserRole) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().putString(KEY_ROLE, role.name).apply()
        val email = getCurrentUserEmail()
        if (email.isNotBlank() && email != "Guest") {
            try {
                com.google.firebase.firestore.FirebaseFirestore.getInstance()
                    .collection("users")
                    .document(email)
                    .set(
                        mapOf(
                            "email" to email,
                            "role" to role.name,
                            "updatedAt" to System.currentTimeMillis()
                        ),
                        com.google.firebase.firestore.SetOptions.merge()
                    )
            } catch (e: Exception) {
                Log.e(TAG, "Gagal sinkron role ke Firestore: ${e.message}")
            }
        }
    }

    suspend fun fetchRoleFromFirestore(email: String): UserRole? {
        return try {
            val doc = com.google.firebase.firestore.FirebaseFirestore.getInstance()
                .collection("users")
                .document(email.trim())
                .get()
                .await()
            val roleStr = doc.getString("role")
            if (roleStr != null) UserRole.valueOf(roleStr) else null
        } catch (e: Exception) {
            null
        }
    }

    suspend fun signIn(email: String, pass: String): Result<FirebaseUser> {
        return try {
            val authResult = auth.signInWithEmailAndPassword(email.trim(), pass).await()
            val user = authResult.user
            if (user != null) {
                Result.success(user)
            } else {
                Result.failure(Exception("Login gagal: Pengguna tidak ditemukan"))
            }
        } catch (e: Exception) {
            Log.e(TAG, "Sign in failed: ${e.message}", e)
            Result.failure(e)
        }
    }

    suspend fun sendPasswordReset(email: String): Result<Unit> {
        return try {
            auth.sendPasswordResetEmail(email.trim()).await()
            Result.success(Unit)
        } catch (e: Exception) {
            Log.e(TAG, "Password reset failed: ${e.message}", e)
            Result.failure(e)
        }
    }

    fun signOut(context: Context) {
        try {
            auth.signOut()
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            prefs.edit().remove(KEY_ROLE).apply()
        } catch (e: Exception) {
            Log.e(TAG, "Sign out error: ${e.message}", e)
        }
    }
}
