package com.gudangku.admin.ui.screens.auth

import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowForward
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusDirection
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.gudangku.admin.auth.FirebaseAuthManager
import com.gudangku.admin.ui.theme.*
import kotlinx.coroutines.launch

/**
 * LoginScreen yang disesuaikan secara presisi dengan desain Stitch:
 * stitch_cupprint_admin_inventory_manager (6)
 *
 * Fokus murni pada autentikasi:
 * - Email & Password input yang bersih dan simetris
 * - Tombol "Lupa Sandi?" fungsional (Firebase Auth reset)
 * - Checkbox "Ingat di perangkat ini"
 * - Tombol utama "Masuk ke Sistem"
 * - Bebas dari tombol peran, mode tamu, dan elemen UI yang tidak perlu.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun LoginScreen(
    onLoginSuccess: () -> Unit
) {
    val context = LocalContext.current
    val focusManager = LocalFocusManager.current
    val scope = rememberCoroutineScope()

    var email by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var isPasswordVisible by remember { mutableStateOf(false) }
    var rememberMe by remember { mutableStateOf(true) }
    var isLoading by remember { mutableStateOf(false) }
    var errorMessage by remember { mutableStateOf<String?>(null) }

    var showForgotPasswordDialog by remember { mutableStateOf(false) }
    var resetEmail by remember { mutableStateOf("") }
    var isSendingReset by remember { mutableStateOf(false) }
    var resetResultMessage by remember { mutableStateOf<String?>(null) }
    var resetResultSuccess by remember { mutableStateOf(false) }

    // Stitch Exact Palette
    val stitchPrimary = Color(0xFF690008)
    val stitchPrimaryContainer = Color(0xFF8B1A1A)
    val stitchSurface = Color(0xFFF7F9FB)
    val stitchContainerLow = Color(0xFFF2F4F6)
    val stitchCardBg = Color.White
    val stitchOnSurface = Color(0xFF191C1E)
    val stitchOnSurfaceVariant = Color(0xFF58413F)
    val stitchOutline = Color(0xFF8C716E)
    val stitchBorder = Color(0xFFE0E3E5)

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(stitchSurface)
            .statusBarsPadding()
            .navigationBarsPadding()
            .padding(horizontal = 20.dp),
        contentAlignment = Alignment.Center
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .widthIn(max = 420.dp)
                .verticalScroll(rememberScrollState()),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center
        ) {
            Spacer(modifier = Modifier.height(24.dp))

            // 1. EMBLEM LOGO (Stitch Soft Circular Glow)
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier.padding(bottom = 12.dp)
            ) {
                // Glow ambient lembut (secondary-fixed 50%)
                Box(
                    modifier = Modifier
                        .size(108.dp)
                        .clip(CircleShape)
                        .background(Color(0xFFFFDAD5).copy(alpha = 0.55f))
                )
                // Container lingkaran putih dengan elevasi dan border
                Surface(
                    shape = CircleShape,
                    color = Color.White,
                    shadowElevation = 3.dp,
                    border = androidx.compose.foundation.BorderStroke(2.dp, Color.White),
                    modifier = Modifier.size(96.dp)
                ) {
                    androidx.compose.foundation.Image(
                        painter = androidx.compose.ui.res.painterResource(id = com.gudangku.admin.R.drawable.logo_cupprint),
                        contentDescription = "IndoPack Lestari Logo",
                        modifier = Modifier
                            .fillMaxSize()
                            .clip(CircleShape)
                    )
                }
            }

            // BRAND TITLE & SUBTITLE
            Text(
                text = "INDOPACK LESTARI",
                fontSize = 20.sp,
                fontWeight = FontWeight.Bold,
                color = stitchPrimary,
                letterSpacing = 1.sp
            )

            Text(
                text = "Sistem Manajemen Gudang & Finansial Pabrik",
                fontSize = 12.sp,
                color = stitchOnSurfaceVariant,
                modifier = Modifier.padding(top = 4.dp, bottom = 24.dp)
            )

            // 2. MAIN LOGIN CARD (Container Stitch)
            Surface(
                shape = RoundedCornerShape(16.dp),
                color = stitchCardBg,
                border = androidx.compose.foundation.BorderStroke(1.dp, stitchBorder),
                shadowElevation = 2.dp,
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(20.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp)
                ) {
                    // Error Notice
                    if (errorMessage != null) {
                        Surface(
                            shape = RoundedCornerShape(8.dp),
                            color = Color(0xFFFEF2F2),
                            border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFFFCA5A5)),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Row(
                                modifier = Modifier.padding(10.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Icon(
                                    imageVector = Icons.Default.ErrorOutline,
                                    contentDescription = null,
                                    tint = stitchPrimary,
                                    modifier = Modifier.size(18.dp)
                                )
                                Spacer(modifier = Modifier.width(8.dp))
                                Text(
                                    text = errorMessage!!,
                                    color = Color(0xFF991B1B),
                                    fontSize = 12.sp,
                                    lineHeight = 16.sp
                                )
                            }
                        }
                    }

                    // Field 1: Email
                    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(
                            text = "Email",
                            fontSize = 12.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = stitchOnSurface
                        )
                        OutlinedTextField(
                            value = email,
                            onValueChange = {
                                email = it
                                errorMessage = null
                            },
                            placeholder = { Text("nama@indopack.co.id", fontSize = 13.sp, color = stitchOutline) },
                            leadingIcon = {
                                Icon(Icons.Default.Mail, contentDescription = null, tint = stitchOutline, modifier = Modifier.size(18.dp))
                            },
                            singleLine = true,
                            keyboardOptions = KeyboardOptions(
                                keyboardType = KeyboardType.Email,
                                imeAction = ImeAction.Next
                            ),
                            keyboardActions = KeyboardActions(
                                onNext = { focusManager.moveFocus(FocusDirection.Down) }
                            ),
                            shape = RoundedCornerShape(10.dp),
                            colors = OutlinedTextFieldDefaults.colors(
                                focusedContainerColor = stitchContainerLow,
                                unfocusedContainerColor = stitchContainerLow,
                                focusedBorderColor = stitchPrimary,
                                unfocusedBorderColor = Color.Transparent
                            ),
                            modifier = Modifier.fillMaxWidth()
                        )
                    }

                    // Field 2: Kata Sandi
                    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                text = "Kata Sandi",
                                fontSize = 12.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = stitchOnSurface
                            )
                            Text(
                                text = "Lupa Sandi?",
                                fontSize = 12.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = stitchPrimary,
                                modifier = Modifier.clickable {
                                    resetEmail = email.trim()
                                    resetResultMessage = null
                                    showForgotPasswordDialog = true
                                }
                            )
                        }

                        OutlinedTextField(
                            value = password,
                            onValueChange = {
                                password = it
                                errorMessage = null
                            },
                            placeholder = { Text("Masukkan kata sandi", fontSize = 13.sp, color = stitchOutline) },
                            leadingIcon = {
                                Icon(Icons.Default.Lock, contentDescription = null, tint = stitchOutline, modifier = Modifier.size(18.dp))
                            },
                            trailingIcon = {
                                IconButton(onClick = { isPasswordVisible = !isPasswordVisible }) {
                                    Icon(
                                        imageVector = if (isPasswordVisible) Icons.Default.VisibilityOff else Icons.Default.Visibility,
                                        contentDescription = null,
                                        tint = stitchOutline,
                                        modifier = Modifier.size(18.dp)
                                    )
                                }
                            },
                            visualTransformation = if (isPasswordVisible) VisualTransformation.None else PasswordVisualTransformation(),
                            singleLine = true,
                            keyboardOptions = KeyboardOptions(
                                keyboardType = KeyboardType.Password,
                                imeAction = ImeAction.Done
                            ),
                            keyboardActions = KeyboardActions(
                                onDone = { focusManager.clearFocus() }
                            ),
                            shape = RoundedCornerShape(10.dp),
                            colors = OutlinedTextFieldDefaults.colors(
                                focusedContainerColor = stitchContainerLow,
                                unfocusedContainerColor = stitchContainerLow,
                                focusedBorderColor = stitchPrimary,
                                unfocusedBorderColor = Color.Transparent
                            ),
                            modifier = Modifier.fillMaxWidth()
                        )
                    }

                    // Remember Me Checkbox
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { rememberMe = !rememberMe },
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Checkbox(
                            checked = rememberMe,
                            onCheckedChange = { rememberMe = it },
                            colors = CheckboxDefaults.colors(checkedColor = stitchPrimary)
                        )
                        Spacer(modifier = Modifier.width(4.dp))
                        Text(
                            text = "Ingat di perangkat ini",
                            fontSize = 12.sp,
                            color = stitchOnSurfaceVariant
                        )
                    }

                    // Primary Button (CTA Masuk ke Sistem)
                    Button(
                        onClick = {
                            if (email.isBlank() || password.isBlank()) {
                                errorMessage = "Email dan kata sandi wajib diisi!"
                                return@Button
                            }
                            isLoading = true
                            errorMessage = null
                            scope.launch {
                                val result = FirebaseAuthManager.signIn(email, password)
                                isLoading = false
                                if (result.isSuccess) {
                                    val userEmail = result.getOrNull()?.email ?: ""
                                    // Ambil role dari Firestore dulu
                                    val firestoreRole = FirebaseAuthManager.fetchRoleFromFirestore(userEmail)
                                    if (firestoreRole != null) {
                                        // Gunakan role yang sudah disimpan di Firestore
                                        FirebaseAuthManager.setCurrentRole(context, firestoreRole)
                                    } else {
                                        // Firestore belum punya role → tentukan dari nama email
                                        val detectedRole = FirebaseAuthManager.determineRoleForEmail(userEmail)
                                        FirebaseAuthManager.setCurrentRole(context, detectedRole)
                                    }
                                    // Mulai sinkronisasi realtime dan unduh seluruh data dari Cloud ke device baru
                                    val app = context.applicationContext as com.gudangku.admin.GudangKuApp
                                    kotlinx.coroutines.CoroutineScope(kotlinx.coroutines.Dispatchers.IO).launch {
                                        com.gudangku.admin.sync.FirestoreSyncManager.startRealtimeSync(app.database, this)
                                        com.gudangku.admin.sync.FirestoreSyncManager.pullAllDataFromCloud(app.database)
                                    }

                                    Toast.makeText(context, "Selamat datang, $userEmail!", Toast.LENGTH_SHORT).show()
                                    onLoginSuccess()
                                } else {
                                    val err = result.exceptionOrNull()?.localizedMessage ?: "Gagal login. Periksa email, password, atau koneksi Anda."
                                    errorMessage = err
                                }
                            }
                        },
                        enabled = !isLoading,
                        shape = RoundedCornerShape(10.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = stitchPrimaryContainer),
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(48.dp)
                    ) {
                        if (isLoading) {
                            CircularProgressIndicator(
                                color = Color.White,
                                modifier = Modifier.size(20.dp),
                                strokeWidth = 2.dp
                            )
                        } else {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Text(
                                    text = "Masuk ke Sistem",
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = Color.White
                                )
                                Icon(
                                    imageVector = Icons.AutoMirrored.Filled.ArrowForward,
                                    contentDescription = null,
                                    tint = Color.White,
                                    modifier = Modifier.size(16.dp)
                                )
                            }
                        }
                    }
                }
            }

            Spacer(modifier = Modifier.height(24.dp))
        }
    }

    // Dialog Lupa Sandi (Real Firebase Auth Password Reset)
    if (showForgotPasswordDialog) {
        AlertDialog(
            onDismissRequest = {
                showForgotPasswordDialog = false
                resetResultMessage = null
            },
            title = {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Default.LockReset, contentDescription = null, tint = stitchPrimary, modifier = Modifier.size(22.dp))
                    Spacer(modifier = Modifier.width(8.dp))
                    Text("Reset Kata Sandi Akun", fontSize = 16.sp, fontWeight = FontWeight.Bold, color = stitchOnSurface)
                }
            },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text(
                        text = "Masukkan alamat email akun Anda. Kami akan mengirimkan tautan resmi dari Firebase Auth ke email Anda untuk mengatur ulang kata sandi baru.",
                        fontSize = 12.sp,
                        lineHeight = 17.sp,
                        color = stitchOnSurfaceVariant
                    )
                    OutlinedTextField(
                        value = resetEmail,
                        onValueChange = {
                            resetEmail = it
                            resetResultMessage = null
                        },
                        label = { Text("Email Akun Anda") },
                        placeholder = { Text("nama@indopack.co.id") },
                        leadingIcon = {
                            Icon(Icons.Default.Mail, contentDescription = null, tint = stitchOutline, modifier = Modifier.size(18.dp))
                        },
                        singleLine = true,
                        keyboardOptions = KeyboardOptions(
                            keyboardType = KeyboardType.Email,
                            imeAction = ImeAction.Done
                        ),
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(10.dp)
                    )
                    if (resetResultMessage != null) {
                        Surface(
                            shape = RoundedCornerShape(8.dp),
                            color = if (resetResultSuccess) Color(0xFFF0FDF4) else Color(0xFFFEF2F2),
                            border = androidx.compose.foundation.BorderStroke(1.dp, if (resetResultSuccess) Color(0xFF86EFAC) else Color(0xFFFCA5A5)),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Text(
                                text = resetResultMessage!!,
                                color = if (resetResultSuccess) Color(0xFF166534) else Color(0xFF991B1B),
                                fontSize = 12.sp,
                                modifier = Modifier.padding(10.dp)
                            )
                        }
                    }
                }
            },
            confirmButton = {
                Button(
                    onClick = {
                        val target = resetEmail.trim()
                        if (target.isBlank()) {
                            resetResultMessage = "Silakan masukkan email akun terlebih dahulu!"
                            resetResultSuccess = false
                            return@Button
                        }
                        isSendingReset = true
                        resetResultMessage = null
                        scope.launch {
                            val res = FirebaseAuthManager.sendPasswordReset(target)
                            isSendingReset = false
                            if (res.isSuccess) {
                                resetResultSuccess = true
                                resetResultMessage = "Tautan reset kata sandi telah dikirim ke $target. Silakan periksa inbox/spam email Anda."
                            } else {
                                resetResultSuccess = false
                                resetResultMessage = res.exceptionOrNull()?.localizedMessage ?: "Gagal mengirim link reset sandi. Pastikan email terdaftar."
                            }
                        }
                    },
                    enabled = !isSendingReset,
                    colors = ButtonDefaults.buttonColors(containerColor = stitchPrimaryContainer)
                ) {
                    if (isSendingReset) {
                        CircularProgressIndicator(color = Color.White, modifier = Modifier.size(18.dp), strokeWidth = 2.dp)
                    } else {
                        Text("Kirim Link Reset", color = Color.White)
                    }
                }
            },
            dismissButton = {
                OutlinedButton(
                    onClick = {
                        showForgotPasswordDialog = false
                        resetResultMessage = null
                    }
                ) {
                    Text("Tutup")
                }
            }
        )
    }
}
