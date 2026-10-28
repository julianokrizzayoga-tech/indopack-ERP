import { Link } from "react-router-dom";
import { MessageCircle, Mail, MapPin, Phone, ArrowLeft } from "lucide-react";

// Nomor WhatsApp resmi CS IndoPack Lestari
const WHATSAPP_NUMBER = "6285228107178"; // format 62xxxxxxxxxx, tanpa spasi/strip
const CONTACT_EMAIL = "cs@indopacklestari.co.id";
const CONTACT_PHONE = "0852-2810-7178";
const CONTACT_ADDRESS = "Jl. Industri Raya No. 45, Cakung, Jakarta Timur, DKI Jakarta 13910";
const MAPS_QUERY = "IndoPack Lestari, Jakarta";

export default function KontakUI() {
  return (
    <div className="min-h-screen w-full bg-white font-sans text-slate-800 text-base overflow-x-hidden">
      {/* Top bar sederhana */}
      <header className="sticky top-0 z-20 bg-white/95 backdrop-blur border-b border-slate-100">
        <div className="max-w-[1400px] mx-auto px-4 sm:px-6 lg:px-10 h-16 sm:h-20 flex items-center">
          <Link
            to="/"
            className="flex items-center gap-2 text-xs sm:text-sm font-semibold text-slate-600 hover:text-red-700 transition-colors"
          >
            <ArrowLeft className="h-4 w-4" /> Kembali ke Beranda
          </Link>
        </div>
      </header>

      {/* Kontak */}
      <section className="max-w-[1400px] mx-auto px-4 sm:px-6 lg:px-10 py-10 sm:py-16">
        <div className="flex items-center gap-3 mb-2 sm:mb-3">
          <span className="text-xs font-bold tracking-[0.2em] text-red-700 uppercase shrink-0">Kontak & Lokasi</span>
          <span className="flex-1 border-t border-dashed border-red-200" />
        </div>
        <h1 className="font-display font-bold text-2xl sm:text-4xl lg:text-5xl text-slate-900 mb-3 sm:mb-4">Hubungi Kami</h1>
        <p className="text-slate-500 text-sm sm:text-base lg:text-lg max-w-xl mb-8 sm:mb-12 leading-relaxed">
          Konsultasi gratis untuk desain, ukuran, dan estimasi harga cup custom kamu. Tim kami siap bantu lewat WhatsApp atau email.
        </p>

        <div className="grid lg:grid-cols-[420px_1fr] gap-6 sm:gap-8 items-stretch">
          {/* Kartu info alamat */}
          <div className="rounded-2xl sm:rounded-3xl border border-slate-200 p-5 sm:p-8 flex flex-col gap-6 bg-white">
            <div>
              <h2 className="font-display font-bold text-xl text-slate-900 mb-1">Alamat Kami</h2>
              <p className="text-slate-500 leading-relaxed">{CONTACT_ADDRESS}</p>
            </div>

            <div className="border-t border-dashed border-slate-200 pt-6 flex flex-col gap-4">
              <div className="flex items-start gap-3">
                <div className="h-10 w-10 shrink-0 rounded-xl bg-red-50 flex items-center justify-center">
                  <Mail className="h-5 w-5 text-red-700" />
                </div>
                <div>
                  <p className="text-xs font-bold uppercase tracking-wider text-slate-400">Email</p>
                  <p className="font-semibold text-slate-800">{CONTACT_EMAIL}</p>
                </div>
              </div>
              <div className="flex items-start gap-3">
                <div className="h-10 w-10 shrink-0 rounded-xl bg-red-50 flex items-center justify-center">
                  <Phone className="h-5 w-5 text-red-700" />
                </div>
                <div>
                  <p className="text-xs font-bold uppercase tracking-wider text-slate-400">Telepon / WhatsApp</p>
                  <p className="font-semibold text-slate-800">{CONTACT_PHONE}</p>
                </div>
              </div>
            </div>

            <div className="flex flex-col gap-3 mt-2">
              <a
                href={`https://wa.me/${WHATSAPP_NUMBER}?text=${encodeURIComponent("Halo IndoPack Lestari, saya mau konsultasi pemesanan cup custom")}`}
                target="_blank"
                rel="noopener noreferrer"
                className="w-full flex items-center justify-center gap-2 rounded-full bg-red-700 hover:bg-red-800 text-white text-base font-semibold py-3.5 transition-colors"
              >
                <MessageCircle className="h-5 w-5" />
                Chat Sekarang via WhatsApp
              </a>
              
              <a
                href={`mailto:${CONTACT_EMAIL}`}
                className="w-full flex items-center justify-center gap-2 rounded-full border-2 border-slate-300 hover:border-red-300 hover:text-red-700 text-slate-700 text-base font-semibold py-3.5 transition-colors"
              >
                <Mail className="h-5 w-5" />
                Email Kami
              </a>
            </div>
          </div>

          {/* Peta lokasi */}
          <div className="relative rounded-3xl overflow-hidden border border-slate-200 min-h-[380px] lg:min-h-0">
            <iframe
              title="Lokasi IndoPack Lestari"
              src={`https://maps.google.com/maps?q=${encodeURIComponent(MAPS_QUERY)}&output=embed`}
              className="absolute inset-0 w-full h-full"
              style={{ border: 0 }}
              loading="lazy"
              referrerPolicy="no-referrer-when-downgrade"
            />
            <div className="absolute top-4 left-4 right-4 sm:right-auto sm:max-w-xs bg-white rounded-2xl shadow-lg p-4 flex items-start gap-3">
              <div className="h-9 w-9 shrink-0 rounded-full bg-red-700 flex items-center justify-center">
                <MapPin className="h-5 w-5 text-white" />
              </div>
              <div>
                <p className="font-display font-bold text-sm text-slate-900">IndoPack Lestari</p>
                <p className="text-xs text-slate-500 mt-0.5">{CONTACT_ADDRESS}</p>
              </div>
            </div>
          </div>
        </div>
      </section>

      {/* Footer ringkas */}
      <footer className="bg-slate-950 text-slate-300 mt-24">
        <div className="max-w-[1400px] mx-auto px-6 lg:px-10 py-12 text-center text-sm text-slate-500">
          © 2026 IndoPack Lestari. Trusted Packaging &amp; Cup Partner.
        </div>
      </footer>
    </div>
  );
}
