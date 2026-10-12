package com.gudangku.admin.ui

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Text
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class PaymentTermsChipsComposeUiTest {

    @get:Rule
    val composeTestRule = createComposeRule()

    @Test
    fun testPaymentTermsChipsSelectionAndSwitching() {
        var selectedTerm = "CASH"

        composeTestRule.setContent {
            var currentTerm by remember { mutableStateOf(selectedTerm) }

            Row(
                modifier = Modifier.horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                listOf(
                    Pair("CASH", "Lunas Tunai"),
                    Pair("DP_COD", "DP + COD"),
                    Pair("TEMPO_7", "Tempo 7 Hari"),
                    Pair("TEMPO_14", "Tempo 14 Hari"),
                    Pair("TEMPO_30", "Tempo 30 Hari")
                ).forEach { (key, label) ->
                    FilterChip(
                        selected = currentTerm == key,
                        onClick = {
                            currentTerm = key
                            selectedTerm = key
                        },
                        label = { Text(label) }
                    )
                }
            }
        }

        // 1. Awalnya CASH terpilih
        composeTestRule.onNodeWithText("Lunas Tunai").assertIsSelected()

        // 2. Klik DP + COD
        composeTestRule.onNodeWithText("DP + COD").performClick()
        composeTestRule.onNodeWithText("DP + COD").assertIsSelected()
        assertEquals("DP_COD", selectedTerm)

        // 3. Klik Tempo 7 Hari
        composeTestRule.onNodeWithText("Tempo 7 Hari").performClick()
        composeTestRule.onNodeWithText("Tempo 7 Hari").assertIsSelected()
        assertEquals("TEMPO_7", selectedTerm)

        // 4. Klik Tempo 30 Hari
        composeTestRule.onNodeWithText("Tempo 30 Hari").performClick()
        composeTestRule.onNodeWithText("Tempo 30 Hari").assertIsSelected()
        assertEquals("TEMPO_30", selectedTerm)
    }
}
