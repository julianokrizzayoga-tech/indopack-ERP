// Login (Stitch 01_login_apk_masuk_ke_sistem). Autentikasi Firebase email + kata sandi; peran ikut akun.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/auth_manager.dart';
import '../../core/vps_sync_client.dart';
import '../app.dart';
import '../kit.dart';
import '../turnstile/turnstile.dart';
import '../widgets/stitch_exact_components.dart';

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
    String? serverTicket;
    if (kIsWeb) {
      final v = await VpsSyncClient.verifikasiTurnstileServer(
        _turnstileToken!,
        _email.text.trim(),
      );
      if (!v.success || v.ticket == null || v.ticket!.isEmpty) {
        if (mounted) {
          setState(() {
            _busy = false;
            _error = v.error ?? 'Verifikasi Cloudflare Turnstile gagal.';
          });
        }
        return;
      }
      serverTicket = v.ticket;
    }
    final e = await gk.signIn(_email.text, _pass.text, serverTicket: serverTicket);
    if (mounted) {
      setState(() {
        _busy = false;
        _error = e;
      });
    }
  }

  Future<void> _lupa() async {
    if (!_email.text.contains('@')) {
      setState(() => _error = 'Tulis email dulu, lalu ketuk "Lupa Kata Sandi?".');
      return;
    }
    if (kIsWeb && (_turnstileToken == null || _turnstileToken!.isEmpty)) {
      setState(() => _error = 'Selesaikan verifikasi keamanan Cloudflare terlebih dahulu.');
      return;
    }
    try {
      final msg = await FirebaseAuthManager.sendPasswordReset(
        _email.text,
        turnstileToken: _turnstileToken,
      );
      if (mounted) toast(context, msg);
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
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 390),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: GK.surface,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: GK.line),
                  boxShadow: const [
                    BoxShadow(color: Color(0x0A18181B), offset: Offset(0, 6), blurRadius: 16),
                  ],
                ),
                child: AutofillGroup(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Column(
                        children: [
                          const StitchLogoAvatar(size: 76),
                          const SizedBox(height: 12),
                          Text(
                            'PT IndoPack Lestari',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: GK.font,
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                              height: 28 / 22,
                              color: GK.ink,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Sistem Operasional Pabrik & ERP',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w400,
                              height: 16 / 12,
                              color: GK.muted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      _fieldLabel('Email'),
                      const SizedBox(height: 4),
                      TextField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        textInputAction: TextInputAction.next,
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: GK.ink),
                        decoration: _deco('nama@indopack.co.id'),
                      ),
                      const SizedBox(height: 16),
                      _fieldLabel('Kata Sandi'),
                      const SizedBox(height: 4),
                      TextField(
                        controller: _pass,
                        obscureText: !_lihat,
                        autofillHints: const [AutofillHints.password],
                        onSubmitted: (_) => _masuk(),
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: GK.ink),
                        decoration: _deco('Masukkan kata sandi').copyWith(
                          contentPadding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                          suffixIcon: IconButton(
                            tooltip: _lihat ? 'Sembunyikan kata sandi' : 'Tampilkan kata sandi',
                            icon: Icon(
                              _lihat ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                              size: 20,
                              color: GK.muted,
                            ),
                            onPressed: () => setState(() => _lihat = !_lihat),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _lupa,
                          style: TextButton.styleFrom(
                            foregroundColor: GK.red,
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                            minimumSize: const Size(48, 36),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text(
                            'Lupa Kata Sandi?',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                          ),
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        GkBanner(icon: Icons.error_rounded, soft: Soft.red, text: _error!),
                      ],
                      if (kIsWeb) ...[
                        const SizedBox(height: 12),
                        buildTurnstileWidget(onTokenChanged: (token) {
                          setState(() => _turnstileToken = token);
                        }),
                      ],
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 48,
                        child: FilledButton(
                          onPressed: _busy ? null : _masuk,
                          style: FilledButton.styleFrom(
                            backgroundColor: GK.red,
                            foregroundColor: Colors.white,
                            disabledBackgroundColor: GK.red.withValues(alpha: 0.6),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            elevation: 0,
                          ),
                          child: _busy
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Text(
                                  'Masuk ke Sistem',
                                  style: TextStyle(
                                    fontFamily: GK.font,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _fieldLabel(String text) => Text(
        text,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: GK.ink),
      );

  InputDecoration _deco(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w400, color: GK.muted),
        filled: true,
        fillColor: GK.segBg,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: GK.line)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: GK.line)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: GK.red, width: 1.5)),
      );
}
