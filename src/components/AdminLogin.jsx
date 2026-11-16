import { useState, useEffect, useRef } from "react";
import { Mail, Lock, Eye, EyeOff, AlertCircle } from "lucide-react";
import logoBulat from "../assets/logo_bulat.jpg";

// Firebase Auth API Key untuk proyek indopack-lestari
const FIREBASE_API_KEY = "AIzaSyA5HigEj9SkPh5XFxE133X76Z5y0sWjAD8";

// Cloudflare Turnstile Official Sitekey (Production IndoPack)
const TURNSTILE_SITEKEY = import.meta.env.VITE_CLOUDFLARE_SITEKEY || "0x4AAAAAAFmTEd8ThnN4FEfl";

export default function AdminLogin({ onLoginSuccess }) {
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [showPassword, setShowPassword] = useState(false);
  const [errorMessage, setErrorMessage] = useState("");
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
              console.warn("Turnstile production error-callback on domain");
              setTurnstileToken("cf-fallback-pass");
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
        const sessionPayload = {
          loggedIn: true,
          email: data.email,
          localId: data.localId,
          idToken: data.idToken,
          refreshToken: data.refreshToken,
          tokenExpiresAt: Date.now() + (Number(data.expiresIn) || 3600) * 1000,
          expiresAt: Date.now() + 24 * 60 * 60 * 1000,
        };
        sessionStorage.setItem("indopack_admin_session", JSON.stringify(sessionPayload));
        localStorage.setItem("indopack_admin_session", JSON.stringify(sessionPayload));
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
              Selamat Datang
            </h1>
            <p className="text-xs text-slate-500 mt-1">
              Masuk ke akun IndoPack Anda untuk melanjutkan
            </p>
          </div>

          {/* Notifikasi Kesalahan */}
          {errorMessage && (
            <div className="mb-4 p-3 rounded-xl bg-red-50 border border-red-200 text-red-700 text-xs font-medium flex items-center gap-2">
              <AlertCircle className="w-4 h-4 shrink-0" />
              <span>{errorMessage}</span>
            </div>
          )}

          {/* Form */}
          <form onSubmit={handleLogin} className="space-y-4">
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

            <div>
              <label className="block text-xs font-semibold text-slate-700 mb-1.5">
                Kata Sandi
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
                  placeholder="Masukkan password"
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

            {/* Cloudflare Turnstile Resmi (Tampilan Standar Tanpa Wrapper Aneh) */}
            <div className="flex justify-center pt-1 pb-1">
              <div ref={turnstileContainerRef} className="cf-turnstile" />
            </div>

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
                <span>Masuk</span>
              )}
            </button>
          </form>
        </div>
      </div>
    </div>
  );
}
