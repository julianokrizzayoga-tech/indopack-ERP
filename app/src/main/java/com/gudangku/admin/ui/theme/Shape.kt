package com.gudangku.admin.ui.theme

import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Shapes
import androidx.compose.ui.unit.dp

/**
 * Shape tokens extracted directly from Stitch "CupPrint Admin & Inventory Manager":
 * - Small elements (buttons, text fields, chips): rounded-lg (8.dp)
 * - Medium elements: rounded-md (12.dp)
 * - Major containers (cards, dialogs, modals, table wrappers): rounded-2xl (16.dp)
 * - Extra large surfaces: 24.dp
 */
val Shapes = Shapes(
    extraSmall = RoundedCornerShape(4.dp),
    small = RoundedCornerShape(8.dp),
    medium = RoundedCornerShape(12.dp),
    large = RoundedCornerShape(16.dp),
    extraLarge = RoundedCornerShape(24.dp)
)

object StitchShapes {
    val button = RoundedCornerShape(14.dp)
    val input = RoundedCornerShape(14.dp)
    val chip = RoundedCornerShape(8.dp)
    val cardSmall = RoundedCornerShape(10.dp)
    val card = RoundedCornerShape(14.dp)
    val cardLarge = RoundedCornerShape(16.dp)
    val dialog = RoundedCornerShape(16.dp)
    val badge = RoundedCornerShape(9999.dp)
}
