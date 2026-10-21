package com.gudangku.admin.ui.components

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.GenericShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowForward
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.gudangku.admin.ui.theme.MonoFamily
import kotlinx.coroutines.delay
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/**
 * GudangKu v2 (desain DartPad owner): kartu putih berbayang lembut dengan sudut kanan-atas besar,
 * header yang mengecil saat di-scroll, bottom bar berlekuk dengan tombol + merah.
 */
object GK {
    val ink = Color(0xFF2C2C2A)
    val muted = Color(0xFF6B6A66)
    val ground = Color(0xFFF7F5F0)
    val line = Color(0xFFE9E6E0)
    val brand = Color(0xFFB61722)
    val brandDeep = Color(0xFF8E101A)
    val brandSoft = Color(0xFFFDE4E2)
    val onBrand = Color(0xFFFFDAD6)
    val success = Color(0xFF047857)
    val successDeep = Color(0xFF065F46)
    val successSoft = Color(0xFFD7F3E6)
    val amber = Color(0xFF92400E)
    val amberMid = Color(0xFFB45309)
    val amberSoft = Color(0xFFFEF3C7)
    val sky = Color(0xFF1D4F91)
    val skySoft = Color(0xFFE3EBF7)

    val radius = 16.dp

    /** Sudut khas: tiga sudut kecil, kanan-atas besar. */
    fun leaf(big: Dp = 48.dp) = RoundedCornerShape(topStart = 10.dp, topEnd = big, bottomEnd = 10.dp, bottomStart = 10.dp)

    val redGradient = Brush.linearGradient(listOf(brandDeep, brand))
    val greenGradient = Brush.linearGradient(listOf(successDeep, success))
    val amberGradient = Brush.linearGradient(listOf(amber, amberMid))
    val inkGradient = Brush.linearGradient(listOf(ink, Color(0xFF55524D)))
}

/** Kartu lembut. [leaf] = sudut kanan-atas besar, [gradient] = kartu berwarna dengan glow. */
@Composable
fun Panel(
    modifier: Modifier = Modifier,
    onClick: (() -> Unit)? = null,
    leaf: Dp? = null,
    gradient: Brush? = null,
    glow: Color = GK.brand,
    color: Color = Color.White,
    selected: Boolean = false,
    shadow: Boolean = true,
    padding: PaddingValues = PaddingValues(16.dp),
    content: @Composable ColumnScope.() -> Unit
) {
    val shape: Shape = if (leaf == null) RoundedCornerShape(GK.radius) else GK.leaf(leaf)
    val shadowMod = when {
        !shadow -> Modifier
        gradient != null -> Modifier.shadow(10.dp, shape, ambientColor = glow.copy(alpha = 0.35f), spotColor = glow.copy(alpha = 0.45f))
        else -> Modifier.shadow(4.dp, shape, ambientColor = GK.ink.copy(alpha = 0.10f), spotColor = GK.ink.copy(alpha = 0.14f))
    }
    Column(
        modifier
            .then(shadowMod)
            .clip(shape)
            .then(if (gradient != null) Modifier.background(gradient) else Modifier.background(color))
            .then(if (selected) Modifier.border(2.dp, GK.brand, shape) else Modifier)
            .then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier)
            .padding(padding),
        content = content
    )
}

/** Halaman dengan judul besar yang mengecil + memutih saat di-scroll. */
@Composable
fun SoftPage(
    title: String,
    modifier: Modifier = Modifier,
    subtitle: String? = null,
    leading: (@Composable () -> Unit)? = null,
    actions: @Composable RowScope.() -> Unit = {},
    bottomBar: (@Composable () -> Unit)? = null,
    horizontal: Dp = 16.dp,
    bottomInset: Dp = 24.dp,
    content: LazyListScope.() -> Unit
) {
    val state = rememberLazyListState()
    val t by remember {
        derivedStateOf { if (state.firstVisibleItemIndex > 0) 1f else (state.firstVisibleItemScrollOffset / 96f).coerceIn(0f, 1f) }
    }
    // App edge-to-edge: header digambar di bawah status bar, daftar mulai tepat di bawah header
    val statusBar = WindowInsets.statusBars.asPaddingValues().calculateTopPadding()
    Scaffold(containerColor = GK.ground, contentWindowInsets = WindowInsets(0, 0, 0, 0), bottomBar = { bottomBar?.invoke() }) { pad ->
        Box(Modifier.fillMaxSize().padding(pad)) {
            LazyColumn(
                state = state,
                modifier = modifier.fillMaxSize(),
                contentPadding = PaddingValues(start = horizontal, end = horizontal, top = statusBar + if (subtitle == null) 56.dp else 72.dp, bottom = bottomInset),
                content = content
            )
            Row(
                Modifier
                    .fillMaxWidth()
                    .shadow((6 * t).dp, RoundedCornerShape(bottomStart = 32.dp), spotColor = GK.ink.copy(alpha = 0.2f))
                    .background(Color.White.copy(alpha = t), RoundedCornerShape(bottomStart = 32.dp))
                    .statusBarsPadding()
                    .padding(start = if (leading == null) 20.dp else 4.dp, end = 8.dp, top = (14 - 6 * t).dp, bottom = (14 - 6 * t).dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                leading?.invoke()
                Column(Modifier.weight(1f)) {
                    Text(title, fontSize = (26 - 6 * t).sp, fontWeight = FontWeight.ExtraBold, color = GK.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    if (subtitle != null) Text(subtitle, fontSize = 13.sp, color = GK.muted, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                actions()
            }
        }
    }
}

/** Judul seksi dengan aksi "Detail →" di kanan. */
@Composable
fun TitleView(title: String, action: String? = null, onAction: () -> Unit = {}) {
    Row(Modifier.fillMaxWidth().padding(start = 4.dp, top = 20.dp, bottom = 10.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(title, fontSize = 18.sp, fontWeight = FontWeight.Bold, color = GK.ink, modifier = Modifier.weight(1f))
        if (action != null) TextButton(onClick = onAction) {
            Text(action, fontWeight = FontWeight.Bold, color = GK.brand)
            Spacer(Modifier.width(2.dp))
            Icon(Icons.AutoMirrored.Filled.ArrowForward, contentDescription = null, tint = GK.brand, modifier = Modifier.size(18.dp))
        }
    }
}

/** Bar aksi bawah: putih, sudut atas membulat, bayangan ke atas. */
@Composable
fun GkBottomBar(content: @Composable ColumnScope.() -> Unit) {
    val shape = RoundedCornerShape(topStart = 24.dp, topEnd = 24.dp)
    Column(
        Modifier
            .fillMaxWidth()
            .shadow(12.dp, shape, spotColor = GK.ink.copy(alpha = 0.2f))
            .background(Color.White, shape)
            .navigationBarsPadding()
            .padding(start = 16.dp, end = 16.dp, top = 14.dp, bottom = 12.dp),
        content = content
    )
}

/** Masuk bertahap: fade + geser 30dp dari bawah, berurutan per [index]. */
fun Modifier.entrance(index: Int): Modifier = composed {
    val v = remember { Animatable(0f) }
    LaunchedEffect(Unit) {
        delay(70L * index.coerceIn(0, 8))
        v.animateTo(1f, tween(420, easing = FastOutSlowInEasing))
    }
    graphicsLayer { alpha = v.value; translationY = 30.dp.toPx() * (1 - v.value) }
}

/** Cincin progres melingkar dengan isi di tengah. */
@Composable
fun ArcRing(
    value: Float,
    size: Dp = 112.dp,
    stroke: Dp = 10.dp,
    color: Color = GK.brand,
    track: Color = GK.brandSoft,
    content: @Composable BoxScope.() -> Unit = {}
) {
    val v by animateFloatAsState(value.coerceIn(0f, 1f), tween(900), label = "arc")
    Box(Modifier.size(size), contentAlignment = Alignment.Center) {
        Canvas(Modifier.fillMaxSize()) {
            val w = stroke.toPx()
            val r = Rect(Offset(w / 2, w / 2), Size(this.size.width - w, this.size.height - w))
            drawArc(track, 0f, 360f, false, r.topLeft, r.size, style = Stroke(w))
            drawArc(color, -90f, 360f * v, false, r.topLeft, r.size, style = Stroke(w, cap = StrokeCap.Round))
        }
        content()
    }
}

/** Statistik dengan garis aksen vertikal di kiri. */
@Composable
fun AccentStat(label: String, value: String, modifier: Modifier = Modifier, note: String? = null, color: Color = GK.brand, icon: ImageVector? = null) {
    Row(modifier.height(IntrinsicSize.Min)) {
        Box(Modifier.width(3.dp).fillMaxHeight().clip(RoundedCornerShape(4.dp)).background(color.copy(alpha = 0.55f)))
        Spacer(Modifier.width(10.dp))
        Column {
            Text(label, fontSize = 13.sp, color = GK.muted, fontWeight = FontWeight.SemiBold)
            Row(verticalAlignment = Alignment.CenterVertically) {
                if (icon != null) { Icon(icon, null, tint = color, modifier = Modifier.size(18.dp)); Spacer(Modifier.width(4.dp)) }
                Text(value, fontSize = 19.sp, fontWeight = FontWeight.ExtraBold, color = GK.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            if (note != null) Text(note, fontSize = 12.sp, color = GK.muted)
        }
    }
}

/** Angka kecil dengan meteran tipis di bawahnya. */
@Composable
fun MiniMeter(label: String, value: Float, caption: String, color: Color = GK.brand) {
    Column {
        Text(label, fontSize = 15.sp, fontWeight = FontWeight.ExtraBold, color = GK.ink)
        Spacer(Modifier.height(6.dp))
        Box(Modifier.width(72.dp).height(4.dp).clip(RoundedCornerShape(4.dp)).background(color.copy(alpha = 0.18f))) {
            Box(Modifier.fillMaxHeight().fillMaxWidth(value.coerceIn(0f, 1f)).background(color))
        }
        Spacer(Modifier.height(6.dp))
        Text(caption, fontSize = 12.sp, color = GK.muted, fontWeight = FontWeight.SemiBold)
    }
}

/** Deret chip: terpilih = merah penuh, lainnya = garis merah. */
@Composable
fun <T> ChipToggle(items: List<Pair<T, String>>, value: T, onChange: (T) -> Unit, modifier: Modifier = Modifier) {
    Row(modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        items.forEach { (v, label) ->
            val on = v == value
            Text(
                label,
                fontSize = 14.sp, fontWeight = FontWeight.Bold, color = if (on) Color.White else GK.brand,
                modifier = Modifier
                    .clip(RoundedCornerShape(99.dp))
                    .background(if (on) GK.brand else Color.White)
                    .border(1.2.dp, GK.brand, RoundedCornerShape(99.dp))
                    .clickable(role = Role.Tab) { onChange(v) }
                    .semantics { selected = on }
                    .padding(horizontal = 18.dp, vertical = 12.dp)
            )
        }
    }
}

/** Nomor dokumen monospace. [strong] = merah (nomor utama). */
@Composable
fun CodeTag(code: String, strong: Boolean = false) {
    Text(
        code, fontFamily = MonoFamily, fontSize = 12.sp, fontWeight = FontWeight.SemiBold,
        color = if (strong) GK.brandDeep else GK.ink,
        modifier = Modifier.clip(RoundedCornerShape(8.dp)).background(if (strong) GK.brandSoft else GK.ground).padding(horizontal = 8.dp, vertical = 4.dp)
    )
}

enum class PillTone(val fg: Color, val bg: Color) {
    Success(GK.success, GK.successSoft), Brand(GK.brandDeep, GK.brandSoft), Amber(GK.amber, GK.amberSoft),
    Sky(GK.sky, GK.skySoft), Gray(GK.muted, GK.ground)
}

@Composable
fun Pill(text: String, tone: PillTone = PillTone.Success, icon: ImageVector? = null) {
    Row(
        Modifier.clip(RoundedCornerShape(99.dp)).background(tone.bg).padding(horizontal = 10.dp, vertical = 5.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        if (icon != null) { Icon(icon, null, tint = tone.fg, modifier = Modifier.size(14.dp)); Spacer(Modifier.width(4.dp)) }
        Text(text, fontSize = 12.sp, fontWeight = FontWeight.Bold, color = tone.fg, maxLines = 1)
    }
}

/** Garis pemisah tipis membulat (2dp, warna ground). */
@Composable
fun SoftDivider(modifier: Modifier = Modifier) {
    Box(modifier.fillMaxWidth().height(2.dp).clip(RoundedCornerShape(4.dp)).background(GK.ground))
}

/** Baris label kiri, nilai kanan. */
@Composable
fun KV(label: String, value: String, strong: Boolean = false, valueColor: Color = GK.ink, icon: ImageVector? = null) {
    Row(Modifier.fillMaxWidth().padding(vertical = 7.dp), verticalAlignment = if (icon == null) Alignment.Top else Alignment.CenterVertically) {
        if (icon != null) {
            Box(Modifier.size(32.dp).clip(RoundedCornerShape(10.dp)).background(GK.brandSoft), contentAlignment = Alignment.Center) {
                Icon(icon, null, tint = GK.brand, modifier = Modifier.size(18.dp))
            }
            Spacer(Modifier.width(12.dp))
        }
        Text(label, fontSize = 14.sp, color = GK.muted, modifier = Modifier.weight(1f))
        Spacer(Modifier.width(16.dp))
        Text(value, fontSize = if (strong) 18.sp else 14.sp, fontWeight = if (strong) FontWeight.ExtraBold else FontWeight.SemiBold, color = valueColor, textAlign = TextAlign.End)
    }
}

@Composable
fun RoundIconBtn(icon: ImageVector, description: String, onClick: (() -> Unit)?, filled: Boolean = false) {
    val on = onClick != null
    Box(Modifier.size(52.dp), contentAlignment = Alignment.Center) {
        Box(
            Modifier
                .size(38.dp)
                .shadow(if (on) 1.dp else 0.dp, CircleShape)
                .clip(CircleShape)
                .background(if (filled) (if (on) GK.brand else GK.line) else Color.White)
                .clickable(enabled = on, role = Role.Button) { onClick?.invoke() }
                .semantics { contentDescription = description },
            contentAlignment = Alignment.Center
        ) {
            Icon(icon, null, tint = if (filled) Color.White else if (on) GK.brand else GK.muted, modifier = Modifier.size(20.dp))
        }
    }
}

/** Penghitung: tombol bulat -/+ dan angka besar. [danger] = merah kalau > 0 (reject). */
@Composable
fun Counter(label: String, value: Int, onChange: (Int) -> Unit, min: Int = 0, max: Int = 999_999, step: Int = 1, danger: Boolean = false) {
    val hot = danger && value > 0
    Column {
        Text(label, fontSize = 12.sp, color = GK.muted, fontWeight = FontWeight.SemiBold)
        Spacer(Modifier.height(6.dp))
        Row(Modifier.height(52.dp).clip(RoundedCornerShape(26.dp)).background(if (hot) GK.brandSoft else GK.ground), verticalAlignment = Alignment.CenterVertically) {
            RoundIconBtn(Icons.Default.Remove, "Kurangi $label", if (value > min) ({ onChange((value - step).coerceAtLeast(min)) }) else null)
            Text("$value", fontSize = 19.sp, fontWeight = FontWeight.ExtraBold, color = if (hot) GK.brand else GK.ink, textAlign = TextAlign.Center, modifier = Modifier.weight(1f))
            RoundIconBtn(Icons.Default.Add, "Tambah $label", if (value < max) ({ onChange((value + step).coerceAtMost(max)) }) else null)
        }
    }
}

/** Jejak tahap (mis. PO: Dibuat, Dikirim, Diterima, Faktur). [done] = jumlah tahap yang sudah lewat (1..labels.size). */
@Composable
fun StageTrack(labels: List<String>, done: Int) {
    Row(Modifier.fillMaxWidth().semantics { contentDescription = "Tahap: ${labels.getOrNull(done - 1) ?: "-"} selesai" }) {
        labels.forEachIndexed { i, label ->
            val isDone = i < done
            val isNext = i == done
            Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.weight(1f).height(3.dp).background(if (i == 0) Color.Transparent else if (i < done) GK.brand else GK.line))
                    Box(
                        Modifier.size(20.dp).clip(CircleShape).background(if (isDone) GK.brand else Color.White)
                            .border(2.5.dp, if (isDone || isNext) GK.brand else GK.line, CircleShape),
                        contentAlignment = Alignment.Center
                    ) { if (isDone) Icon(Icons.Default.Check, null, tint = Color.White, modifier = Modifier.size(12.dp)) }
                    Box(Modifier.weight(1f).height(3.dp).background(if (i == labels.lastIndex) Color.Transparent else if (i < done - 1) GK.brand else GK.line))
                }
                Spacer(Modifier.height(6.dp))
                Text(label, fontSize = 11.sp, fontWeight = if (isNext) FontWeight.ExtraBold else FontWeight.SemiBold, color = if (isNext) GK.brand else if (isDone) GK.ink else GK.muted)
            }
        }
    }
}

/** Inisial dalam kotak bergradien (customer / supplier). */
@Composable
fun Monogram(text: String, size: Dp = 48.dp, brush: Brush = GK.redGradient) {
    Box(Modifier.size(size).clip(RoundedCornerShape(size * 0.32f)).background(brush), contentAlignment = Alignment.Center) {
        Text(text, color = Color.White, fontWeight = FontWeight.ExtraBold, fontSize = (size.value * 0.36f).sp)
    }
}

fun inisial(nama: String): String =
    nama.split(' ', '.', '-').filter { it.isNotBlank() && it.first().isLetterOrDigit() }.take(2).joinToString("") { it.first().uppercase() }.ifEmpty { "?" }

// ═════════════════════════ Bottom bar berlekuk ═════════════════════════

data class GkNavItem(val route: String, val label: String, val icon: ImageVector, val iconOn: ImageVector = icon)

/** Lekukan di tengah tepi atas untuk tombol + (radius 40dp). */
private val NotchShape = GenericShape { size, _ ->
    val d = size.height / 66f // tinggi bar 66dp -> px per dp
    val r = 40f * d
    val corner = 30f * d
    val a = 0.42f
    val c = size.width / 2
    val aDeg = a * 180f / PI.toFloat()
    moveTo(0f, corner)
    quadraticTo(0f, 0f, corner, 0f)
    lineTo(c - r - 14 * d, 0f)
    quadraticTo(c - r - 2 * d, 0f, c - r * cos(a), r * sin(a))
    arcTo(Rect(Offset(c, 0f), r), 180f - aDeg, -(180f - 2 * aDeg), false)
    quadraticTo(c + r + 2 * d, 0f, c + r + 14 * d, 0f)
    lineTo(size.width - corner, 0f)
    quadraticTo(size.width, 0f, size.width, corner)
    lineTo(size.width, size.height)
    lineTo(0f, size.height)
    close()
}

@Composable
fun NotchedNav(items: List<GkNavItem>, current: String?, onTap: (GkNavItem) -> Unit, onAdd: () -> Unit) {
    val half = (items.size + 1) / 2
    @Composable
    fun RowScope.Tab(item: GkNavItem) {
        val on = item.route == current
        val dot by animateDpAsState(if (on) 6.dp else 0.dp, label = "dot")
        Column(
            Modifier.weight(1f).fillMaxHeight().clickable(role = Role.Tab) { onTap(item) }.semantics { selected = on },
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center
        ) {
            Icon(if (on) item.iconOn else item.icon, item.label, tint = if (on) GK.brand else GK.muted, modifier = Modifier.size(if (on) 28.dp else 26.dp))
            Spacer(Modifier.height(3.dp))
            Text(item.label, fontSize = 11.sp, fontWeight = if (on) FontWeight.ExtraBold else FontWeight.SemiBold, color = if (on) GK.brand else GK.muted, maxLines = 1)
            Spacer(Modifier.height(3.dp))
            Box(Modifier.size(dot).clip(CircleShape).background(GK.brand))
        }
    }
    Box(Modifier.fillMaxWidth()) {
        Column(Modifier.padding(top = 31.dp).fillMaxWidth()) {
            Row(
                Modifier.fillMaxWidth().height(66.dp)
                    .shadow(16.dp, NotchShape, spotColor = GK.ink.copy(alpha = 0.4f))
                    .background(Color.White, NotchShape)
            ) {
                // celah tombol + selalu tepat di tengah walau jumlah tab kiri/kanan beda
                Row(Modifier.weight(1f).fillMaxHeight()) { items.take(half).forEach { Tab(it) } }
                Spacer(Modifier.width(84.dp))
                Row(Modifier.weight(1f).fillMaxHeight()) { items.drop(half).forEach { Tab(it) } }
            }
            Spacer(Modifier.fillMaxWidth().background(Color.White).navigationBarsPadding())
        }
        Box(
            Modifier
                .align(Alignment.TopCenter)
                .size(62.dp)
                .shadow(12.dp, CircleShape, ambientColor = GK.brand.copy(alpha = 0.4f), spotColor = GK.brand.copy(alpha = 0.5f))
                .clip(CircleShape)
                .background(GK.redGradient)
                .clickable(role = Role.Button, onClick = onAdd)
                .semantics { contentDescription = "Buat baru" },
            contentAlignment = Alignment.Center
        ) { Icon(Icons.Default.Add, null, tint = Color.White, modifier = Modifier.size(32.dp)) }
    }
}

data class QuickAction(val icon: ImageVector, val title: String, val sub: String, val brush: Brush, val glow: Color, val onClick: () -> Unit)

/** Menu tombol +: kartu bergradien 2 kolom. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun QuickAddSheet(actions: List<QuickAction>, onDismiss: () -> Unit) {
    ModalBottomSheet(onDismissRequest = onDismiss, containerColor = GK.ground, shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp)) {
        Column(Modifier.padding(start = 16.dp, end = 16.dp, bottom = 16.dp).navigationBarsPadding()) {
            Text("Buat baru", fontSize = 20.sp, fontWeight = FontWeight.ExtraBold, color = GK.ink, modifier = Modifier.padding(start = 4.dp, bottom = 14.dp))
            actions.chunked(2).forEach { row ->
                Row(Modifier.fillMaxWidth().padding(bottom = 12.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    row.forEach { a ->
                        Panel(
                            modifier = Modifier.weight(1f), gradient = a.brush, glow = a.glow, leaf = 40.dp,
                            onClick = { onDismiss(); a.onClick() }
                        ) {
                            Box(Modifier.size(44.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.2f)), contentAlignment = Alignment.Center) {
                                Icon(a.icon, null, tint = Color.White)
                            }
                            Spacer(Modifier.height(14.dp))
                            Text(a.title, color = Color.White, fontSize = 16.sp, fontWeight = FontWeight.ExtraBold)
                            Text(a.sub, color = Color.White, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        }
                    }
                    if (row.size == 1) Spacer(Modifier.weight(1f))
                }
            }
        }
    }
}
