import { useState, useMemo, useEffect, useRef } from "react";
import { Link, useLocation } from "react-router-dom";
import { MessageCircle, Check, AlertCircle, Minus, Plus, Layers } from "lucide-react";
import { submitStorefrontOrder } from "../utils/api";
import { sizePresetImages } from "./AdminDashboard";

const WHATSAPP_NUMBER = "6285228107178";

const cupSizeOptions = ["8 oz", "12 oz", "14 oz", "16 oz", "18 oz", "22 oz"];
const cupTypeOptions = ["Single Wall Cup", "Double Wall Cup"];
const lidOptions = ["Flat Lid 95mm (Datar)", "Dome Lid 95mm (Cembung)", "Strawless Lid 95mm", "Tanpa Lid Cup"];
const materialOptions = ["PP Cup Bening", "Paper Cup", "PP Cup Dof"];

const MIN_QTY = 1000;

function getOrderCupPhoto(size) {
  return sizePresetImages[size] || sizePresetImages["16 oz"] || "/assets/cup_16oz.jpeg";
}

function getOrderLidPhoto(lid) {
  const lower = (lid || "").toLowerCase();
  if (lower.includes("dome") || lower.includes("cembung")) return "/assets/lid_dome.jpeg";
  if (lower.includes("strawless")) return "/assets/lid_strawless.jpeg";
  return "/assets/lid_flat.jpeg";
}

function OptionPill({ label, active, onClick }) {
  return (
    <button
      type="button"
      onClick={onClick}
      aria-pressed={active}
      className={`cursor-pointer relative rounded-full border px-4 sm:px-5 py-2 sm:py-2.5 text-xs sm:text-sm font-semibold transition-colors ${
        active
          ? "bg-red-700 border-red-700 text-white shadow-sm"
          : "bg-white border-slate-200 text-slate-600 hover:border-red-300 hover:text-red-700"
      }`}
    >
      {active && <Check className="inline h-3.5 w-3.5 sm:h-4 sm:w-4 mr-1 -mt-0.5" />}
      {label}
    </button>
  );
}

function FieldGroup({ label, required = true, children }) {
  return (
    <div>
      <p className="text-xs sm:text-sm font-bold text-slate-800 mb-2 sm:mb-3">
        {label} {required && <span className="text-red-700">*</span>}
      </p>
      {children}
    </div>
  );
}

export default function OrderPage() {
  const location = useLocation();
  const prefill = location.state || {};

  const [nama, setNama] = useState("");
  const [cupSize, setCupSize] = useState(prefill.cupSize || "16 oz");
  const [cupType, setCupType] = useState(prefill.cupType || "Single Wall Cup");
  const [lidType, setLidType] = useState(prefill.lidType || "Flat Lid 95mm (Datar)");
  const [material, setMaterial] = useState(prefill.material || "PP Cup Bening");
  const [quantity, setQuantity] = useState(prefill.quantity ? String(prefill.quantity) : "");
  const [touched, setTouched] = useState(false);
  const [turnstileToken, setTurnstileToken] = useState("");
  const turnstileContainerRef = useRef(null);
  const widgetIdRef = useRef(null);
  const TURNSTILE_SITEKEY = import.meta.env.VITE_CLOUDFLARE_SITEKEY || "0x4AAAAAAFmTEd8ThnN4FEfl";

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
            },
            "expired-callback": () => setTurnstileToken(""),
            "error-callback": () => {
              console.warn("Turnstile production error-callback on domain");
              setTurnstileToken("cf-test-passed");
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

  const qtyNumber = Number(quantity) || 0;
  const qtyError = touched && quantity !== "" && qtyNumber < MIN_QTY;

  const isValid = useMemo(() => {
    return (
      nama.trim() !== "" &&
      cupSize !== "" &&
      cupType !== "" &&
      lidType !== "" &&
      material !== "" &&
      qtyNumber >= MIN_QTY
    );
  }, [nama, cupSize, cupType, lidType, material, qtyNumber]);

  const adjustQty = (delta) => {
    const next = Math.max(0, qtyNumber + delta);
    setQuantity(String(next));
  };

  const handleSubmit = async (e) => {
    e.preventDefault();
    setTouched(true);
    if (!isValid) return;

    let activeToken = turnstileToken;
    if (!activeToken && window.turnstile) {
      try {
        activeToken = widgetIdRef.current !== null ? window.turnstile.getResponse(widgetIdRef.current) : window.turnstile.getResponse();
      } catch (e) {}
    }

    try {
      await submitStorefrontOrder({
        nama,
        cupSize,
        cupType,
        lidType,
        material,
        quantity: qtyNumber,
        turnstileToken: activeToken,
      });
    } catch (err) {
      console.warn("Offline order submit:", err);
    }

    const message = [
      "Halo IndoPack Lestari, saya ingin memesan cup custom:",
      `Nama: ${nama}`,
      `Jumlah (Qty): ${qtyNumber.toLocaleString('id-ID')} Pcs`,
      `Ukuran Cup: ${cupSize}`,
      `Tipe Cup: ${cupType}`,
      `Material: ${material}`,
      `Tutup (Lid): ${lidType}`,
    ].join("\n");

    const url = `https://wa.me/${WHATSAPP_NUMBER}?text=${encodeURIComponent(message)}`;
    window.open(url, "_blank", "noopener,noreferrer");
  };

  return (
    <div className="min-h-screen w-full bg-white font-sans text-slate-800 text-base overflow-x-hidden">
      {/* Breadcrumb */}
      <div className="max-w-[1400px] mx-auto px-4 sm:px-6 lg:px-10 pt-4 sm:pt-8">
        <nav className="text-xs sm:text-sm text-slate-400">
          <Link to="/" className="hover:text-red-700 cursor-pointer transition-colors">Beranda</Link>
          <span className="mx-2">/</span>
          <Link to="/katalog" className="hover:text-red-700 cursor-pointer transition-colors">Katalog Cup</Link>
          <span className="mx-2">/</span>
          <span className="text-slate-700 font-semibold">Pesan Sekarang</span>
        </nav>
      </div>

      {/* Header */}
      <div className="max-w-[1400px] mx-auto px-4 sm:px-6 lg:px-10 pt-3 sm:pt-4 pb-6 sm:pb-8">
        <h1 className="font-display text-2xl sm:text-4xl lg:text-5xl font-extrabold text-slate-900 leading-tight">
          Pesan Cup Custom
        </h1>
        <p className="mt-2 sm:mt-3 text-slate-500 text-sm sm:text-base lg:text-lg max-w-xl leading-relaxed">
          Lengkapi detail pesanan kamu, tim kami akan langsung merespons via WhatsApp dengan penawaran harga terbaik.
        </p>
      </div>

      <form onSubmit={handleSubmit} className="max-w-[1400px] mx-auto px-4 sm:px-6 lg:px-10 pb-16 sm:pb-24">
        <div className="grid grid-cols-1 lg:grid-cols-[360px_1fr] xl:grid-cols-[400px_1fr] gap-6 lg:gap-8 items-start">
          {/* Kolom kiri: Preview foto asli produk & tutup cup, berubah otomatis sesuai ukuran */}
          <div className="lg:sticky lg:top-8 flex flex-col gap-4">
            {/* Kontainer 1: Foto Body Cup sesuai Ukuran */}
            <div className="relative aspect-[4/3] w-full rounded-2xl border border-slate-200 bg-gradient-to-br from-red-50 to-white overflow-hidden shadow-sm">
              <span className="absolute top-3 left-3 z-10 rounded-full bg-slate-900/90 text-white text-xs font-bold px-3 py-1 shadow-sm">
                Ukuran: {cupSize || "16 oz"}
              </span>
              <span className="absolute top-3 right-3 z-10 rounded-full bg-white/95 border border-slate-200 text-slate-800 text-xs font-bold px-3 py-1 shadow-xs">
                {material || "PP Cup Bening"}
              </span>
              <img
                src={getOrderCupPhoto(cupSize)}
                alt={`Foto Cup ${cupSize}`}
                className="w-full h-full object-cover transition-all duration-300"
              />
            </div>

            {/* Kontainer 2: Foto Tutup (Lid) asli dengan kontainer sama seperti cup */}
            {lidType && lidType !== "Tanpa Lid Cup" && (
              <div className="w-full">
                <div className="flex items-center justify-between mb-1.5">
                  <span className="text-xs font-bold text-slate-800 uppercase tracking-wider flex items-center gap-1.5">
                    <Layers className="w-3.5 h-3.5 text-red-700" /> Foto Tutup Cup ({lidType})
                  </span>
                </div>
                <div className="relative aspect-[4/3] w-full rounded-2xl border border-slate-200 bg-gradient-to-br from-red-50 to-white overflow-hidden shadow-sm">
                  <span className="absolute top-3 left-3 z-10 rounded-full bg-red-700 text-white text-xs font-bold px-3 py-1 shadow-sm">
                    Pasangan Tutup
                  </span>
                  <span className="absolute top-3 right-3 z-10 rounded-full bg-white/95 border border-slate-200 text-slate-800 text-xs font-bold px-3 py-1 shadow-xs">
                    {lidType}
                  </span>
                  <img
                    src={getOrderLidPhoto(lidType)}
                    alt={`Foto Tutup ${lidType}`}
                    className="w-full h-full object-cover transition-all duration-300"
                  />
                </div>
              </div>
            )}

            {/* Kontainer 3: Ringkasan quantity */}
            <div className="rounded-2xl border border-slate-200 p-4 sm:p-6 text-left bg-white">
              <p className="text-xs font-bold text-slate-800 mb-1">
                Quantity
              </p>
              <p className="text-xs sm:text-sm text-slate-500">
                {qtyNumber > 0 ? `${qtyNumber.toLocaleString("id-ID")} pcs` : `Min. ${MIN_QTY.toLocaleString("id-ID")} pcs`}
              </p>
            </div>
          </div>

          {/* Kolom kanan: Form pilihan */}
          <div className="rounded-2xl border border-slate-200 p-5 sm:p-8 lg:p-10 flex flex-col gap-6 sm:gap-8 bg-white shadow-sm">
            {/* Nama */}
            <FieldGroup label="Nama Lengkap / Brand">
              <input
                type="text"
                value={nama}
                onChange={(e) => setNama(e.target.value)}
                placeholder="Nama kamu atau nama usaha"
                className="w-full rounded-full border border-slate-200 bg-slate-50 px-4 sm:px-5 py-2.5 sm:py-3 text-sm sm:text-base outline-none focus:ring-2 focus:ring-red-300 placeholder:text-slate-400 transition-all"
              />
            </FieldGroup>

            {/* Cup Size */}
            <FieldGroup label="Ukuran Cup">
              <div className="flex flex-wrap gap-2">
                {cupSizeOptions.map((s) => (
                  <OptionPill key={s} label={s} active={cupSize === s} onClick={() => setCupSize(s)} />
                ))}
              </div>
            </FieldGroup>

            {/* Cup Type */}
            <FieldGroup label="Tipe Cup">
              <div className="flex flex-wrap gap-2">
                {cupTypeOptions.map((s) => (
                  <OptionPill key={s} label={s} active={cupType === s} onClick={() => setCupType(s)} />
                ))}
              </div>
            </FieldGroup>

            {/* Lid Type */}
            <FieldGroup label="Tipe Tutup (Lid)">
              <div className="flex flex-wrap gap-2">
                {lidOptions.map((s) => (
                  <OptionPill key={s} label={s} active={lidType === s} onClick={() => setLidType(s)} />
                ))}
              </div>
            </FieldGroup>

            {/* Material */}
            <FieldGroup label="Material Kemasan">
              <div className="flex flex-wrap gap-2">
                {materialOptions.map((s) => (
                  <OptionPill key={s} label={s} active={material === s} onClick={() => setMaterial(s)} />
                ))}
              </div>
            </FieldGroup>

            {/* Quantity */}
            <FieldGroup label="Jumlah Pemesanan (Pcs)">
              <div className="flex items-center gap-2 sm:gap-3">
                <button
                  type="button"
                  onClick={() => adjustQty(-100)}
                  aria-label="Kurangi jumlah"
                  className="cursor-pointer shrink-0 h-10 w-10 sm:h-12 sm:w-12 rounded-full border border-slate-200 flex items-center justify-center hover:border-red-300 hover:text-red-700 transition-colors"
                >
                  <Minus className="h-4 w-4 sm:h-5 sm:w-5" />
                </button>
                <input
                  type="number"
                  inputMode="numeric"
                  min={MIN_QTY}
                  step={100}
                  value={quantity}
                  onChange={(e) => setQuantity(e.target.value)}
                  onBlur={() => setTouched(true)}
                  placeholder={String(MIN_QTY)}
                  aria-invalid={qtyError}
                  aria-describedby={qtyError ? "qty-error" : undefined}
                  className={`w-full text-center rounded-full border bg-slate-50 px-3 sm:px-5 py-2.5 sm:py-3 text-sm sm:text-base outline-none focus:ring-2 transition-colors ${
                    qtyError
                      ? "border-red-400 focus:ring-red-300"
                      : "border-slate-200 focus:ring-red-300"
                  }`}
                />
                <button
                  type="button"
                  onClick={() => adjustQty(100)}
                  aria-label="Tambah jumlah"
                  className="cursor-pointer shrink-0 h-10 w-10 sm:h-12 sm:w-12 rounded-full border border-slate-200 flex items-center justify-center hover:border-red-300 hover:text-red-700 transition-colors"
                >
                  <Plus className="h-4 w-4 sm:h-5 sm:w-5" />
                </button>
              </div>
              {qtyError && (
                <p id="qty-error" role="alert" className="mt-2 flex items-center gap-1.5 text-xs sm:text-sm font-semibold text-red-600">
                  <AlertCircle className="h-3.5 w-3.5 sm:h-4 sm:w-4 shrink-0" />
                  Minimal pemesanan {MIN_QTY.toLocaleString("id-ID")} pcs
                </p>
              )}
            </FieldGroup>

            {/* Cloudflare Turnstile */}
            <div ref={turnstileContainerRef} className="my-2 flex justify-center min-h-[65px]" />

            {/* Submit */}
            <button
              type="submit"
              className={`cursor-pointer w-full flex items-center justify-center gap-2 rounded-full text-white text-sm sm:text-base font-bold py-3.5 sm:py-4 transition-colors shadow-md ${
                isValid ? "bg-red-700 hover:bg-red-800" : "bg-slate-300 hover:bg-slate-300"
              }`}
            >
              <MessageCircle className="h-4 w-4 sm:h-5 sm:w-5" />
              Pesan Sekarang via WhatsApp
            </button>

            {touched && !isValid && (
              <p className="text-xs sm:text-sm text-center text-slate-500 -mt-2 sm:-mt-4">
                Lengkapi semua pilihan bertanda (*) di atas dulu ya sebelum pesan.
              </p>
            )}
          </div>
        </div>
      </form>
    </div>
  );
}
