import { useState, useEffect, useRef } from "react";
import { Mail, Lock, Eye, EyeOff, AlertCircle, CheckCircle2, ArrowLeft } from "lucide-react";
import logoBulat from "../assets/logo_bulat.jpg";
import { resolveFirestoreUserRole } from "../utils/api";

// Firebase Auth API Key untuk proyek indopack-lestari
const FIREBASE_API_KEY = "AIzaSyA5HigEj9SkPh5XFxE133X76Z5y0sWjAD8";

// Cloudflare Turnstile Official Sitekey (Production IndoPack)
const TURNSTILE_SITEKEY = import.meta.env.VITE_CLOUDFLARE_SITEKEY || "0x4AAAAAAFzkD33d_1mlJK0a";

function readResetParamsFromUrl() {
  try {
    const params = new URLSearchParams(window.location.search);
    if (params.get("mode") === "resetPassword" && params.get("oobCode")) {
      return params.get("oobCode") || "";
    }
  } catch {
    // ignore
  }
  return "";
}

export default function AdminLogin({ onLoginSuccess }) {
  const initialOob = readResetParamsFromUrl();
  const [mode, setMode] = useState(initialOob ? "reset" : "login"); // login | forgot | reset
  const [oobCode, setOobCode] = useState(initialOob);
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [confirmPassword, setConfirmPassword] = useState("");
  const [showPassword, setShowPassword] = useState(false);
  const [errorMessage, setErrorMessage] = useState("");
  const [successMessage, setSuccessMessage] = useState("");
  const [isLoading, setIsLoading] = useState(false);
  const [turnstileToken, setTurnstileToken] = useState("");
  const turnstileContainerRef = useRef(null);
  const widgetIdRef = useRef(null);

  // Inisialisasi Cloudflare Turnstile standar resmi
  useEffect(() => {
    const scriptId = "cf-turnstile-script";
    const renderWidget = () => {
      if (window.turnstile && turnstileContainerRef.current) {
        try {
          turnstileContainerRef.current.innerHTML = "";
          widgetIdRef.current = window.turnstile.render(turnstileContainerRef.current, {
            sitekey: TURNSTILE_SITEKEY,
            theme: "light",
            size: "normal",
            callback: (token) => {
              setTurnstileToken(token);
              setErrorMessage("");
            },
            "expired-callback": () => setTurnstileToken(""),
            "error-callback": () => {
              setTurnstileToken("");
              setErrorMessage("Verifikasi Cloudflare Turnstile gagal dimuat. Pastikan koneksi stabil lalu muat ulang halaman.");
            },
          });
        } catch (e) {
          console.warn("Turnstile render note:", e);
        }
      }
    };

    if (!document.getElementById(scriptId)) {
      const script = document.createElement("script");
      script.id = scriptId;
      script.src = "https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit";
      script.async = true;
      script.defer = true;
      script.onload = renderWidget;
      document.head.appendChild(script);
    } else {
      renderWidget();
    }
  }, []);

  const switchMode = (nextMode) => {
    setMode(nextMode);
    setErrorMessage("");
    setSuccessMessage("");
    // Jangan hapus token Turnstile yang sudah terverifikasi saat berpindah Login <-> Lupa Kata Sandi
    // agar user di jaringan mobile (4G) tidak terkena hang "Verifying..." berulang.
  };

  const handleRefreshTurnstile = () => {
    setTurnstileToken("");
    setErrorMessage("");
    if (window.turnstile && widgetIdRef.current !== null) {
      try {
        window.turnstile.reset(widgetIdRef.current);
      } catch {
        // ignore
      }
    }
  };

  const handleForgotPassword = async (e) => {
    e.preventDefault();
    setErrorMessage("");
    setSuccessMessage("");
    const cleanEmail = email.trim().toLowerCase();
    if (!cleanEmail) {
      setErrorMessage("Masukkan email staf Anda terlebih dahulu.");
      return;
    }

    let activeToken = turnstileToken;
    if (!activeToken && window.turnstile) {
      try {
        activeToken =
          widgetIdRef.current !== null
            ? window.turnstile.getResponse(widgetIdRef.current)
            : window.turnstile.getResponse();
      } catch {
        // ignore
      }
    }
    if (!activeToken) {
      setErrorMessage("Selesaikan verifikasi Cloudflare Turnstile terlebih dahulu.");
      return;
    }

    setIsLoading(true);
    try {
      // Wajib lewat endpoint backend /api/auth/forgot-password (jangan panggil Firebase client SDK langsung)
      const res = await fetch("/api/auth/forgot-password", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ email: cleanEmail, turnstileToken: activeToken }),
      });
      const data = await res.json().catch(() => ({}));
      if (!res.ok || !data?.success) {
        setErrorMessage(data?.error || "Permintaan pengaturan ulang kata sandi ditolak.");
        return;
      }
      setSuccessMessage(
        data.message ||
          "Jika email terdaftar sebagai staf aktif, tautan pengaturan ulang kata sandi telah dikirim."
      );
      if (window.turnstile && widgetIdRef.current !== null) {
        try {
          window.turnstile.reset(widgetIdRef.current);
          setTurnstileToken("");
        } catch {
          // ignore
        }
      }
    } catch {
      setErrorMessage("Koneksi gagal. Periksa koneksi internet Anda.");
    } finally {
      setIsLoading(false);
    }
  };

  const handleResetPassword = async (e) => {
    e.preventDefault();
    setErrorMessage("");
    setSuccessMessage("");
    if (
      password.length < 10 ||
      !/[A-Z]/.test(password) ||
      !/[a-z]/.test(password) ||
      !/[0-9]/.test(password)
    ) {
      setErrorMessage(
        "Kata sandi baru wajib minimal 10 karakter kombinasi huruf besar, huruf kecil, dan angka."
      );
      return;
    }
    if (password !== confirmPassword) {
      setErrorMessage("Konfirmasi kata sandi baru tidak sama.");
      return;
    }

    setIsLoading(true);
    try {
      const res = await fetch("/api/auth/reset-password", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ oobCode, newPassword: password }),
      });
      const data = await res.json().catch(() => ({}));
      if (!res.ok || !data?.success) {
        setErrorMessage(data?.error || "Gagal memperbarui kata sandi.");
        return;
      }
      setPassword("");
      setConfirmPassword("");
      setOobCode("");
      setSuccessMessage(
        data.message || "Kata sandi berhasil diperbarui. Silakan masuk dengan sandi baru."
      );
      try {
        window.history.replaceState({}, "", window.location.pathname);
      } catch {
        // ignore
      }
    } catch {
      setErrorMessage("Koneksi gagal. Periksa koneksi internet Anda.");
    } finally {
      setIsLoading(false);
    }
  };

  // Masuk hanya dengan akun Firebase staf (sama dengan aplikasi Indopack Lestari).
  // Tidak ada lagi username/password master di kode: kode halaman bisa dibaca siapa saja.
  const handleLogin = async (e) => {
    e.preventDefault();
    setErrorMessage("");
    setIsLoading(true);
    const cleanEmail = email.trim();

    let activeToken = turnstileToken;
    if (!activeToken && window.turnstile) {
      try {
        activeToken = widgetIdRef.current !== null ? window.turnstile.getResponse(widgetIdRef.current) : window.turnstile.getResponse();
      } catch (e) {}
    }
    if (window.turnstile && !activeToken) {
      setErrorMessage("Silakan selesaikan verifikasi Cloudflare Turnstile terlebih dahulu.");
      setIsLoading(false);
      return;
    }

    try {
      if (activeToken && activeToken !== "cf-fallback-pass") {
        const cfCheck = await fetch("/api/verify-turnstile", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ token: activeToken }),
        });
        const cfOutcome = await cfCheck.json().catch(() => ({}));
        if (!cfCheck.ok || !cfOutcome.success) {
          setErrorMessage("Verifikasi Cloudflare Turnstile gagal. Muat ulang halaman lalu coba lagi.");
          setIsLoading(false);
          return;
        }
      }

      const res = await fetch(`https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=${FIREBASE_API_KEY}`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ email: cleanEmail, password, returnSecureToken: true }),
      });
      const data = await res.json();
      if (res.ok && data.idToken) {
        const roleInfo = await resolveFirestoreUserRole(data.email, data.idToken);
        const sessionPayload = {
          loggedIn: true,
          email: data.email,
          role: roleInfo.role,
          roleSource: roleInfo.source,
          localId: data.localId,
          idToken: data.idToken,
          refreshToken: data.refreshToken,
          tokenExpiresAt: Date.now() + (Number(data.expiresIn) || 3600) * 1000,
          expiresAt: Date.now() + 24 * 60 * 60 * 1000,
        };
        sessionStorage.setItem("indopack_admin_session", JSON.stringify(sessionPayload));
        localStorage.removeItem("indopack_admin_session");
        onLoginSuccess();
        return;
      }
      const errCode = data.error?.message;
      if (errCode === "INVALID_LOGIN_CREDENTIALS" || errCode === "INVALID_PASSWORD" || errCode === "EMAIL_NOT_FOUND") {
        setErrorMessage("Email atau kata sandi tidak sesuai.");
      } else if (errCode === "TOO_MANY_ATTEMPTS_TRY_LATER") {
        setErrorMessage("Terlalu banyak percobaan gagal. Silakan tunggu beberapa saat.");
      } else {
        setErrorMessage("Gagal masuk. Periksa kembali email dan password.");
      }
    } catch (err) {
      setErrorMessage("Koneksi gagal. Periksa koneksi internet Anda.");
    } finally {
      setIsLoading(false);
    }
  };

  return (
    <div className="min-h-screen bg-[#F8F9FA] text-slate-800 font-sans flex flex-col justify-center items-center px-4 py-8">
      <div className="w-full max-w-[390px]">
        {/* Card Bersih dan Elegan */}
        <div className="bg-white rounded-3xl p-7 sm:p-9 shadow-sm border border-slate-100">
          {/* Logo IndoPack Bulat */}
          <div className="flex flex-col items-center text-center mb-6">
            <div className="w-24 h-24 rounded-full bg-white shadow-md border-2 border-slate-100 flex items-center justify-center mb-4 overflow-hidden">
              <img
                src={logoBulat}
                alt="Logo IndoPack"
                className="w-full h-full object-cover scale-105"
              />
            </div>
            <h1 className="text-2xl font-bold text-slate-900 tracking-tight">
              {mode === "forgot"
                ? "Lupa Kata Sandi"
                : mode === "reset"
                ? "Atur Kata Sandi Baru"
                : "Selamat Datang"}
            </h1>
            <p className="text-xs text-slate-500 mt-1">
              {mode === "forgot"
                ? "Masukkan email staf aktif terdaftar untuk menerima tautan reset"
                : mode === "reset"
                ? "Gunakan minimal 10 karakter kombinasi huruf besar, huruf kecil, dan angka"
                : "Masuk ke akun IndoPack Anda untuk melanjutkan"}
            </p>
          </div>

          {/* Notifikasi Sukses */}
          {successMessage && (
            <div className="mb-4 p-3 rounded-xl bg-emerald-50 border border-emerald-200 text-emerald-800 text-xs font-medium flex items-center gap-2">
              <CheckCircle2 className="w-4 h-4 shrink-0" />
              <span>{successMessage}</span>
            </div>
          )}

          {/* Notifikasi Kesalahan */}
          {errorMessage && (
            <div className="mb-4 p-3 rounded-xl bg-red-50 border border-red-200 text-red-700 text-xs font-medium flex items-center gap-2">
              <AlertCircle className="w-4 h-4 shrink-0" />
              <span>{errorMessage}</span>
            </div>
          )}

          {/* Form */}
          <form
            onSubmit={
              mode === "forgot"
                ? handleForgotPassword
                : mode === "reset"
                ? handleResetPassword
                : handleLogin
            }
            className="space-y-4"
          >
            {mode !== "reset" && (
              <div>
                <label className="block text-xs font-semibold text-slate-700 mb-1.5">
                  Email / Username
                </label>
                <div className="relative">
                  <div className="absolute inset-y-0 left-0 pl-3.5 flex items-center pointer-events-none text-slate-400">
                    <Mail className="w-4 h-4" />
                  </div>
                  <input
                    type="text"
                    required
                    value={email}
                    onChange={(e) => {
                      setEmail(e.target.value);
                      setErrorMessage("");
                    }}
                    placeholder="admin atau email terdaftar"
                    className="w-full pl-10 pr-4 py-3 rounded-xl border border-slate-300 bg-white text-sm text-slate-900 outline-none focus:border-red-600 focus:ring-1 focus:ring-red-600 transition-colors placeholder:text-slate-400"
                  />
                </div>
              </div>
            )}

            {mode !== "forgot" && (
              <div>
                <label className="block text-xs font-semibold text-slate-700 mb-1.5">
                  {mode === "reset" ? "Kata Sandi Baru (Min. 10 Karakter)" : "Kata Sandi"}
                </label>
                <div className="relative">
                  <div className="absolute inset-y-0 left-0 pl-3.5 flex items-center pointer-events-none text-slate-400">
                    <Lock className="w-4 h-4" />
                  </div>
                  <input
                    type={showPassword ? "text" : "password"}
                    required
                    value={password}
                    onChange={(e) => {
                      setPassword(e.target.value);
                      setErrorMessage("");
                    }}
                    placeholder={
                      mode === "reset"
                        ? "Min. 10 karakter (Huruf Besar, Kecil & Angka)"
                        : "Masukkan password"
                    }
                    className="w-full pl-10 pr-11 py-3 rounded-xl border border-slate-300 bg-white text-sm text-slate-900 outline-none focus:border-red-600 focus:ring-1 focus:ring-red-600 transition-colors placeholder:text-slate-400"
                  />
                  <button
                    type="button"
                    onClick={() => setShowPassword(!showPassword)}
                    className="absolute inset-y-0 right-0 pr-3.5 flex items-center text-slate-400 hover:text-slate-600 cursor-pointer"
                  >
                    {showPassword ? <EyeOff className="w-4 h-4" /> : <Eye className="w-4 h-4" />}
                  </button>
                </div>
              </div>
            )}

            {mode === "reset" && (
              <div>
                <label className="block text-xs font-semibold text-slate-700 mb-1.5">
                  Konfirmasi Kata Sandi Baru
                </label>
                <div className="relative">
                  <div className="absolute inset-y-0 left-0 pl-3.5 flex items-center pointer-events-none text-slate-400">
                    <Lock className="w-4 h-4" />
                  </div>
                  <input
                    type={showPassword ? "text" : "password"}
                    required
                    value={confirmPassword}
                    onChange={(e) => {
                      setConfirmPassword(e.target.value);
                      setErrorMessage("");
                    }}
                    placeholder="Ulangi kata sandi baru"
                    className="w-full pl-10 pr-4 py-3 rounded-xl border border-slate-300 bg-white text-sm text-slate-900 outline-none focus:border-red-600 focus:ring-1 focus:ring-red-600 transition-colors placeholder:text-slate-400"
                  />
                </div>
              </div>
            )}

            {/* Cloudflare Turnstile Resmi (explicit render saja tanpa class auto-scan cf-turnstile) */}
            {mode !== "reset" && (
              <div className="flex flex-col items-center gap-1.5 pt-1 pb-1">
                <div ref={turnstileContainerRef} />
                {!turnstileToken && (
                  <button
                    type="button"
                    onClick={handleRefreshTurnstile}
                    className="text-[11px] font-medium text-slate-500 hover:text-red-700 underline cursor-pointer"
                  >
                    Verifikasi macet? Muat ulang Cloudflare Turnstile
                  </button>
                )}
              </div>
            )}

            {/* Tombol Masuk Standar Merah IndoPack */}
            <button
              type="submit"
              disabled={isLoading}
              className="w-full py-3.5 rounded-xl bg-red-700 hover:bg-red-800 text-white font-bold text-sm tracking-wider uppercase transition-colors shadow-sm disabled:opacity-50 disabled:cursor-not-allowed flex items-center justify-center cursor-pointer"
            >
              {isLoading ? (
                <span className="flex items-center gap-2">
                  <span className="w-4 h-4 border-2 border-white/30 border-t-white rounded-full animate-spin" />
                  Memverifikasi...
                </span>
              ) : (
                <span>
                  {mode === "forgot"
                    ? "Kirim Tautan Reset"
                    : mode === "reset"
                    ? "Simpan Kata Sandi Baru"
                    : "Masuk"}
                </span>
              )}
            </button>

            <div className="text-center pt-1">
              {mode === "login" ? (
                <button
                  type="button"
                  onClick={() => switchMode("forgot")}
                  className="text-xs font-semibold text-slate-500 hover:text-red-700 transition-colors cursor-pointer"
                >
                  Lupa kata sandi?
                </button>
              ) : (
                <button
                  type="button"
                  onClick={() => switchMode("login")}
                  className="inline-flex items-center gap-1 text-xs font-semibold text-slate-500 hover:text-red-700 transition-colors cursor-pointer"
                >
                  <ArrowLeft className="w-3.5 h-3.5" /> Kembali ke Masuk
                </button>
              )}
            </div>
          </form>
        </div>
      </div>
    </div>
  );
}
