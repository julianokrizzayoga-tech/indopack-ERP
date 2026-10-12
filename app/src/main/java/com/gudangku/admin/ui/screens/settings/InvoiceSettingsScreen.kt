package com.gudangku.admin.ui.screens.settings

import android.widget.Toast
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.AccountBalance
import androidx.compose.material.icons.filled.Business
import androidx.compose.material.icons.filled.RestartAlt
import androidx.compose.material.icons.filled.Save
import androidx.compose.material.icons.filled.StickyNote2
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.navigation.NavController
import com.gudangku.admin.GudangKuApp
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.InvoiceTemplateSettings

/** Pengaturan template invoice: data perusahaan, detail bank, dan catatan default. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun InvoiceSettingsScreen(navController: NavController) {
    val context = LocalContext.current
    val repo = (context.applicationContext as GudangKuApp).repository
    val profile by repo.getCompanyProfileFlow().collectAsState(initial = null)

    val initial = remember(profile) { InvoiceTemplateSettings.load(context, profile) }
    var companyName by remember(initial) { mutableStateOf(initial.companyName) }
    var invoiceTitle by remember(initial) { mutableStateOf(initial.invoiceTitle) }
    var street by remember(initial) { mutableStateOf(initial.street) }
    var cityPostal by remember(initial) { mutableStateOf(initial.cityPostal) }
    var bankName by remember(initial) { mutableStateOf(initial.bankName) }
    var accountHolder by remember(initial) { mutableStateOf(initial.accountHolder) }
    var accountNumber by remember(initial) { mutableStateOf(initial.accountNumber) }
    var notes by remember(initial) { mutableStateOf(initial.notes) }

    val isDark = MaterialTheme.colorScheme.background.red < 0.5f
    val cardBg = if (isDark) CardDark else Color.White
    val borderCol = if (isDark) BorderDark else BorderLight
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Column {
                        Text("Pengaturan Invoice", fontSize = 16.sp, fontWeight = FontWeight.Bold)
                        Text("Atur template yang tercetak di invoice", fontSize = 11.sp, color = textSecondary)
                    }
                },
                navigationIcon = {
                    IconButton(onClick = { navController.popBackStack() }) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Kembali")
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = MaterialTheme.colorScheme.background)
            )
        },
        containerColor = MaterialTheme.colorScheme.background
    ) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .padding(horizontal = 16.dp)
                .verticalScroll(rememberScrollState()),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Spacer(Modifier.height(2.dp))

            TemplateSection("DATA PERUSAHAAN", Icons.Default.Business, cardBg, borderCol) {
                TemplateField("Nama Perusahaan", companyName) { companyName = it }
                TemplateField("Judul Invoice", invoiceTitle) { invoiceTitle = it }
                TemplateField("Alamat Jalan", street) { street = it }
                TemplateField("Kota & Kode Pos", cityPostal) { cityPostal = it }
            }

            TemplateSection("DETAIL BANK", Icons.Default.AccountBalance, cardBg, borderCol) {
                TemplateField("Nama Bank", bankName) { bankName = it }
                TemplateField("Nama Pemilik Rekening", accountHolder) { accountHolder = it }
                TemplateField("Nomor Rekening", accountNumber, KeyboardType.Number) { accountNumber = it }
            }

            TemplateSection("CATATAN DEFAULT", Icons.Default.StickyNote2, cardBg, borderCol) {
                Text(
                    "Satu catatan per baris. Otomatis dinomori di invoice.",
                    fontSize = 11.sp,
                    color = textSecondary
                )
                OutlinedTextField(
                    value = notes,
                    onValueChange = { notes = it },
                    label = { Text("Catatan / Note") },
                    minLines = 4,
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(8.dp)
                )
            }

            Button(
                onClick = {
                    InvoiceTemplateSettings.save(
                        context,
                        com.gudangku.admin.utils.InvoiceTemplate(
                            companyName, invoiceTitle, street, cityPostal,
                            bankName, accountHolder, accountNumber, notes
                        )
                    )
                    Toast.makeText(context, "Pengaturan invoice disimpan", Toast.LENGTH_SHORT).show()
                    navController.popBackStack()
                },
                modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
                shape = RoundedCornerShape(8.dp),
                colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
            ) {
                Icon(Icons.Default.Save, contentDescription = null, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(8.dp))
                Text("Simpan Pengaturan", fontWeight = FontWeight.Bold)
            }

            OutlinedButton(
                onClick = {
                    InvoiceTemplateSettings.reset(context)
                    val d = InvoiceTemplateSettings.defaults(profile)
                    companyName = d.companyName; invoiceTitle = d.invoiceTitle
                    street = d.street; cityPostal = d.cityPostal
                    bankName = d.bankName; accountHolder = d.accountHolder
                    accountNumber = d.accountNumber; notes = d.notes
                    Toast.makeText(context, "Dikembalikan ke default", Toast.LENGTH_SHORT).show()
                },
                modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
                shape = RoundedCornerShape(8.dp),
                border = BorderStroke(1.dp, borderCol)
            ) {
                Icon(Icons.Default.RestartAlt, contentDescription = null, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(8.dp))
                Text("Kembalikan ke Default", fontWeight = FontWeight.SemiBold)
            }

            Spacer(Modifier.height(30.dp))
        }
    }
}

@Composable
private fun TemplateSection(
    title: String,
    icon: ImageVector,
    cardBg: Color,
    borderCol: Color,
    content: @Composable ColumnScope.() -> Unit
) {
    Surface(
        shape = RoundedCornerShape(14.dp),
        color = cardBg,
        border = BorderStroke(1.dp, borderCol),
        modifier = Modifier.fillMaxWidth()
    ) {
        Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(icon, contentDescription = null, tint = ApexRed, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(8.dp))
                Text(title, fontSize = 11.sp, fontWeight = FontWeight.Bold, color = ApexRed, letterSpacing = 0.5.sp)
            }
            content()
        }
    }
}

@Composable
private fun TemplateField(
    label: String,
    value: String,
    keyboardType: KeyboardType = KeyboardType.Text,
    onChange: (String) -> Unit
) {
    OutlinedTextField(
        value = value,
        onValueChange = onChange,
        label = { Text(label) },
        singleLine = true,
        keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(keyboardType = keyboardType),
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(8.dp)
    )
}
