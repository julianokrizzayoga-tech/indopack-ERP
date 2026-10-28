// Widget bantu yang tergantung data app: muat ulang otomatis saat data berubah, grafik.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/entities.dart' show ActivityLogEntity;
import 'app.dart';
import 'format.dart';
import 'kit.dart';

/// Buka layar baru.
Future<T?> go<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

/// Gambar ulang setiap kali data app berubah.
class Live extends StatelessWidget {
  const Live({super.key, required this.builder});
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: gk, builder: (context, _) => builder(context));
}

/// Hitung [load] (async) dan hitung ulang saat data berubah. Selama memuat pertama kali tampil [loading].
class LiveFuture<T> extends StatefulWidget {
  const LiveFuture({super.key, required this.load, required this.builder, this.loading});
  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data) builder;
  final Widget? loading;

  @override
  State<LiveFuture<T>> createState() => _LiveFutureState<T>();
}

class _LiveFutureState<T> extends State<LiveFuture<T>> {
  T? _data;
  bool _loaded = false;
  Object? _error;
  Timer? _debounce;
  int _run = 0;

  @override
  void initState() {
    super.initState();
    _reload();
    gk.addListener(_changed);
  }

  @override
  void didUpdateWidget(covariant LiveFuture<T> old) {
    super.didUpdateWidget(old);
    _reload();
  }

  void _changed() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), _reload);
  }

  Future<void> _reload() async {
    final run = ++_run;
    try {
      final d = await widget.load();
      if (mounted && run == _run) {
        setState(() {
          _data = d;
          _loaded = true;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted && run == _run) setState(() => _error = e);
    }
  }

  @override
  void dispose() {
    gk.removeListener(_changed);
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Hasil null tetap hasil (mis. belum pernah tutup buku), bukan "masih memuat".
    if (_loaded) return widget.builder(context, _data as T);
    if (_error != null) {
      return EmptyState(
        icon: Icons.sync_problem_rounded,
        title: 'Data belum bisa dimuat',
        message: pesanGalat(_error!),
        action: GkButton('Coba lagi', icon: Icons.refresh_rounded, small: true, onTap: _reload),
      );
    }
    return widget.loading ?? const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator(color: GK.red)));
  }
}

/// Halaman placeholder untuk layar yang belum dibuat.
class Segera extends StatelessWidget {
  const Segera(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) => GkPage(
        title: title,
        back: true,
        children: const [
          EmptyState(
            icon: Icons.construction_rounded,
            title: 'Sedang dibuat',
            message: 'Layar ini sedang dipindahkan ke tampilan baru. Sementara pakai app Kotlin untuk menu ini.',
          ),
        ],
      );
}

// ───────────────────────── Grafik ─────────────────────────

/// Grafik garis harian dengan area lembut; ketuk/geser untuk melihat nilai per titik.
class LineChartCard extends StatefulWidget {
  const LineChartCard({super.key, required this.values, required this.labels, this.height = 170});
  final List<double> values;
  final List<String> labels;
  final double height;

  @override
  State<LineChartCard> createState() => _LineChartCardState();
}

class _LineChartCardState extends State<LineChartCard> {
  int? _sel;
  static const left = 40.0;

  @override
  Widget build(BuildContext context) {
    final v = widget.values;
    if (v.length < 2) return const SizedBox(height: 60, child: Center(child: Text('Belum ada data', style: tMuted)));
    return LayoutBuilder(builder: (context, c) {
      void pick(Offset p) {
        final i = ((p.dx - left) / (c.maxWidth - left - 6) * (v.length - 1)).round().clamp(0, v.length - 1);
        setState(() => _sel = i);
      }

      final i = _sel ?? v.length - 1;
      return Semantics(
        label: 'Grafik ${v.length} hari, tertinggi ${rpRingkas(v.reduce(math.max))}',
        child: GestureDetector(
          onTapDown: (d) => pick(d.localPosition),
          onHorizontalDragUpdate: (d) => pick(d.localPosition),
          child: CustomPaint(
            size: Size(c.maxWidth, widget.height),
            painter: _LinePainter(v, widget.labels, i, _sel != null),
          ),
        ),
      );
    });
  }
}

double _niceMax(double m) {
  if (m <= 0) return 1;
  final p = math.pow(10, (math.log(m) / math.ln10).floor()).toDouble();
  for (final f in [1, 2, 2.5, 5, 10]) {
    if (f * p >= m) return f * p;
  }
  return 10 * p;
}

void _text(Canvas c, String s, Offset at, {TextAlign align = TextAlign.left, bool bold = false, Color color = GK.muted}) {
  final tp = TextPainter(
    text: TextSpan(text: s, style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: bold ? FontWeight.w800 : FontWeight.w600, color: color)),
    textDirection: TextDirection.ltr,
  )..layout();
  final dx = switch (align) { TextAlign.right => at.dx - tp.width, TextAlign.center => at.dx - tp.width / 2, _ => at.dx };
  tp.paint(c, Offset(dx, at.dy - tp.height / 2));
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.v, this.labels, this.sel, this.showTip);
  final List<double> v;
  final List<String> labels;
  final int sel;
  final bool showTip;

  @override
  void paint(Canvas canvas, Size s) {
    const left = 40.0, top = 8.0;
    final h = s.height - 30;
    final maxY = _niceMax(v.reduce(math.max));
    final grid = Paint()..color = GK.grid;
    for (final t in [0.0, maxY / 2, maxY]) {
      final y = top + (1 - t / maxY) * h;
      canvas.drawLine(Offset(left, y), Offset(s.width, y), grid);
      _text(canvas, t == 0 ? '0' : ringkas(t), Offset(left - 8, y), align: TextAlign.right);
    }
    Offset p(int i) => Offset(left + i / (v.length - 1) * (s.width - left - 6), top + (1 - v[i] / maxY) * h);
    final line = Path()..moveTo(p(0).dx, p(0).dy);
    for (var i = 1; i < v.length; i++) {
      line.lineTo(p(i).dx, p(i).dy);
    }
    final area = Path.from(line)
      ..lineTo(p(v.length - 1).dx, top + h)
      ..lineTo(left, top + h)
      ..close();
    canvas.drawPath(area, Paint()..color = GK.red.withValues(alpha: 0.10));
    canvas.drawPath(line, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..strokeJoin = StrokeJoin.round..color = GK.red);
    if (labels.isNotEmpty) {
      _text(canvas, labels.first, Offset(left, s.height - 8));
      _text(canvas, labels[labels.length ~/ 2], Offset(p(labels.length ~/ 2).dx, s.height - 8), align: TextAlign.center);
      _text(canvas, labels.last, Offset(s.width - 6, s.height - 8), align: TextAlign.right);
    }
    if (showTip) canvas.drawLine(Offset(p(sel).dx, top), Offset(p(sel).dx, top + h), Paint()..color = GK.ink.withValues(alpha: 0.35));
    canvas.drawCircle(p(sel), 6, Paint()..color = Colors.white);
    canvas.drawCircle(p(sel), 4, Paint()..color = GK.red);
    // Label nilai di kotak gelap di atas titik, supaya tidak tertimpa garis.
    final tip = '${labels.isEmpty ? '' : '${labels[sel]} · '}${ringkas(v[sel])}';
    final tp = TextPainter(
      text: TextSpan(text: tip, style: const TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white)),
      textDirection: TextDirection.ltr,
    )..layout();
    final w = tp.width + 16, hh = tp.height + 8;
    final x = (p(sel).dx - w / 2).clamp(left, s.width - w).toDouble();
    final y = math.max(0.0, p(sel).dy - hh - 10);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, hh), const Radius.circular(8)), Paint()..color = GK.ink);
    tp.paint(canvas, Offset(x + 8, y + 4));
  }

  @override
  bool shouldRepaint(covariant _LinePainter o) => o.sel != sel || o.v != v || o.showTip != showTip;
}

/// Batang naik (masuk, biru) dan turun (keluar, merah) per periode, dengan selisih di bawah.
class ArusChart extends StatelessWidget {
  const ArusChart({super.key, required this.masuk, required this.keluar, required this.labels, this.labelMasuk = 'Piutang masuk', this.labelKeluar = 'Hutang keluar'});
  final List<double> masuk, keluar;
  final List<String> labels;
  final String labelMasuk, labelKeluar;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 14, children: [
          _Legend(GK.blue, labelMasuk),
          _Legend(GK.red, labelKeluar),
        ]),
        const SizedBox(height: 10),
        Semantics(
          label: 'Arus kas ${labels.length} minggu',
          child: LayoutBuilder(
            builder: (context, c) => CustomPaint(size: Size(c.maxWidth, 200), painter: _ArusPainter(masuk, keluar, labels)),
          ),
        ),
      ]);
}

class _Legend extends StatelessWidget {
  const _Legend(this.color, this.label);
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      ]);
}

class _ArusPainter extends CustomPainter {
  _ArusPainter(this.masuk, this.keluar, this.labels);
  final List<double> masuk, keluar;
  final List<String> labels;

  @override
  void paint(Canvas canvas, Size s) {
    const left = 40.0, nol = 86.0, skala = 80.0;
    final all = [...masuk, ...keluar];
    final maxY = _niceMax(all.isEmpty ? 1 : all.reduce(math.max));
    final grid = Paint()..color = GK.grid;
    for (final (t, label) in [(-1.0, '−${ringkas(maxY)}'), (0.0, '0'), (1.0, ringkas(maxY))]) {
      final y = nol - t * skala;
      canvas.drawLine(Offset(left, y), Offset(s.width, y), t == 0 ? (Paint()..color = const Color(0xFFA5A29C)) : grid);
      _text(canvas, label, Offset(left - 8, y), align: TextAlign.right);
    }
    if (masuk.isEmpty) return;
    final slot = (s.width - left) / masuk.length;
    // Banyak titik (mis. 30 hari): batang menyesuaikan ruang, label hanya sekitar 6.
    final lebar = math.min(11.0, slot * 0.35);
    final tiap = (masuk.length / 6).ceil();
    for (var i = 0; i < masuk.length; i++) {
      final cx = left + slot * (i + 0.5);
      final up = masuk[i] / maxY * skala, down = keluar[i] / maxY * skala;
      canvas.drawRRect(
        RRect.fromRectAndCorners(Rect.fromLTRB(cx - lebar, nol - 1 - up, cx + lebar, nol - 1), topLeft: const Radius.circular(4), topRight: const Radius.circular(4)),
        Paint()..color = GK.blue,
      );
      canvas.drawRRect(
        RRect.fromRectAndCorners(Rect.fromLTRB(cx - lebar, nol + 1, cx + lebar, nol + 1 + down), bottomLeft: const Radius.circular(4), bottomRight: const Radius.circular(4)),
        Paint()..color = GK.red,
      );
      if (i % tiap == (masuk.length - 1) % tiap) _text(canvas, labels[i], Offset(cx, 180), align: TextAlign.center);
      if (masuk.length > 8) continue;
      final selisih = masuk[i] - keluar[i];
      _text(canvas, '${selisih >= 0 ? '+' : '−'}${ringkas(selisih.abs())}', Offset(cx, 194), align: TextAlign.center, bold: true, color: GK.ink);
    }
  }

  @override
  bool shouldRepaint(covariant _ArusPainter old) => old.masuk != masuk || old.keluar != keluar;
}

/// Nama pendek pelaku log (bagian sebelum @).
String pelakuPendek(String? email) => (email ?? '').trim().isEmpty ? 'Sistem' : email!.split('@').first;

/// Riwayat aktivitas ala Odoo chatter: judul, nilai lama → baru, siapa & kapan.
class RiwayatList extends StatelessWidget {
  const RiwayatList(this.log, {super.key, this.onTap});
  final List<ActivityLogEntity> log;
  final void Function(ActivityLogEntity)? onTap;

  @override
  Widget build(BuildContext context) {
    if (log.isEmpty) return const GkCard(child: Text('Belum ada riwayat.', style: tMuted));
    return GkCard(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
      child: Column(children: [
        for (final (i, l) in log.indexed) ...[
          InkWell(
            onTap: onTap == null ? null : () => onTap!(l),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 10,
                  height: 10,
                  margin: const EdgeInsets.only(top: 5),
                  decoration: BoxDecoration(color: i == 0 ? GK.red : GK.line, shape: BoxShape.circle),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(l.judul, style: tB),
                    if ((l.perubahan ?? '').isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(l.perubahan!, style: const TextStyle(fontSize: 13, height: 1.35, color: GK.ink)),
                      )
                    else if (l.deskripsi.isNotEmpty && !l.judul.contains(l.deskripsi))
                      Text(l.deskripsi, style: const TextStyle(fontSize: 13, color: GK.ink), maxLines: 2, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    Text('${pelakuPendek(l.pelaku)} · ${tglPendek(DateTime.fromMillisecondsSinceEpoch(l.timestamp))} ${jam(DateTime.fromMillisecondsSinceEpoch(l.timestamp))}',
                        style: tSmall),
                  ]),
                ),
              ]),
            ),
          ),
          if (i < log.length - 1) const Divider(height: 1),
        ],
      ]),
    );
  }
}

/// Riwayat satu dokumen (invoice, produk, customer, PO): semua log dengan referensi [refIds].
class RiwayatDokumen extends StatelessWidget {
  const RiwayatDokumen(this.refIds, {super.key, this.maks = 15});
  final List<String> refIds;
  final int maks;

  @override
  Widget build(BuildContext context) => RiwayatList(gk.repo.riwayatDokumen(refIds).take(maks).toList());
}
