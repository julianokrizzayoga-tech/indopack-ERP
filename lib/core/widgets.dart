part of '../main.dart';

// ═════════════════════════ Permukaan ═════════════════════════

/// Kartu lembut: putih, bayangan halus. `leaf` memberi sudut kanan-atas besar.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color = GK.surface,
    this.gradient,
    this.leaf,
    this.selected = false,
    this.shadow = true,
    this.glowColor = GK.brand,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color color;
  final Gradient? gradient;
  final double? leaf;
  final bool selected;
  final bool shadow;
  final Color glowColor;

  @override
  Widget build(BuildContext context) {
    final radius = leaf == null ? BorderRadius.circular(GK.radius) : GK.leaf(leaf!);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: gradient == null ? color : null,
        gradient: gradient,
        borderRadius: radius,
        border: selected ? Border.all(color: GK.brand, width: 2) : null,
        boxShadow: !shadow ? null : (gradient != null ? GK.glow(glowColor) : GK.shadow),
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
        ),
      ),
    );
  }
}

/// Halaman dengan app bar yang mengecil + memutih saat di-scroll.
class SoftPage extends StatefulWidget {
  const SoftPage({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
    this.leading,
    this.actions = const [],
    this.bottomBar,
    this.bottomInset = 24,
    this.horizontal = 16,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget> actions;
  final List<Widget> children;
  final Widget? bottomBar;
  final double bottomInset;
  final double horizontal;

  @override
  State<SoftPage> createState() => _SoftPageState();
}

class _SoftPageState extends State<SoftPage> {
  final _sc = ScrollController();
  double _t = 0;

  @override
  void initState() {
    super.initState();
    _sc.addListener(() {
      final t = (_sc.offset / 32).clamp(0.0, 1.0).toDouble();
      if ((t - _t).abs() > 0.01) setState(() => _t = t);
    });
  }

  @override
  void dispose() {
    _sc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final headerH = widget.subtitle == null ? 72.0 : 92.0;
    return Scaffold(
      backgroundColor: GK.ground,
      bottomNavigationBar: widget.bottomBar,
      body: Stack(
        children: [
          ListView(
            controller: _sc,
            padding: EdgeInsets.fromLTRB(widget.horizontal, top + headerH + 8, widget.horizontal, widget.bottomInset),
            children: widget.children,
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: _t),
                borderRadius: const BorderRadius.only(bottomLeft: Radius.circular(32)),
                boxShadow: [
                  BoxShadow(color: const Color(0x332C2C2A).withValues(alpha: 0.4 * _t), offset: const Offset(1.1, 1.1), blurRadius: 10),
                ],
              ),
              padding: EdgeInsets.fromLTRB(widget.leading == null ? 20 : 4, top + 14 - 6 * _t, 8, 14 - 6 * _t),
              child: Row(
                children: [
                  if (widget.leading != null) widget.leading!,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 26 - 6 * _t, fontWeight: FontWeight.w800, letterSpacing: 0.3),
                        ),
                        if (widget.subtitle != null)
                          Text(widget.subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13, color: GK.muted, fontWeight: FontWeight.w500)),
                      ],
                    ),
                  ),
                  ...widget.actions,
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class BackBtn extends StatelessWidget {
  const BackBtn({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Kembali',
        onPressed: () => Navigator.of(context).maybePop(),
        icon: const Icon(Icons.arrow_back_rounded),
      );
}

/// Judul seksi dengan aksi "Detail ›" di kanan.
class TitleView extends StatelessWidget {
  const TitleView(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 0, 10),
      child: Row(
        children: [
          Expanded(child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: 0.4))),
          if (action != null)
            TextButton(
              onPressed: onAction,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(action!),
                const SizedBox(width: 2),
                const Icon(Icons.arrow_forward_rounded, size: 18),
              ]),
            ),
        ],
      ),
    );
  }
}

/// Bar aksi bawah: putih, sudut atas membulat, bayangan ke atas.
class BottomBar extends StatelessWidget {
  const BottomBar({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [BoxShadow(color: Color(0x1F2C2C2A), offset: Offset(0, -2), blurRadius: 16)],
      ),
      child: SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 12), child: child)),
    );
  }
}

// ═════════════════════════ Animasi ═════════════════════════

/// Masuk bertahap: fade + geser 30px dari bawah, berurutan per index.
class Entrance extends StatelessWidget {
  const Entrance({super.key, required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return child;
    final i = index.clamp(0, 8).toInt();
    final total = 420 + 70 * i;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval((70 * i) / total, 1, curve: Curves.fastOutSlowIn),
      child: child,
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, 30 * (1 - v)), child: child),
      ),
    );
  }
}

/// Cincin progres melingkar dengan isi di tengah.
class ArcRing extends StatelessWidget {
  const ArcRing({
    super.key,
    required this.value,
    this.size = 112,
    this.stroke = 10,
    this.color = GK.brand,
    this.track = GK.brandSoft,
    this.child,
  });

  final double value, size, stroke;
  final Color color, track;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.clamp(0.0, 1.0).toDouble()),
      duration: MediaQuery.of(context).disableAnimations ? Duration.zero : const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => CustomPaint(
        painter: _ArcPainter(v, color, track, stroke),
        child: SizedBox.square(dimension: size, child: Center(child: child)),
      ),
    );
  }
}

class _ArcPainter extends CustomPainter {
  _ArcPainter(this.v, this.color, this.track, this.stroke);
  final double v, stroke;
  final Color color, track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track;
    canvas.drawArc(rect, 0, math.pi * 2, false, base);
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * v, false, arc);
  }

  @override
  bool shouldRepaint(covariant _ArcPainter old) => old.v != v || old.color != color;
}

/// Gelas bergelombang untuk level stok.
class WaveGlass extends StatefulWidget {
  const WaveGlass({super.key, required this.level, this.color = GK.amberMid, this.width = 60, this.height = 150});
  final double level, width, height;
  final Color color;

  @override
  State<WaveGlass> createState() => _WaveGlassState();
}

class _WaveGlassState extends State<WaveGlass> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Level stok ${(widget.level * 100).round()} persen',
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: GK.ground,
          borderRadius: BorderRadius.circular(widget.width / 2),
          border: Border.all(color: GK.line, width: 3),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(widget.width / 2),
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) => CustomPaint(
              size: Size(widget.width, widget.height),
              painter: _WavePainter(widget.level, _c.value, widget.color),
            ),
          ),
        ),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.level, this.phase, this.color);
  final double level, phase;
  final Color color;

  Path _wave(Size s, double shift, double amp) {
    final y0 = s.height * (1 - level.clamp(0.0, 1.0));
    final p = Path()..moveTo(0, y0);
    for (double x = 0; x <= s.width; x += 2) {
      p.lineTo(x, y0 + math.sin((x / s.width) * 2 * math.pi + (phase + shift) * 2 * math.pi) * amp);
    }
    return p
      ..lineTo(s.width, s.height)
      ..lineTo(0, s.height)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(_wave(size, 0.5, 5), Paint()..color = color.withValues(alpha: 0.35));
    canvas.drawPath(_wave(size, 0, 4), Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _WavePainter old) => true;
}

// ═════════════════════════ Komponen data ═════════════════════════

/// Statistik dengan garis aksen vertikal di kiri.
class AccentStat extends StatelessWidget {
  const AccentStat({super.key, required this.label, required this.value, this.note, this.color = GK.brand, this.icon});
  final String label, value;
  final String? note;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(width: 3, decoration: BoxDecoration(color: color.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(4))),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 13, color: GK.muted, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Row(children: [
                  if (icon != null) ...[Icon(icon, size: 18, color: color), const SizedBox(width: 4)],
                  Flexible(
                    child: Text(value,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
                  ),
                ]),
                if (note != null) Text(note!, style: const TextStyle(fontSize: 12, color: GK.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Angka kecil dengan meteran tipis di bawahnya.
class MiniMeter extends StatelessWidget {
  const MiniMeter({super.key, required this.label, required this.value, required this.caption, this.color = GK.brand});
  final String label, caption;
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        SizedBox(
          width: 72,
          height: 4,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(value: value.clamp(0.0, 1.0).toDouble(), backgroundColor: color.withValues(alpha: 0.18), color: color),
          ),
        ),
        const SizedBox(height: 6),
        Text(caption, style: const TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

/// Deret chip kategori: terpilih = merah penuh, lainnya = garis merah.
class ChipToggle<T> extends StatelessWidget {
  const ChipToggle({super.key, required this.items, required this.value, required this.onChanged});
  final List<(T, String)> items;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          for (final (v, label) in items)
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Material(
                color: v == value ? GK.brand : Colors.white,
                shape: const StadiumBorder(side: BorderSide(color: GK.brand, width: 1.2)),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => onChanged(v),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                    child: Text(label,
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: v == value ? Colors.white : GK.brand)),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class CodeTag extends StatelessWidget {
  const CodeTag(this.code, {super.key, this.strong = false});
  final String code;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: strong ? GK.brandSoft : GK.ground, borderRadius: BorderRadius.circular(8)),
      child: Text(code, style: mono(size: 12, color: strong ? GK.brandDeep : GK.ink)),
    );
  }
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.fg = GK.success, this.bg = GK.successSoft, this.icon});
  final String text;
  final Color fg, bg;
  final IconData? icon;

  const Pill.brand(this.text, {super.key, this.icon})
      : fg = GK.brandDeep,
        bg = GK.brandSoft;
  const Pill.amber(this.text, {super.key, this.icon})
      : fg = GK.amber,
        bg = GK.amberSoft;
  const Pill.coral(this.text, {super.key, this.icon})
      : fg = GK.brand,
        bg = GK.brandSoft;
  const Pill.sky(this.text, {super.key, this.icon})
      : fg = GK.sky,
        bg = GK.skySoft;
  const Pill.gray(this.text, {super.key, this.icon})
      : fg = GK.muted,
        bg = GK.ground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 14, color: fg), const SizedBox(width: 4)],
          Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg)),
        ],
      ),
    );
  }
}

class DashedLine extends StatelessWidget {
  const DashedLine({super.key, this.color = GK.line});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final n = (c.maxWidth / 8).floor();
      return Row(
        children: List.generate(
          n,
          (_) => Expanded(child: Container(height: 1.5, margin: const EdgeInsets.symmetric(horizontal: 2), color: color)),
        ),
      );
    });
  }
}

/// Garis pemisah tipis membulat ala template (2px, warna ground).
class SoftDivider extends StatelessWidget {
  const SoftDivider({super.key});

  @override
  Widget build(BuildContext context) => Container(
        height: 2,
        decoration: BoxDecoration(color: GK.ground, borderRadius: BorderRadius.circular(4)),
      );
}

class KV extends StatelessWidget {
  const KV(this.label, this.value, {super.key, this.strong = false, this.valueColor, this.icon});
  final String label, value;
  final bool strong;
  final Color? valueColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(color: GK.brandSoft, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, size: 18, color: GK.brand),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: icon == null ? 0 : 6),
              child: Text(label, style: const TextStyle(fontSize: 14, color: GK.muted)),
            ),
          ),
          const SizedBox(width: 16),
          Flexible(
            child: Padding(
              padding: EdgeInsets.only(top: icon == null ? 0 : 6),
              child: Text(
                value,
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: strong ? 18 : 14,
                  fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
                  color: valueColor ?? GK.ink,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Penghitung: tombol bulat −/+ dan angka besar.
class Counter extends StatelessWidget {
  const Counter({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 9999,
    this.step = 1,
    this.danger = false,
  });

  final String label;
  final int value, min, max, step;
  final ValueChanged<int> onChanged;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final hot = danger && value > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Container(
          height: 52,
          decoration: BoxDecoration(
            color: hot ? GK.brandSoft : GK.ground,
            borderRadius: BorderRadius.circular(26),
          ),
          child: Row(
            children: [
              RoundIconBtn(
                icon: Icons.remove_rounded,
                tooltip: 'Kurangi $label',
                onTap: value > min ? () => onChanged((value - step).clamp(min, max).toInt()) : null,
              ),
              Expanded(
                child: Text(
                  angka(value),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: hot ? GK.brand : GK.ink),
                ),
              ),
              RoundIconBtn(
                icon: Icons.add_rounded,
                tooltip: 'Tambah $label',
                onTap: value < max ? () => onChanged((value + step).clamp(min, max).toInt()) : null,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class RoundIconBtn extends StatelessWidget {
  const RoundIconBtn({super.key, required this.icon, required this.tooltip, required this.onTap, this.filled = false});
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final on = onTap != null;
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: 52,
        height: 52,
        child: Center(
          child: Material(
            color: filled ? (on ? GK.brand : GK.line) : Colors.white,
            shape: const CircleBorder(),
            elevation: on ? 1 : 0,
            shadowColor: const Color(0x332C2C2A),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                width: 38,
                height: 38,
                child: Icon(icon, size: 20, color: filled ? Colors.white : (on ? GK.brand : GK.muted)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Jejak tahap PO: Dibuat → Dikirim → Diterima → Faktur.
class StageTrack extends StatelessWidget {
  const StageTrack(this.stage, {super.key});
  final PoStage stage;

  static const _labels = ['Dibuat', 'Dikirim', 'Diterima', 'Faktur'];

  @override
  Widget build(BuildContext context) {
    final done = stage.index + 1;
    return Semantics(
      label: 'Tahap PO: ${_labels[done - 1]} selesai',
      child: Row(
        children: List.generate(4, (i) {
          final isDone = i < done;
          final isNext = i == done;
          return Expanded(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(child: Container(height: 3, color: i == 0 ? Colors.transparent : (i < done ? GK.brand : GK.line))),
                    Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isDone ? GK.brand : Colors.white,
                        border: Border.all(color: isDone || isNext ? GK.brand : GK.line, width: 2.5),
                      ),
                      child: isDone ? const Icon(Icons.check_rounded, size: 12, color: Colors.white) : null,
                    ),
                    Expanded(child: Container(height: 3, color: i == 3 ? Colors.transparent : (i < done - 1 ? GK.brand : GK.line))),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  _labels[i],
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: isNext ? FontWeight.w800 : FontWeight.w600,
                    color: isNext ? GK.brand : (isDone ? GK.ink : GK.muted),
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}

/// Jejak tahap Invoice: Konfirmasi → DP → Produksi → Kirim → Lunas.
class InvoiceStageTrack extends StatelessWidget {
  const InvoiceStageTrack({super.key, required this.doneSteps});
  final int doneSteps;

  static const _labels = ['Konfirmasi', 'DP', 'Produksi', 'Kirim', 'Lunas'];

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List.generate(5, (i) {
        final isDone = i < doneSteps;
        final isNext = i == doneSteps;
        return Expanded(
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(child: Container(height: 3, color: i == 0 ? Colors.transparent : (i <= doneSteps ? GK.brand : GK.line))),
                  Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isDone ? GK.brand : Colors.white,
                      border: Border.all(color: isDone || isNext ? GK.brand : GK.line, width: 2.5),
                    ),
                    child: isDone ? const Icon(Icons.check_rounded, size: 12, color: Colors.white) : null,
                  ),
                  Expanded(child: Container(height: 3, color: i == 4 ? Colors.transparent : (i < doneSteps ? GK.brand : GK.line))),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                _labels[i],
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: isNext ? FontWeight.w800 : FontWeight.w600,
                  color: isNext ? GK.brand : (isDone ? GK.ink : GK.muted),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

class Monogram extends StatelessWidget {
  const Monogram(this.text, {super.key, this.size = 48, this.gradient = GK.redGradient});
  final String text;
  final double size;
  final Gradient gradient;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(gradient: gradient, borderRadius: BorderRadius.circular(size * 0.32)),
      child: Text(text, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * 0.36)),
    );
  }
}

void toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}
