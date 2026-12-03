// Komponen GudangKu Pine Ledger. Nama widget = nama kelas di design/pine.css & artboard A-Komponen.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'format.dart' show parseAngka;

// ───────────────────────── Token ─────────────────────────

abstract final class GK {
  /// Mode gelap aktif (diatur app dari Pengaturan → Tampilan). Warna dibaca saat build.
  static bool gelap = false;
  static Color _w(int terang, int gelapnya) => Color(gelap ? gelapnya : terang);
  // Palet IndoPack Mobile ERP UI (Stitch): Cool Platinum + Obsidian + Crimson
  static Color get ink => _w(0xFF18181B, 0xFFF3F4F6);
  static Color get muted => _w(0xFF52525B, 0xFF9CA3AF);
  static Color get ground => _w(0xFFE8ECF2, 0xFF0F141F);
  static Color get line => _w(0xFFD5DCE4, 0xFF262D3D);
  static Color get red => _w(0xFF9B0B24, 0xFFE11D48);
  static Color get redDeep => _w(0xFF6B0718, 0xFFFB7185);
  static Color get redSoft => _w(0xFFFEF2F2, 0xFF3B111C);
  static Color get onRed => _w(0xFFFECDD3, 0xFFFECDD3);
  static Color get ok => _w(0xFF0D8A4E, 0xFF34D399);
  static Color get okDeep => _w(0xFF065F46, 0xFF6EE7B7);
  static Color get okSoft => _w(0xFFECFDF3, 0xFF0D281E);
  static Color get amber => _w(0xFF92400E, 0xFFFBBF24);
  static Color get amberMid => _w(0xFFD97706, 0xFFF59E0B);
  static Color get amberSoft => _w(0xFFFEF3C7, 0xFF3A2C10);
  static Color get sky => _w(0xFF0060AF, 0xFF60A5FA);
  static Color get skySoft => _w(0xFFEFF6FF, 0xFF172554);
  static Color get blue => _w(0xFF2563EB, 0xFF60A5FA);
  static Color get hint => _w(0xFF71717A, 0xFF9CA3AF);
  static Color get segBg => _w(0xFFF3F5F8, 0xFF1A202E);
  static Color get grid => _w(0xFFE2E8F0, 0xFF262D3D);
  static Color get surface => _w(0xFFFFFFFF, 0xFF151B28);

  static const font = 'PlusJakartaSans';
  // Stitch Design System melarang monospace; gunakan PlusJakartaSans + tabularFigures.
  static const mono = 'PlusJakartaSans';

  static const soft = [BoxShadow(color: Color(0x0A18181B), offset: Offset(0, 6), blurRadius: 16)];
  static const leaf = BorderRadius.all(Radius.circular(20));
  static const leafL = BorderRadius.all(Radius.circular(24));
  static final card = BorderRadius.circular(20);
}

/// Warna kartu bergradien (IndoPack Mobile ERP UI).
enum Tone {
  red(Color(0xFF9B0B24), Color(0xFF6B0718), Color(0x3D9B0B24)),
  amber(Color(0xFFD97706), Color(0xFF92400E), Color(0x38D97706)),
  ok(Color(0xFF0D8A4E), Color(0xFF065F46), Color(0x380D8A4E)),
  ink(Color(0xFF18181B), Color(0xFF27272A), Color(0x3818181B)),
  sky(Color(0xFF0060AF), Color(0xFF003D79), Color(0x380060AF));

  const Tone(this.from, this.to, this.shadow);
  final Color from, to, shadow;

  LinearGradient get gradient =>
      LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [from, to]);
  List<BoxShadow> get shadows => [BoxShadow(color: shadow, offset: const Offset(4, 10), blurRadius: 18)];
}

/// Warna lembut untuk pill, ikon, banner (.pill.amber dst).
enum Soft {
  ok,
  red,
  amber,
  sky,
  gray,
  ink,
  white;

  Color get bg => switch (this) {
        ok => GK.okSoft,
        red => GK.redSoft,
        amber => GK.amberSoft,
        sky => GK.skySoft,
        gray => GK.ground,
        ink => GK.ink,
        white => GK.surface,
      };

  Color get fg => switch (this) {
        ok => GK.ok,
        red => GK.redDeep,
        amber => GK.amber,
        sky => GK.sky,
        gray => GK.muted,
        ink => GK.gelap ? const Color(0xFF171614) : Colors.white,
        white => GK.red,
      };
}

/// Tema app; warna mengikuti GK.gelap (set dulu sebelum memanggil).
ThemeData gkTheme() {
  final kecerahan = GK.gelap ? Brightness.dark : Brightness.light;
  final base = ThemeData(
    useMaterial3: true,
    brightness: kecerahan,
    fontFamily: GK.font,
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF9B0B24),
      brightness: kecerahan,
      primary: GK.red,
      surface: GK.surface,
      onSurface: GK.ink,
    ),
    scaffoldBackgroundColor: GK.ground,
    canvasColor: GK.surface,
    cardColor: GK.surface,
    dividerColor: GK.line,
    dialogTheme: DialogThemeData(backgroundColor: GK.surface),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: GK.ground, modalBackgroundColor: GK.ground),
    popupMenuTheme: PopupMenuThemeData(color: GK.surface),
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: GK.ink, displayColor: GK.ink, fontFamily: GK.font),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: GK.gelap ? const Color(0xFF1E2536) : GK.ink,
      contentTextStyle: TextStyle(fontFamily: GK.font, fontWeight: FontWeight.w600, color: Colors.white),
    ),
    splashFactory: InkRipple.splashFactory,
  );
}

TextStyle get tMuted => TextStyle(color: GK.muted, fontSize: 13);
TextStyle get tSmall => TextStyle(color: GK.muted, fontSize: 12);
TextStyle get tB => TextStyle(fontWeight: FontWeight.w700, fontSize: 14);
TextStyle get tTitle => TextStyle(fontWeight: FontWeight.w800, fontSize: 16);

void toast(BuildContext context, String msg) =>
    ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text(msg)));

// ───────────────────────── Struktur halaman ─────────────────────────

/// Halaman standar: GkAppBar (.bar) + isi bergulir + bar aksi menempel (.bb) opsional.
class GkPage extends StatelessWidget {
  const GkPage({
    super.key,
    required this.title,
    this.subtitle,
    this.under,
    this.actions = const [],
    this.back = false,
    required this.children,
    this.bottom,
    this.padding = const EdgeInsets.fromLTRB(16, 14, 16, 24),
    this.onRefresh,
    this.docTitle = false,
  });

  final String title;
  final String? subtitle;

  /// Judul berupa nomor dokumen (monospace merah), mis. di Detail order.
  final bool docTitle;

  /// Baris kecil di bawah subjudul (mis. SyncBadge, OwnerTag).
  final Widget? under;
  final List<Widget> actions;
  final bool back;
  final List<Widget> children;
  final Widget? bottom;
  final EdgeInsets padding;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final list = ListView(padding: padding, children: children);
    return Scaffold(
      backgroundColor: GK.ground,
      body: SafeArea(
        bottom: bottom == null,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 768),
            child: Column(children: [
              GkAppBar(title: title, subtitle: subtitle, under: under, actions: actions, back: back, docTitle: docTitle),
              Expanded(child: onRefresh == null ? list : RefreshIndicator(onRefresh: onRefresh!, child: list)),
              ?bottom,
            ]),
          ),
        ),
      ),
    );
  }
}

class GkAppBar extends StatelessWidget {
  const GkAppBar({super.key, required this.title, this.subtitle, this.under, this.actions = const [], this.back = false, this.docTitle = false});

  final bool docTitle;
  final String title;
  final String? subtitle;
  final Widget? under;
  final List<Widget> actions;
  final bool back;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 64),
      padding: EdgeInsets.fromLTRB(back ? 12 : 16, 10, 12, 10),
      decoration: BoxDecoration(
        color: GK.surface,
        border: Border(bottom: BorderSide(color: GK.line)),
      ),
      child: Row(children: [
        if (back) ...[
          Semantics(
            button: true,
            label: 'Kembali',
            excludeSemantics: true,
            child: InkWell(
              onTap: () => Navigator.maybePop(context),
              customBorder: const CircleBorder(),
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: GK.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: GK.line),
                ),
                child: Icon(Icons.arrow_back_rounded, size: 19, color: GK.ink),
              ),
            ),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            if (docTitle)
              Text(
                title,
                style: TextStyle(
                  fontFamily: GK.font,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: GK.redDeep,
                ),
              )
            else
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: GK.font, fontSize: 16, fontWeight: FontWeight.w800, height: 1.2, color: GK.ink),
              ),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: GK.font, fontSize: 11.5, color: GK.muted, fontWeight: FontWeight.w500)),
              ),
            ?under == null ? null : Padding(padding: const EdgeInsets.only(top: 4), child: under),
          ]),
        ),
        ...actions,
      ]),
    );
  }
}

/// Tombol ikon 40×40 Stitch bulat, dengan badge angka opsional.
class GkIconButton extends StatelessWidget {
  const GkIconButton({super.key, required this.icon, required this.label, this.onTap, this.badge = 0, this.tonal = false, this.color});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final int badge;
  final bool tonal;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Semantics(
        button: true,
        label: badge > 0 ? '$label, $badge' : label,
        excludeSemantics: true,
        child: Material(
          color: tonal ? GK.segBg : GK.surface,
          shape: CircleBorder(side: BorderSide(color: GK.line)),
          elevation: 0,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
                Icon(icon, size: 19, color: color ?? GK.ink),
                if (badge > 0) Positioned(top: 3, right: 3, child: CountBadge(badge)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class CountBadge extends StatelessWidget {
  const CountBadge(this.n, {super.key});
  final int n;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 5),
        constraints: const BoxConstraints(minWidth: 16),
        decoration: BoxDecoration(color: GK.red, borderRadius: BorderRadius.circular(99)),
        child: Text(n > 99 ? '99+' : '$n',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800, height: 1.4)),
      );
}

/// Status sinkron kecil di bawah judul (.sync).
enum SyncState { ok, offline, running, gagal }

class SyncBadge extends StatelessWidget {
  const SyncBadge(this.state, this.text, {super.key});
  final SyncState state;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = switch (state) { SyncState.ok => GK.ok, SyncState.offline => GK.amberMid, SyncState.running => GK.sky, SyncState.gagal => GK.red };
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 7, height: 7, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
      const SizedBox(width: 5),
      Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: state == SyncState.offline ? GK.amber : c)),
    ]);
  }
}

/// Penanda fitur khusus Owner (.own).
class OwnerTag extends StatelessWidget {
  const OwnerTag({super.key, this.small = false});
  final bool small;

  @override
  Widget build(BuildContext context) => Container(
        height: small ? 18 : 22,
        padding: const EdgeInsets.fromLTRB(6, 0, 8, 0),
        decoration: BoxDecoration(color: GK.ink, borderRadius: BorderRadius.circular(99)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.key_rounded, size: small ? 11 : 13, color: Soft.ink.fg),
          const SizedBox(width: 3),
          Text('Owner', style: TextStyle(color: Soft.ink.fg, fontSize: small ? 10 : 11, fontWeight: FontWeight.w800)),
        ]),
      );
}

/// Judul bagian + tautan di kanan (.tv — gaya Stitch).
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action, this.onAction, this.trailing});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 16, 2, 8),
      child: Row(children: [
        Expanded(child: Text(title, style: TextStyle(fontFamily: GK.font, fontSize: 15, fontWeight: FontWeight.w800, color: GK.ink))),
        if (trailing != null) ...[trailing!, const SizedBox(width: 8)],
        if (action != null)
          InkWell(
            onTap: onAction,
            borderRadius: BorderRadius.circular(999),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(action!, style: TextStyle(fontFamily: GK.font, color: GK.red, fontWeight: FontWeight.w700, fontSize: 12.5)),
                const SizedBox(width: 3),
                Icon(Icons.arrow_forward_rounded, size: 15, color: GK.red),
              ]),
            ),
          ),
      ]),
    );
  }
}

// ───────────────────────── Kartu ─────────────────────────

/// Kartu putih (.card / .leaf / .leafL) atau bergradien bila [tone] diisi.
class GkCard extends StatelessWidget {
  const GkCard({
    super.key,
    required this.child,
    this.leaf = false,
    this.leafL = false,
    this.tone,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.margin,
    this.footer,
  });

  final Widget child;

  /// Bagian bawah selebar kartu tanpa padding (mis. Ribbon).
  final Widget? footer;
  final bool leaf, leafL;
  final Tone? tone;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final EdgeInsets? margin;

  BorderRadius get radius => leafL ? GK.leafL : (leaf ? GK.leaf : GK.card);

  @override
  Widget build(BuildContext context) {
    final deco = BoxDecoration(
      color: tone == null ? GK.surface : null,
      gradient: tone?.gradient,
      borderRadius: radius,
      border: tone == null ? Border.all(color: GK.line, width: 1) : null,
      boxShadow: tone?.shadows ?? (GK.gelap ? null : GK.soft),
    );
    Widget content = Padding(padding: padding, child: child);
    if (footer != null) {
      content = ClipRRect(
        borderRadius: radius,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [content, footer!]),
      );
    }
    if (tone != null) {
      content = DefaultTextStyle.merge(
        style: const TextStyle(color: Colors.white),
        child: IconTheme.merge(data: const IconThemeData(color: Colors.white), child: content),
      );
    }
    return Container(
      margin: margin,
      decoration: deco,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(onTap: onTap, borderRadius: radius, child: content),
      ),
    );
  }
}

/// Kartu tugas bergradien dengan ikon bulat (.task).
class TaskCard extends StatelessWidget {
  const TaskCard({super.key, required this.tone, required this.icon, required this.title, required this.sub, required this.amount, this.onTap});

  final Tone tone;
  final IconData icon;
  final String title, sub, amount;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const r = BorderRadius.all(Radius.circular(20));
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.1,
      child: SizedBox(
      width: 148,
      height: 204,
      child: Stack(children: [
        Positioned(
          top: 30,
          left: 0,
          right: 14,
          bottom: 10,
          child: Container(
            decoration: BoxDecoration(gradient: tone.gradient, borderRadius: r, boxShadow: tone.shadows),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onTap,
                borderRadius: r,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 42, 12, 14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800, height: 1.2)),
                    const SizedBox(height: 4),
                    Text(sub,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 12, height: 1.3)),
                    const Spacer(),
                    Text(amount, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                  ]),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          child: IgnorePointer(
            child: Container(width: 76, height: 76, decoration: const BoxDecoration(color: Color(0x33FFFFFF), shape: BoxShape.circle)),
          ),
        ),
        Positioned(
          top: 6,
          left: 10,
          child: IgnorePointer(
            child: Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: GK.surface,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: Color(0x332C2C2A), offset: Offset(2, 4), blurRadius: 8)],
              ),
              child: Icon(icon, color: tone.to),
            ),
          ),
        ),
      ]),
    ),
    );
  }
}

/// Deretan TaskCard yang bisa digeser.
class TaskStrip extends StatelessWidget {
  const TaskStrip({super.key, required this.children, this.empty = 'Semua beres untuk saat ini.'});
  final List<Widget> children;
  final String empty;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) {
      return GkCard(child: Row(children: [
        const IconBox(Icons.check_circle_rounded, soft: Soft.ok),
        const SizedBox(width: 12),
        Expanded(child: Text(empty, style: tB)),
      ]));
    }
    return SizedBox(
      height: 204,
      child: ListView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: const EdgeInsets.only(right: 16),
        children: children,
      ),
    );
  }
}

/// Kartu angka kecil (.stat) dengan ikon, nilai, label dan isi bawah (pill / sparkline).
class StatCard extends StatelessWidget {
  const StatCard({super.key, required this.icon, required this.soft, required this.value, required this.label, this.footer, this.onTap});

  final IconData icon;
  final Soft soft;
  final String value, label;
  final Widget? footer;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GkCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        IconBox(icon, soft: soft, size: 36, radius: 12, iconSize: 20, tint: true),
        const SizedBox(height: 10),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800))),
        Text(label, style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
        if (footer != null) Padding(padding: const EdgeInsets.only(top: 8), child: footer!),
      ]),
    );
  }
}

/// Kotak ikon berwarna lembut (.si / .li .ic).
class IconBox extends StatelessWidget {
  const IconBox(this.icon, {super.key, this.soft = Soft.red, this.size = 40, this.radius = 12, this.iconSize = 22, this.tint = false});

  final IconData icon;
  final Soft soft;
  final double size, radius, iconSize;

  /// Latar transparan 12% dari warna (gaya .si) alih-alih warna lembut penuh.
  final bool tint;

  @override
  Widget build(BuildContext context) {
    final fg = soft == Soft.red ? GK.red : (soft == Soft.amber ? GK.amberMid : soft.fg);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: tint && soft != Soft.ink ? fg.withValues(alpha: 0.12) : soft.bg,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(icon, size: iconSize, color: fg),
    );
  }
}

/// Grafik garis kecil di StatCard.
class Sparkline extends StatelessWidget {
  Sparkline(this.values, {super.key, Color? color}) : color = color ?? GK.sky;
  final List<double> values;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      SizedBox(height: 28, width: double.infinity, child: CustomPaint(painter: _SparkPainter(values, color)));
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.v, this.color);
  final List<double> v;
  final Color color;

  @override
  void paint(Canvas canvas, Size s) {
    if (v.length < 2) return;
    final mx = v.reduce(math.max), mn = v.reduce(math.min);
    final span = mx - mn == 0 ? 1 : mx - mn;
    final path = Path();
    for (var i = 0; i < v.length; i++) {
      final p = Offset(i / (v.length - 1) * s.width, 3 + (1 - (v[i] - mn) / span) * (s.height - 6));
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..strokeJoin = StrokeJoin.round..color = color);
  }

  @override
  bool shouldRepaint(covariant _SparkPainter old) => old.v != v;
}

/// Ring progres (.ring / .ring.s).
class GkRing extends StatelessWidget {
  GkRing({super.key, required this.value, this.size = 104, Color? color, Color? track, this.center, this.fill = Colors.white})
      : color = color ?? GK.red,
        track = track ?? GK.redSoft;

  final double value;
  final double size;
  final Color color, track, fill;
  final Widget? center;

  @override
  Widget build(BuildContext context) {
    final w = size >= 80 ? 10.0 : 6.0;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(value.clamp(0, 1).toDouble(), color, track, fill, w),
        child: Center(child: DefaultTextStyle.merge(textAlign: TextAlign.center, style: TextStyle(height: 1.15, fontSize: size >= 80 ? 14 : 12, fontWeight: size >= 80 ? null : FontWeight.w800), child: center ?? const SizedBox())),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.v, this.c, this.t, this.fill, this.w);
  final double v, w;
  final Color c, t, fill;

  @override
  void paint(Canvas canvas, Size s) {
    final r = s.width / 2;
    final center = Offset(r, r);
    canvas.drawCircle(center, r, Paint()..color = t);
    canvas.drawArc(Rect.fromCircle(center: center, radius: r), -math.pi / 2, 2 * math.pi * v, true, Paint()..color = c);
    canvas.drawCircle(center, r - w, Paint()..color = fill);
  }

  @override
  bool shouldRepaint(covariant _RingPainter o) => o.v != v || o.c != c || o.fill != fill;
}

// ───────────────────────── Label kecil ─────────────────────────

/// Pill status (.pill).
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.soft = Soft.ok, this.icon});
  final String text;
  final Soft soft;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: soft.bg, borderRadius: BorderRadius.circular(99)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 14, color: soft.fg), const SizedBox(width: 4)],
          Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: soft.fg)),
        ]),
      );
}

/// Nomor dokumen merah tabular (.no).
class DocNumber extends StatelessWidget {
  const DocNumber(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: TextStyle(
          fontFamily: GK.font,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
          color: GK.redDeep,
        ),
      );
}

/// Kode barang abu tabular (.code).
class CodeTag extends StatelessWidget {
  const CodeTag(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: GK.ground, borderRadius: BorderRadius.circular(8)),
        child: Text(
          text,
          style: TextStyle(
            fontFamily: GK.font,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: GK.muted,
          ),
        ),
      );
}

/// Badge margin 4 tingkat (.mrg.m1–m4): <10 perlu approval, 10–15 tipis, 15–25 normal, >25 bagus.
class MarginBadge extends StatelessWidget {
  const MarginBadge(this.persen, {super.key, this.label = false});
  final double persen;
  final bool label;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, nama) = persen < 10
        ? (GK.redDeep, Colors.white, 'perlu approval')
        : persen < 15
            ? (GK.amberSoft, GK.amber, 'tipis')
            : persen <= 25
                ? (GK.okSoft, GK.ok, 'normal')
                : (GK.okDeep, Colors.white, 'bagus');
    final angka = '${persen.toStringAsFixed(1).replaceAll('.', ',')}%';
    return Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (persen < 10) ...[Icon(Icons.error_rounded, size: 14, color: fg), const SizedBox(width: 4)],
        Text(label ? 'Margin $angka · $nama' : angka, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: fg)),
      ]),
    );
  }
}

/// Banner info (.banner).
class GkBanner extends StatelessWidget {
  const GkBanner({super.key, required this.text, this.icon = Icons.info_rounded, this.soft = Soft.amber, this.onTap, this.trailing});
  final String text;
  final IconData icon;
  final Soft soft;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final fg = soft.fg;
    return Material(
      color: soft.bg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(children: [
            Icon(icon, size: 20, color: fg),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: fg))),
            if (trailing != null) trailing! else if (onTap != null) Icon(Icons.chevron_right_rounded, color: fg),
          ]),
        ),
      ),
    );
  }
}

/// Catatan info lembut bergaya Stitch (.note).
class Note extends StatelessWidget {
  const Note(this.text, {super.key, this.icon = Icons.info_outline_rounded});
  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: GK.gelap ? GK.segBg : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: GK.line),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 1), child: Icon(icon, size: 16, color: GK.blue)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w600, color: GK.muted, height: 1.4),
            ),
          ),
        ]),
      );
}

/// Avatar inisial bergradien (.mg).
class Monogram extends StatelessWidget {
  const Monogram(this.name, {super.key, this.tone = Tone.red, this.small = false});
  final String name;
  final Tone tone;
  final bool small;

  @override
  Widget build(BuildContext context) => Container(
        width: small ? 36 : 44,
        height: small ? 36 : 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(gradient: tone.gradient, borderRadius: BorderRadius.circular(small ? 12 : 14)),
        child: Text(inisial(name),
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: small ? 13 : 15)),
      );
}

String inisial(String name) {
  final w = name
      .replaceAll(RegExp(r'^(CV|PT|UD|Toko|Kedai)\s+', caseSensitive: false), '')
      .split(RegExp(r'\s+'))
      .where((s) => s.isNotEmpty)
      .toList();
  if (w.isEmpty) return '?';
  return (w.length == 1 ? w.first.substring(0, math.min(2, w.first.length)) : '${w[0][0]}${w[1][0]}').toUpperCase();
}

/// Warna avatar tetap per nama (supaya customer yang sama selalu sama warnanya).
Tone toneFor(String name) => const [Tone.red, Tone.ok, Tone.amber, Tone.ink, Tone.sky][name.hashCode.abs() % 5];

// ───────────────────────── Baris & daftar ─────────────────────────

/// Baris daftar (.li) dengan garis pemisah otomatis lewat [GkList].
class GkTile extends StatelessWidget {
  const GkTile({super.key, this.leading, required this.title, this.sub, this.trailing, this.onTap, this.subWidget});
  final Widget? leading;
  final String title;
  final String? sub;
  final Widget? subWidget;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // HP sangat kecil: tombol dan nominal turun ke bawah, supaya judul tidak terjepit.
    final sempit = trailing != null && MediaQuery.sizeOf(context).width < 340;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: sempit
              ? Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  GkTile(leading: leading, title: title, sub: sub, subWidget: subWidget),
                  trailing!,
                ])
              : Row(children: [
            if (leading != null) ...[leading!, const SizedBox(width: 12)],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: tB, maxLines: 2, overflow: TextOverflow.ellipsis),
                if (sub != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(sub!, style: tSmall)),
                if (subWidget != null) Padding(padding: const EdgeInsets.only(top: 2), child: subWidget!),
              ]),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          ]),
        ),
      ),
    );
  }
}

/// Kartu berisi daftar GkTile dengan garis tipis di antaranya.
class GkList extends StatelessWidget {
  const GkList({super.key, required this.children, this.leaf = false});
  final List<Widget> children;
  final bool leaf;

  @override
  Widget build(BuildContext context) => GkCard(
        leaf: leaf,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Column(children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: GK.line),
            children[i],
          ],
        ]),
      );
}

/// Pasangan label–nilai (.kv).
class KV extends StatelessWidget {
  const KV(this.k, this.v, {super.key, this.strong = false, this.color});
  final String k, v;
  final bool strong;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(child: Text(k, style: TextStyle(color: GK.muted))),
          const SizedBox(width: 16),
          // Nilai panjang turun ke baris berikutnya; label tidak boleh terjepit jadi satu huruf per baris.
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: math.min(MediaQuery.sizeOf(context).width * 0.55, 420)),
            child: Text(v,
              textAlign: TextAlign.right,
              style: TextStyle(fontWeight: strong ? FontWeight.w800 : FontWeight.w700, fontSize: strong ? 18 : 14, color: color)),
          ),
        ]),
      );
}

Divider get gkDivider => Divider(height: 1, thickness: 1, color: GK.line);

/// Pita bawah kartu bergradien merah (.ribbon); pasang lewat GkCard(footer: Ribbon(...)).
class Ribbon extends StatelessWidget {
  const Ribbon({super.key, required this.label, required this.value, this.trailing});
  final String label, value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(gradient: Tone.red.gradient),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: TextStyle(color: GK.onRed, fontSize: 12)),
              Text(value, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
            ]),
          ),
          ?trailing,
        ]),
      );
}

// ───────────────────────── Kontrol ─────────────────────────

/// Chip filter bulat gaya Stitch (.chip), bisa digeser horizontal.
class FilterChips<T> extends StatelessWidget {
  const FilterChips({super.key, required this.items, required this.value, required this.onChanged});
  final List<(T, String, int?)> items;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final (v, label, n) = items[i];
          final on = v == value;
          return Semantics(
            selected: on,
            button: true,
            child: Material(
              color: on ? GK.red : GK.surface,
              shape: StadiumBorder(side: BorderSide(color: on ? GK.red : GK.line, width: 1)),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: () => onChanged(v),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontFamily: GK.font,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: on ? Colors.white : GK.ink,
                      ),
                    ),
                    if (n != null) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: on ? const Color(0x33FFFFFF) : GK.segBg,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          '$n',
                          style: TextStyle(
                            fontFamily: GK.font,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: on ? Colors.white : GK.muted,
                          ),
                        ),
                      ),
                    ],
                  ]),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Pilihan pill/kartu gaya Stitch tanpa lingkaran radio Material.
class ChoiceTag extends StatelessWidget {
  const ChoiceTag(this.label, {super.key, required this.selected, this.onTap, this.icon, this.enabled = true, this.kecil = false, this.keterangan});
  final String label;
  final String? keterangan;
  final bool selected, enabled;

  /// Bentuk ringkas untuk filter dan slot jam. Pilihan isian memakai baris penuh.
  final bool kecil;
  final VoidCallback? onTap;
  final IconData? icon;

  Widget _baris() => Opacity(
        opacity: enabled ? 1 : 0.45,
        child: SizedBox(
          width: double.infinity,
          child: Material(
            color: selected ? (GK.gelap ? GK.redSoft : const Color(0xFFFDF2F4)) : GK.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: selected ? GK.red : GK.line, width: selected ? 1.5 : 1),
            ),
            child: InkWell(
              onTap: enabled ? onTap : null,
              borderRadius: BorderRadius.circular(16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  child: Row(children: [
                    if (icon != null) ...[
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: selected ? GK.red.withValues(alpha: 0.12) : GK.segBg,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(icon, size: 17, color: selected ? GK.red : GK.muted),
                      ),
                      const SizedBox(width: 11),
                    ],
                    Expanded(
                      child: Text(
                        label,
                        style: TextStyle(
                          fontFamily: GK.font,
                          fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                          fontSize: 13.5,
                          color: selected ? GK.redDeep : GK.ink,
                        ),
                      ),
                    ),
                    if (keterangan != null) ...[
                      const SizedBox(width: 8),
                      Text(
                        keterangan!,
                        style: TextStyle(
                          fontFamily: GK.font,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: selected ? GK.redDeep : GK.muted,
                        ),
                      ),
                    ],
                    if (selected) ...[
                      const SizedBox(width: 8),
                      Icon(Icons.check_circle_rounded, size: 18, color: GK.red),
                    ],
                  ]),
                ),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (!kecil) return _baris();
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Material(
        color: selected ? GK.red : GK.surface,
        shape: StadiumBorder(side: BorderSide(color: selected ? GK.red : GK.line)),
        child: InkWell(
          onTap: enabled ? onTap : null,
          customBorder: const StadiumBorder(),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 36),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (selected || icon != null) ...[
                  Icon(selected ? Icons.check_rounded : icon, size: 15, color: selected ? Colors.white : GK.muted),
                  const SizedBox(width: 5),
                ],
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontFamily: GK.font,
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                      color: selected ? Colors.white : GK.ink,
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tab bulat dalam satu pil (.segt — gaya Stitch Pill Switcher).
class SegmentedTabs<T> extends StatelessWidget {
  const SegmentedTabs({super.key, required this.items, required this.value, required this.onChanged});
  final List<(T, String)> items;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final activeBg = GK.gelap ? GK.red : GK.ink;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: GK.segBg,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: GK.line, width: 1),
      ),
      child: Row(children: [
        for (final (v, label) in items)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Material(
                color: v == value ? activeBg : Colors.transparent,
                shape: const StadiumBorder(),
                elevation: 0,
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => onChanged(v),
                  child: SizedBox(
                    height: 38,
                    child: Center(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: v == value ? Colors.white : GK.muted,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Tab bergaris bawah (.utabs) untuk layar detail dengan beberapa tab.
class UnderlineTabs<T> extends StatelessWidget {
  const UnderlineTabs({super.key, required this.items, required this.value, required this.onChanged});
  final List<(T, String)> items;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: GK.line))),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final (v, label) in items)
            InkWell(
              onTap: () => onChanged(v),
              child: Container(
                height: 46,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: v == value ? GK.red : Colors.transparent, width: 3)),
                ),
                child: Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: v == value ? GK.red : GK.muted)),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Titik + garis tahapan (.stage / .stage.mini). [done] = jumlah tahap selesai; tahap berikutnya = sekarang.
class StageTrack extends StatelessWidget {
  const StageTrack({super.key, required this.labels, required this.done, this.mini = false});
  final List<String> labels;
  final int done;
  final bool mini;

  @override
  Widget build(BuildContext context) {
    final dot = mini ? 13.0 : 19.0;
    return Semantics(
      label: 'Tahap ${math.min(done + 1, labels.length)} dari ${labels.length}: ${labels[math.min(done, labels.length - 1)]}',
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var i = 0; i < labels.length; i++)
          Expanded(
            child: Column(children: [
              SizedBox(
                height: dot,
                child: Stack(alignment: Alignment.center, children: [
                  Row(children: [
                    Expanded(child: Container(height: mini ? 2 : 3, color: i == 0 ? Colors.transparent : (i <= done ? GK.ok : GK.line))),
                    Expanded(child: Container(height: mini ? 2 : 3, color: i == labels.length - 1 ? Colors.transparent : (i < done ? GK.ok : GK.line))),
                  ]),
                  Container(
                    width: dot,
                    height: dot,
                    decoration: BoxDecoration(
                      color: i < done ? GK.ok : GK.surface,
                      shape: BoxShape.circle,
                      border: Border.all(width: mini ? 2 : 3, color: i < done ? GK.ok : (i == done ? GK.red : GK.line)),
                      boxShadow: i == done && !mini ? const [BoxShadow(color: Color(0x26B61722), spreadRadius: 4)] : null,
                    ),
                  ),
                ]),
              ),
              if (!mini) ...[
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(labels[i],
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: i < done ? GK.ok : (i == done ? GK.red : GK.muted),
                    ))),
              ],
            ]),
          ),
      ]),
    );
  }
}

/// Garis waktu vertikal (.vt).
class VTimeline extends StatelessWidget {
  const VTimeline({super.key, required this.items});

  /// (judul, keterangan, status: 0 belum, 1 sekarang, 2 selesai)
  final List<(String, String, int)> items;

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      for (var i = 0; i < items.length; i++)
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              width: 28,
              child: Column(children: [
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: items[i].$3 == 2 ? GK.ok : GK.surface,
                    shape: BoxShape.circle,
                    border: Border.all(width: 2, color: items[i].$3 == 2 ? GK.ok : (items[i].$3 == 1 ? GK.red : GK.line)),
                  ),
                  child: items[i].$3 == 2 ? const Icon(Icons.check_rounded, size: 14, color: Colors.white) : null,
                ),
                if (i < items.length - 1)
                  Expanded(child: Container(width: 2, margin: const EdgeInsets.symmetric(vertical: 3), color: GK.line)),
              ]),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(items[i].$1, style: TextStyle(fontWeight: FontWeight.w700, color: items[i].$3 == 1 ? GK.red : GK.ink)),
                  if (items[i].$2.isNotEmpty) Text(items[i].$2, style: tSmall),
                ]),
              ),
            ),
          ]),
        ),
    ]);
  }
}

/// Penghitung −/+ (.counter .cbox).
class GkCounter extends StatelessWidget {
  const GkCounter({super.key, required this.label, required this.value, required this.onChanged, this.min = 0, this.max, this.step = 1, this.hot = false, this.white = false, this.format});

  final String label;
  final int value, min, step;
  final int? max;
  final ValueChanged<int> onChanged;
  final bool hot, white;
  final String Function(int)? format;

  @override
  Widget build(BuildContext context) {
    Widget btn(IconData ic, int next, String sem) {
      final ok = next >= min && (max == null || next <= max!);
      return Semantics(
        button: true,
        label: sem,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: ok ? () => onChanged(next) : null,
          child: SizedBox(
            width: 52,
            height: 52,
            child: Center(
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: white ? GK.ground : (GK.gelap ? const Color(0xFF2C2B28) : GK.surface),
                  shape: BoxShape.circle,
                  border: Border.all(color: GK.line, width: 1),
                ),
                child: Icon(ic, size: 20, color: ok ? GK.red : (GK.gelap ? const Color(0xFF5A5852) : GK.muted)),
              ),
            ),
          ),
        ),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      Container(
        height: 52,
        decoration: BoxDecoration(
          color: hot ? GK.redSoft : (white ? GK.surface : GK.ground),
          borderRadius: BorderRadius.circular(26),
          border: white ? Border.all(color: GK.line) : null,
        ),
        child: Row(children: [
          btn(Icons.remove_rounded, value - step, 'Kurangi $label'),
          Expanded(
            child: Semantics(
              button: true,
              label: 'Ketik $label',
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _ketik(context),
                child: SizedBox(
                  height: 52,
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(format?.call(value) ?? '$value',
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: hot ? GK.red : GK.ink)),
                    ),
                  ),
                ),
              ),
            ),
          ),
          btn(Icons.add_rounded, value + step, 'Tambah $label'),
        ]),
      ),
    ]);
  }

  /// Ketuk angkanya untuk mengetik langsung, jadi tidak perlu menekan + berkali-kali.
  Future<void> _ketik(BuildContext context) async {
    final isi = '$value';
    final c = TextEditingController(text: isi)..selection = TextSelection(baseOffset: 0, extentOffset: isi.length);
    final hasil = await showGkSheet<int>(
      context,
      title: label,
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GkField(label: label, controller: c, keyboard: TextInputType.number, autofocus: true),
        const SizedBox(height: 14),
        GkButton('Simpan', icon: Icons.check_rounded, wide: true, onTap: () => Navigator.pop(ctx, parseAngka(c.text))),
      ]),
    );
    if (hasil == null) return;
    final batasAtas = max;
    onChanged(batasAtas != null && hasil > batasAtas ? batasAtas : (hasil < min ? min : hasil));
  }
}

/// Isian teks bergaya .field (label kecil di atas, latar krem).
class GkField extends StatelessWidget {
  const GkField({
    super.key,
    required this.label,
    this.controller,
    this.initial,
    this.onChanged,
    this.hint,
    this.prefix,
    this.suffix,
    this.keyboard,
    this.lines = 1,
    this.white = false,
    this.error,
    this.help,
    this.readOnly = false,
    this.onTap,
    this.icon,
    this.autofocus = false,
    this.validator,
    this.focusNode,
  });

  final String label;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? initial, hint, prefix, suffix, error, help;
  final ValueChanged<String>? onChanged;
  final TextInputType? keyboard;
  final int lines;
  final bool white, readOnly, autofocus;
  final VoidCallback? onTap;
  final IconData? icon;
  final String? Function(String?)? validator;

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: GK.line, width: 1),
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700, color: GK.muted),
        ),
      ),
      TextFormField(
        controller: controller,
        focusNode: focusNode,
        initialValue: controller == null ? initial : null,
        onChanged: onChanged,
        keyboardType: keyboard,
        // Kolom rupiah: titik ribuan otomatis saat diketik.
        inputFormatters: prefix == 'Rp ' ? const [FormatRibuan()] : null,
        minLines: lines,
        maxLines: lines == 1 ? 1 : lines + 3,
        readOnly: readOnly,
        onTap: onTap,
        autofocus: autofocus,
        validator: validator,
        style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w700, color: GK.ink),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(fontFamily: GK.font, fontSize: 13.5, color: GK.hint, fontWeight: FontWeight.w500),
          prefixText: prefix,
          prefixStyle: TextStyle(fontFamily: GK.font, color: GK.muted, fontWeight: FontWeight.w700, fontSize: 14),
          suffixText: suffix,
          suffixStyle: TextStyle(fontFamily: GK.font, color: GK.muted, fontWeight: FontWeight.w600, fontSize: 13),
          suffixIcon: icon == null ? null : Icon(icon, color: GK.muted, size: 19),
          filled: true,
          fillColor: white ? GK.surface : GK.segBg,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          border: border,
          enabledBorder: border,
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: GK.red, width: 1.5)),
          errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: GK.red, width: 1.5)),
          errorText: error,
          errorStyle: TextStyle(fontFamily: GK.font, color: GK.redDeep, fontWeight: FontWeight.w600),
        ),
      ),
      if (help != null && error == null) Padding(padding: const EdgeInsets.fromLTRB(2, 6, 2, 0), child: Text(help!, style: tSmall)),
    ]);
  }
}

/// Isian dengan daftar pilihan seperti LookupDropdownField di app Kotlin: ketuk memunculkan daftar,
/// mengetik menyaring daftar, dan nilai baru tetap boleh diketik.
class GkPilihan extends StatefulWidget {
  const GkPilihan({super.key, required this.label, required this.controller, required this.pilihan, this.onChanged});
  final String label;
  final TextEditingController controller;
  final List<String> pilihan;
  final ValueChanged<String>? onChanged;

  @override
  State<GkPilihan> createState() => _GkPilihanState();
}

class _GkPilihanState extends State<GkPilihan> {
  final _portal = OverlayPortalController();
  final _tautan = LayerLink();
  final _fokus = FocusNode();
  final _grup = Object();

  @override
  void dispose() {
    _fokus.dispose();
    super.dispose();
  }

  List<String> get _terlihat {
    final q = widget.controller.text.trim().toLowerCase();
    if (q.isEmpty || widget.pilihan.any((p) => p.toLowerCase() == q)) return widget.pilihan;
    return widget.pilihan.where((p) => p.toLowerCase().contains(q)).toList();
  }

  void _pilih(String v) {
    widget.controller.text = v;
    _portal.hide();
    _fokus.unfocus();
    widget.onChanged?.call(v);
  }

  Future<void> _tambah() async {
    _portal.hide();
    _fokus.unfocus();
    final c = TextEditingController();
    final v = await showGkSheet<String>(
      context,
      title: 'Tambah ${widget.label}',
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        GkField(label: widget.label, controller: c, autofocus: true),
        const SizedBox(height: 14),
        GkButton('Tambah', icon: Icons.add_rounded, wide: true, onTap: () => Navigator.pop(ctx, c.text.trim())),
      ]),
    );
    if (v != null && v.isNotEmpty && mounted) _pilih(v);
  }

  @override
  Widget build(BuildContext context) => TapRegion(
          groupId: _grup,
          onTapOutside: (_) => _portal.hide(),
          child: OverlayPortal(
            controller: _portal,
            overlayChildBuilder: (_) => Align(
              alignment: Alignment.topLeft,
              child: CompositedTransformFollower(
                link: _tautan,
                showWhenUnlinked: false,
                targetAnchor: Alignment.bottomLeft,
                offset: const Offset(0, 4),
                child: TapRegion(
                  groupId: _grup,
                  child: SizedBox(
                    // Lebar diukur dari kotak isian; LayoutBuilder tidak bisa dipakai di dalam Two (IntrinsicHeight).
                    width: (context.findRenderObject() as RenderBox?)?.size.width,
                    child: Material(
                      color: GK.surface,
                      elevation: 6,
                      borderRadius: BorderRadius.circular(14),
                      clipBehavior: Clip.antiAlias,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 240),
                        child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
                          for (final v in _terlihat)
                            InkWell(
                              onTap: () => _pilih(v),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(minHeight: 44),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                  child: Text(v, style: TextStyle(fontSize: 14, fontWeight: v == widget.controller.text ? FontWeight.w800 : FontWeight.w500, color: v == widget.controller.text ? GK.red : GK.ink)),
                                ),
                              ),
                            ),
                          InkWell(
                            onTap: _tambah,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                              child: Row(children: [
                                Icon(Icons.add_rounded, size: 18, color: GK.red),
                                const SizedBox(width: 6),
                                Flexible(child: Text('Tambah ${widget.label}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: GK.red))),
                              ]),
                            ),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            child: CompositedTransformTarget(
              link: _tautan,
              child: GkField(
                label: widget.label,
                controller: widget.controller,
                focusNode: _fokus,
                icon: Icons.arrow_drop_down_rounded,
                onTap: () => setState(_portal.show),
                onChanged: (v) {
                  setState(_portal.show);
                  widget.onChanged?.call(v);
                },
              ),
            ),
          ),
        );
}

/// Kolom cari bulat (.search).
class GkSearch extends StatelessWidget {
  const GkSearch({super.key, required this.hint, required this.onChanged, this.trailing, this.controller});
  final String hint;
  final ValueChanged<String> onChanged;
  final Widget? trailing;
  final TextEditingController? controller;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 52,
      decoration: BoxDecoration(color: GK.surface, borderRadius: BorderRadius.circular(26), boxShadow: GK.soft),
      padding: const EdgeInsets.only(left: 16, right: 6),
      child: Row(children: [
        Icon(Icons.search_rounded, color: GK.muted),
        const SizedBox(width: 10),
        Expanded(
          child: TextField(
            controller: controller,
            onChanged: onChanged,
            style: const TextStyle(fontSize: 15),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(color: GK.hint, fontSize: 15),
              border: InputBorder.none,
              isDense: true,
            ),
          ),
        ),
        ?trailing,
      ]),
    );
  }
}

/// Saklar merah (.sw) dalam baris berlabel.
class SwitchRow extends StatelessWidget {
  const SwitchRow({super.key, required this.title, this.sub, required this.value, required this.onChanged, this.owner = false});
  final String title;
  final String? sub;
  final bool value, owner;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [Flexible(child: Text(title, style: tB)), if (owner) ...[const SizedBox(width: 6), const OwnerTag(small: true)]]),
              if (sub != null) Text(sub!, style: tSmall),
            ]),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: Colors.white,
            activeTrackColor: GK.red,
            inactiveThumbColor: Colors.white,
            inactiveTrackColor: const Color(0xFFD9D5CD),
            trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
          ),
        ]),
      ),
    );
  }
}

/// Baris centang (.cb) atau radio (.rd).
class CheckRow extends StatelessWidget {
  const CheckRow({super.key, required this.title, this.sub, required this.value, required this.onChanged, this.radio = false, this.trailing});
  final String title;
  final String? sub;
  final bool value, radio;
  final ValueChanged<bool> onChanged;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: InkWell(
        onTap: () => onChanged(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              Semantics(
                checked: value,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: !radio && value ? GK.red : GK.surface,
                    borderRadius: BorderRadius.circular(radio ? 11 : 7),
                    border: Border.all(color: value ? GK.red : GK.hint, width: 2),
                  ),
                  child: value
                      ? (radio
                          ? Center(child: Container(width: 10, height: 10, decoration: BoxDecoration(color: GK.red, shape: BoxShape.circle)))
                          : const Icon(Icons.check_rounded, size: 16, color: Colors.white))
                      : null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                  if (sub != null) Text(sub!, style: tSmall),
                ]),
              ),
              ?trailing,
            ]),
          ),
        ),
      ),
    );
  }
}

enum BtnKind { filled, outline, tonal, ink, ok, text }

/// Tombol (.btn .f .o .t .k .okf .txt), tinggi 54 (atau 44 bila [small]).
class GkButton extends StatelessWidget {
  const GkButton(this.label, {super.key, this.onTap, this.kind = BtnKind.filled, this.icon, this.small = false, this.wide = false, this.busy = false});

  final String label;
  final VoidCallback? onTap;
  final BtnKind kind;
  final IconData? icon;
  final bool small, wide, busy;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (kind) {
      BtnKind.filled => (GK.red, Colors.white),
      BtnKind.outline => (GK.gelap ? Colors.transparent : GK.surface, GK.red),
      BtnKind.tonal => (GK.redSoft, GK.redDeep),
      BtnKind.ink => (GK.gelap ? const Color(0xFF33312E) : GK.ink, Colors.white),
      BtnKind.ok => (GK.ok, Colors.white),
      BtnKind.text => (Colors.transparent, GK.red),
    };
    final h = kind == BtnKind.text || small ? 40.0 : 48.0;
    final radius = BorderRadius.circular(999);
    final enabled = onTap != null && !busy;
    return Opacity(
      opacity: enabled || busy ? 1 : 0.45,
      child: SizedBox(
        height: h,
        width: wide ? double.infinity : null,
        child: Material(
          color: bg,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: kind == BtnKind.outline ? BorderSide(color: GK.red, width: 1.1) : BorderSide.none,
          ),
          child: InkWell(
            onTap: enabled ? onTap : null,
            borderRadius: radius,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: kind == BtnKind.text ? 10 : (small ? 14 : 18)),
              child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                if (busy)
                  SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
                else if (icon != null)
                  Icon(icon, size: 18, color: fg),
                if (busy || icon != null) const SizedBox(width: 8),
                Flexible(
                  child: Text(label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: GK.font, fontWeight: FontWeight.w800, fontSize: small ? 13 : 14, color: fg)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bar aksi menempel di bawah layar form gaya Stitch (.bb).
class StickyBar extends StatelessWidget {
  const StickyBar({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: GK.surface,
        border: Border(top: BorderSide(color: GK.line)),
        boxShadow: const [BoxShadow(color: Color(0x0D18181B), blurRadius: 12, offset: Offset(0, -3))],
      ),
      padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + MediaQuery.paddingOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 10), children[i]],
      ]),
    );
  }
}

// ───────────────────────── Sheet & dialog ─────────────────────────

/// Bottom sheet ala Stitch dengan pegangan dan judul (.sheet).
Future<T?> showGkSheet<T>(BuildContext context, {required String title, required Widget Function(BuildContext) builder, Widget? trailing}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: GK.ground,
    barrierColor: const Color(0x7A18181B),
    constraints: const BoxConstraints(maxWidth: 640),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 36, height: 4, margin: const EdgeInsets.fromLTRB(0, 12, 0, 8), decoration: BoxDecoration(color: GK.line, borderRadius: BorderRadius.circular(2))),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 4, 14, 10),
          child: Row(children: [
            Expanded(child: Text(title, style: TextStyle(fontFamily: GK.font, fontSize: 17, fontWeight: FontWeight.w800, color: GK.ink))),
            ?trailing,
            GkIconButton(icon: Icons.close_rounded, label: 'Tutup', onTap: () => Navigator.pop(context)),
          ]),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 22 + MediaQuery.paddingOf(context).bottom),
            child: Builder(builder: builder),
          ),
        ),
      ]),
    ),
  );
}

/// Dialog konfirmasi (.dlg). Mengembalikan true bila tombol utama ditekan.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String yes,
  String no = 'Batal',
  bool danger = false,
  IconData? icon,
}) async {
  final r = await showDialog<bool>(
    context: context,
    barrierColor: const Color(0x7A2C2C2A),
    builder: (context) => Dialog(
      backgroundColor: GK.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (icon != null) ...[IconBox(icon, soft: danger ? Soft.red : Soft.amber, size: 48, radius: 16), const SizedBox(height: 14)],
          Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(message, style: TextStyle(color: GK.muted, height: 1.45)),
          const SizedBox(height: 20),
          Row(children: [
            Expanded(child: GkButton(no, kind: BtnKind.outline, onTap: () => Navigator.pop(context, false))),
            const SizedBox(width: 12),
            Expanded(child: GkButton(yes, kind: danger ? BtnKind.ink : BtnKind.filled, onTap: () => Navigator.pop(context, true))),
          ]),
        ]),
      ),
    ),
  );
  return r ?? false;
}

// ───────────────────────── State ─────────────────────────

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, required this.message, this.action});
  final IconData icon;
  final String title, message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      child: Column(children: [
        Container(
          width: 112,
          height: 112,
          decoration: BoxDecoration(color: GK.surface, borderRadius: GK.leaf, boxShadow: GK.soft),
          child: Icon(icon, size: 52, color: GK.red),
        ),
        const SizedBox(height: 16),
        Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 280),
          child: Text(message, textAlign: TextAlign.center, style: TextStyle(color: GK.muted, height: 1.5)),
        ),
        if (action case final a?) ...[const SizedBox(height: 16), a],
      ]),
    );
  }
}

/// Kotak abu tempat isi sedang dimuat (.sk).
class Skeleton extends StatelessWidget {
  const Skeleton({super.key, this.height = 16, this.width, this.radius = 10});
  final double height;
  final double? width;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
        height: height,
        width: width,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          gradient: const LinearGradient(colors: [Color(0xFFECE9E3), Color(0xFFF4F2EE), Color(0xFFECE9E3)]),
        ),
      );
}

// ───────────────────────── Bar progres ─────────────────────────

class ProgressBar extends StatelessWidget {
  ProgressBar(this.value, {super.key, Color? color, this.height = 8, Color? track})
      : color = color ?? GK.red,
        track = track ?? GK.ground;
  final double value;
  final Color color, track;
  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(height / 2),
        child: SizedBox(
          height: height,
          child: Stack(children: [
            Container(color: track),
            FractionallySizedBox(widthFactor: value.clamp(0, 1).toDouble(), child: Container(color: color)),
          ]),
        ),
      );
}

/// Batang bertumpuk (.stk), mis. stok aman/menipis/habis.
class StackedBar extends StatelessWidget {
  const StackedBar(this.parts, {super.key});
  final List<(int, Color)> parts;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: SizedBox(
          height: 12,
          child: Row(children: [
            for (final (n, c) in parts.where((p) => p.$1 > 0)) Expanded(flex: n, child: Container(color: c, margin: const EdgeInsets.only(right: 2))),
          ]),
        ),
      );
}

// ───────────────────────── Navigasi bawah ─────────────────────────

class NavItem {
  const NavItem(this.label, this.icon, this.iconOn, {this.badge = 0});
  final String label;
  final IconData icon, iconOn;
  final int badge;
}

/// Bar bawah berlekuk dengan tombol + di tengah (.nav). [items] 2 kiri + 2 kanan, atau 3 tanpa tombol + (operator).
/// Floating Pill Bottom Navigation bergaya IndoPack Mobile ERP UI (Obsidian #18181B + Crimson active).
class NotchedBottomBar extends StatelessWidget {
  const NotchedBottomBar({super.key, required this.items, required this.index, required this.onTap, this.onAdd});
  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onTap;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    const pillBg = Color(0xFF141518);
    const inactiveCol = Color(0xFFA1A1AA);
    Widget tab(int i) {
      final it = items[i];
      final on = i == index;
      return Expanded(
        child: Semantics(
          selected: on,
          button: true,
          label: it.badge > 0 ? '${it.label}, ${it.badge}' : it.label,
          excludeSemantics: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () => onTap(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
              padding: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(
                color: on ? const Color(0xFF9B0B24) : Colors.transparent,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Stack(clipBehavior: Clip.none, children: [
                  Icon(on ? it.iconOn : it.icon, size: 20, color: on ? Colors.white : inactiveCol),
                  if (it.badge > 0) Positioned(top: -5, right: -10, child: CountBadge(it.badge)),
                ]),
                const SizedBox(height: 2),
                Text(
                  it.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                    color: on ? Colors.white : inactiveCol,
                  ),
                ),
              ]),
            ),
          ),
        ),
      );
    }

    final notch = onAdd != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottom + 12),
      child: Container(
        height: 66,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: pillBg,
          borderRadius: BorderRadius.circular(33),
          border: Border.all(color: const Color(0xFF27272A), width: 1),
          boxShadow: const [BoxShadow(color: Color(0x4D141518), offset: Offset(0, 10), blurRadius: 24)],
        ),
        child: Row(children: [
          if (notch) ...[
            tab(0),
            tab(1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Semantics(
                button: true,
                label: 'Buat baru',
                child: Material(
                  color: GK.red,
                  shape: const CircleBorder(),
                  elevation: 2,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: onAdd,
                    child: const SizedBox(
                      width: 46,
                      height: 46,
                      child: Icon(Icons.add_rounded, size: 26, color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
            tab(2),
            tab(3),
          ] else
            for (var i = 0; i < items.length; i++) tab(i),
        ]),
      ),
    );
  }
}

// ───────────────────────── Ubin menu & aksi cepat ─────────────────────────

/// Ubin menu di Lainnya (.mod).
class MenuTile extends StatelessWidget {
  const MenuTile({super.key, required this.label, required this.icon, required this.tone, this.onTap, this.badge = 0, this.owner = false});
  final String label;
  final IconData icon;
  final Tone tone;
  final VoidCallback? onTap;
  final int badge;
  final bool owner;

  @override
  Widget build(BuildContext context) {
    return Stack(clipBehavior: Clip.none, children: [
      GkCard(
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(8, 14, 8, 12),
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.15,
          child: SizedBox(
          height: 92,
          width: double.infinity,
          child: Column(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(gradient: tone.gradient, borderRadius: BorderRadius.circular(14)),
              child: Icon(icon, color: Colors.white),
            ),
            const SizedBox(height: 8),
            Text(label,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, height: 1.2)),
          ]),
          ),
        ),
      ),
      if (badge > 0) Positioned(top: 8, right: 8, child: IgnorePointer(child: CountBadge(badge))),
      if (owner) const Positioned(top: -6, left: 0, right: 0, child: IgnorePointer(child: Center(child: OwnerTag(small: true)))),
    ]);
  }
}

/// Grid 3 kolom untuk MenuTile.
class MenuGrid extends StatelessWidget {
  const MenuGrid({super.key, required this.children});
  final List<Widget> children;

  @override
  // Tinggi tetap, bukan rasio lebar: di layar kecil rasio membuat ubin terlalu pendek untuk label dua baris.
  Widget build(BuildContext context) => GridView(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 12, mainAxisSpacing: 12, mainAxisExtent: 128),
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        children: children,
      );
}

/// Ubin aksi cepat bergradien di sheet + (.q).
class QuickTile extends StatelessWidget {
  const QuickTile({super.key, required this.tone, required this.icon, required this.title, required this.sub, this.onTap});
  final Tone tone;
  final IconData icon;
  final String title, sub;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const r = BorderRadius.only(
      topLeft: Radius.circular(10),
      topRight: Radius.circular(40),
      bottomLeft: Radius.circular(10),
      bottomRight: Radius.circular(10),
    );
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.0,
      child: Container(
      decoration: BoxDecoration(gradient: tone.gradient, borderRadius: r, boxShadow: tone.shadows),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: r,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 42,
                height: 42,
                decoration: const BoxDecoration(color: Color(0x33FFFFFF), shape: BoxShape.circle),
                child: Icon(icon, color: Colors.white),
              ),
              const SizedBox(height: 10),
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
              const SizedBox(height: 3),
              Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 12, height: 1.3)),
            ]),
          ),
        ),
      ),
    ),
    );
  }
}

/// Dua kolom sama lebar (.two).
class Two extends StatelessWidget {
  const Two(this.a, this.b, {super.key, this.gap = 12});
  final Widget a, b;
  final double gap;

  @override
  Widget build(BuildContext context) =>
      IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: a), SizedBox(width: gap), Expanded(child: b)]));
}

/// Jarak vertikal standar antar kartu.
const gap14 = SizedBox(height: 14);
const gap10 = SizedBox(height: 10);

/// Angka uang otomatis bertitik saat diketik: 1500000 → 1.500.000 (parseAngka membaca balik).
class FormatRibuan extends TextInputFormatter {
  const FormatRibuan();

  @override
  TextEditingValue formatEditUpdate(TextEditingValue lama, TextEditingValue baru) {
    final digit = baru.text.replaceAll(RegExp(r'[^0-9]'), '').replaceFirst(RegExp(r'^0+(?=\d)'), '');
    if (digit.isEmpty) return const TextEditingValue();
    if (digit.length > 15) return lama;
    final b = StringBuffer();
    for (var i = 0; i < digit.length; i++) {
      if (i > 0 && (digit.length - i) % 3 == 0) b.write('.');
      b.write(digit[i]);
    }
    final teks = b.toString();
    return TextEditingValue(text: teks, selection: TextSelection.collapsed(offset: teks.length));
  }
}
