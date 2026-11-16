// Login (artboard I-Login). Akun email + kata sandi yang sama dengan app Kotlin; peran ikut akun.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/auth_manager.dart';
import '../app.dart';
import '../kit.dart';
import '../turnstile/turnstile.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false, _lihat = false;
  String? _error;
  String? _turnstileToken;

  Future<void> _masuk() async {
    if (_email.text.trim().isEmpty || _pass.text.isEmpty) {
      setState(() => _error = 'Isi email dan kata sandi.');
      return;
    }
    if (kIsWeb && (_turnstileToken == null || _turnstileToken!.isEmpty)) {
      setState(() => _error = 'Selesaikan verifikasi keamanan Cloudflare terlebih dahulu.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final e = await gk.signIn(_email.text, _pass.text);
    if (mounted) {
      setState(() {
        _busy = false;
        _error = e;
      });
    }
  }

  Future<void> _lupa() async {
    if (!_email.text.contains('@')) {
      setState(() => _error = 'Tulis email dulu, lalu ketuk "Lupa kata sandi".');
      return;
    }
    try {
      await FirebaseAuthManager.sendPasswordReset(_email.text);
      if (mounted) toast(context, 'Tautan ganti kata sandi dikirim ke ${_email.text.trim()}');
    } catch (e) {
      if (mounted) setState(() => _error = pesanGalat(e));
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _pass.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GK.ground,
      body: ListView(padding: EdgeInsets.zero, children: [
        Container(
          height: 360 + MediaQuery.paddingOf(context).top,
          padding: EdgeInsets.fromLTRB(28, 56 + MediaQuery.paddingOf(context).top, 28, 0),
          decoration: BoxDecoration(
            gradient: Tone.red.gradient,
            borderRadius: const BorderRadius.only(bottomLeft: Radius.circular(96), bottomRight: Radius.circular(10)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // Logo Indopack seperti LoginScreen.kt (logo_cupprint dalam lingkaran putih).
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(color: GK.surface, shape: BoxShape.circle),
              clipBehavior: Clip.antiAlias,
              child: Image.asset('assets/logo_cupprint.png', fit: BoxFit.cover, semanticLabel: 'Logo Indopack Lestari'),
            ),
            const SizedBox(height: 24),
            const Text('Indopack\nLestari', style: TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800, height: 1.1)),
            const SizedBox(height: 10),
            Text('Pesanan sablon, produksi, stok,\ndan uang Indopack Lestari.', style: TextStyle(color: GK.onRed, fontSize: 15, height: 1.5)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
          child: AutofillGroup(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Masuk', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text('Pakai akun yang sudah didaftarkan Owner. Peran (Owner, Admin, Operator) ikut akunnya.',
                  style: TextStyle(color: GK.muted, height: 1.5)),
              const SizedBox(height: 20),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                textInputAction: TextInputAction.next,
                decoration: _deco('Email', Icons.mail_outline_rounded),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _pass,
                obscureText: !_lihat,
                autofillHints: const [AutofillHints.password],
                onSubmitted: (_) => _masuk(),
                decoration: _deco('Kata sandi', Icons.lock_outline_rounded).copyWith(
                  suffixIcon: IconButton(
                    tooltip: _lihat ? 'Sembunyikan' : 'Tampilkan',
                    icon: Icon(_lihat ? Icons.visibility_off_rounded : Icons.visibility_rounded, color: GK.muted),
                    onPressed: () => setState(() => _lihat = !_lihat),
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 14),
                GkBanner(icon: Icons.error_rounded, soft: Soft.red, text: _error!),
              ],
              if (kIsWeb) ...[
                const SizedBox(height: 14),
                buildTurnstileWidget(onTokenChanged: (token) {
                  setState(() => _turnstileToken = token);
                }),
              ],
              const SizedBox(height: 18),
              GkButton('Masuk', icon: Icons.login_rounded, wide: true, busy: _busy, onTap: _masuk),
              const SizedBox(height: 6),
              Center(child: GkButton('Lupa kata sandi', kind: BtnKind.text, onTap: _lupa)),
            ]),
          ),
        ),
      ]),
    );
  }

  InputDecoration _deco(String label, IconData icon) => InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: GK.muted),
        filled: true,
        fillColor: GK.surface,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: GK.line)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: GK.line)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: GK.red, width: 1.5)),
      );
}
