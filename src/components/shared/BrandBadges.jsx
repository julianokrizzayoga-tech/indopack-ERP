/**
 * BrandBadges
 * Authentic Bank and Courier (Ekspedisi) logo frames for PT IndoPack Lestari ERP
 * Standard: 40×40px white background frame, 10px corner radius, 1px #E5E7EB hairline border.
 */

export const OFFICIAL_BANKS = [];

export const OFFICIAL_EKSPEDISI = [
  // B2B Cargo
  { id: "jne_jtr", name: "JNE Trucking (JTR)", category: "Kargo B2B", divisor: 4000, tag: "Ekonomis" },
  { id: "jnt_cargo", name: "J&T Cargo", category: "Kargo B2B", divisor: 4000, tag: "Populer" },
  { id: "indah_cargo", name: "Indah Logistik Cargo", category: "Kargo B2B", divisor: 4000, tag: "Luar Pulau" },
  { id: "sentral_cargo", name: "Sentral Cargo", category: "Kargo B2B", divisor: 4000, tag: "Cepat" },
  { id: "dakota_cargo", name: "Dakota Cargo", category: "Kargo B2B", divisor: 4000, tag: "Kargo Jawa" },

  // Instan / Armada Pabrik
  { id: "internal", name: "Kurir Internal / Armada Pabrik", category: "Armada Sendiri", divisor: 0, tag: "Jabodetabek" },
  { id: "lalamove", name: "Lalamove", category: "Armada Instan", divisor: 0, tag: "Pickup / Van" },
  { id: "deliveree", name: "Deliveree", category: "Armada Instan", divisor: 0, tag: "Engkel / CDD" },
  { id: "gobox", name: "GoBox", category: "Armada Instan", divisor: 0, tag: "Truk Bak" },

  // Reguler
  { id: "jnt_express", name: "J&T Express", category: "Reguler", divisor: 6000, tag: "Sampel" },
  { id: "sicepat", name: "SiCepat Cargo", category: "Reguler", divisor: 6000, tag: "Sampel" },
  { id: "paxel", name: "Paxel", category: "Reguler", divisor: 6000, tag: "Same Day" },
  { id: "anteraja", name: "AnterAja", category: "Reguler", divisor: 6000, tag: "Reguler" },
];

export function BankLogoBadge({ bank = "", size = 40, className = "" }) {
  const pxSize = typeof size === "number" ? size : size === "sm" ? 28 : size === "lg" ? 48 : 40;
  const norm = String(bank || "").toLowerCase();

  let content = null;
  if (norm.includes("bca")) {
    content = (
      <svg viewBox="0 0 40 40" className="w-full h-full p-0.5" fill="none" aria-label="BCA">
        <rect width="40" height="40" rx="8" fill="#0060AF" />
        <path d="M8 14C13 10 27 10 32 14" stroke="#FFFFFF" strokeOpacity="0.28" strokeWidth="1.5" strokeLinecap="round" />
        <text x="20" y="25" textAnchor="middle" fill="#FFFFFF" fontSize="13" fontWeight="900" fontFamily="sans-serif" letterSpacing="-0.4">
          BCA
        </text>
      </svg>
    );
  } else if (norm.includes("mandiri")) {
    content = (
      <svg viewBox="0 0 40 40" className="w-full h-full p-0.5" fill="none" aria-label="Mandiri">
        <rect width="40" height="40" rx="8" fill="#003D79" />
        <path d="M9 28C15 28 21 25 25 20C27 17.5 29 16 32 15.5" stroke="#FFB700" strokeWidth="3.2" strokeLinecap="round" />
        <text x="20" y="15.5" textAnchor="middle" fill="#FFFFFF" fontSize="8" fontWeight="800" fontFamily="sans-serif">
          mandiri
        </text>
      </svg>
    );
  } else if (norm.includes("bni")) {
    content = (
      <svg viewBox="0 0 40 40" className="w-full h-full p-0.5" fill="none" aria-label="BNI">
        <rect width="40" height="40" rx="8" fill="#005E6A" />
        <text x="17" y="25" textAnchor="middle" fill="#FFFFFF" fontSize="12.5" fontWeight="900" fontFamily="sans-serif">
          BNI
        </text>
        <path d="M29 14L33 19L29 24Z" fill="#F15A23" />
      </svg>
    );
  } else if (norm.includes("bri")) {
    content = (
      <svg viewBox="0 0 40 40" className="w-full h-full p-0.5" fill="none" aria-label="BRI">
        <rect width="40" height="40" rx="8" fill="#00529C" />
        <rect x="6" y="7" width="28" height="3.5" rx="1.5" fill="#F58220" />
        <text x="20" y="26.5" textAnchor="middle" fill="#FFFFFF" fontSize="12.5" fontWeight="900" fontFamily="sans-serif">
          BRI
        </text>
      </svg>
    );
  } else if (norm.includes("qris")) {
    content = (
      <svg viewBox="0 0 40 40" className="w-full h-full p-0.5" fill="none" aria-label="QRIS">
        <rect width="40" height="40" rx="8" fill="#ED1C24" />
        <rect x="7" y="7" width="8" height="8" rx="1.5" stroke="#FFFFFF" strokeWidth="2" />
        <rect x="25" y="7" width="8" height="8" rx="1.5" stroke="#FFFFFF" strokeWidth="2" />
        <text x="20" y="29" textAnchor="middle" fill="#FFFFFF" fontSize="9.5" fontWeight="900" fontFamily="sans-serif">
          QRIS
        </text>
      </svg>
    );
  } else if (norm.includes("gopay") || norm.includes("gojek")) {
    content = (
      <svg viewBox="0 0 40 40" className="w-full h-full p-0.5" fill="none" aria-label="GoPay">
        <rect width="40" height="40" rx="8" fill="#00AED6" />
        <circle cx="20" cy="14" r="4.5" stroke="#FFFFFF" strokeWidth="2.4" />
        <text x="20" y="30" textAnchor="middle" fill="#FFFFFF" fontSize="8.5" fontWeight="900" fontFamily="sans-serif">
          gopay
        </text>
      </svg>
    );
  } else if (norm.includes("ovo")) {
    content = (
      <svg viewBox="0 0 40 40" className="w-full h-full p-0.5" fill="none" aria-label="OVO">
        <rect width="40" height="40" rx="8" fill="#4C3494" />
        <circle cx="20" cy="20" r="9.5" stroke="#FFFFFF" strokeWidth="2.2" />
        <text x="20" y="23.5" textAnchor="middle" fill="#FFFFFF" fontSize="9.5" fontWeight="900" fontFamily="sans-serif">
          OVO
        </text>
      </svg>
    );
  } else if (norm.includes("dana")) {
    content = (
      <svg viewBox="0 0 40 40" className="w-full h-full p-0.5" fill="none" aria-label="DANA">
        <rect width="40" height="40" rx="8" fill="#118EEA" />
        <path d="M10 15C16 12 24 12 30 15V21C24 24 16 24 10 21V15Z" fill="#FFFFFF" fillOpacity="0.22" />
        <text x="20" y="24" textAnchor="middle" fill="#FFFFFF" fontSize="9.5" fontWeight="900" fontFamily="sans-serif">
          DANA
        </text>
      </svg>
    );
  } else if (norm.includes("shopee") || norm.includes("spay")) {
    content = (
      <svg viewBox="0 0 40 40" className="w-full h-full p-0.5" fill="none" aria-label="ShopeePay">
        <rect width="40" height="40" rx="8" fill="#EE4D2D" />
        <path d="M15 13C15 10.5 17 9 20 9C23 9 25 10.5 25 13" stroke="#FFFFFF" strokeWidth="2" strokeLinecap="round" />
        <text x="20" y="27" textAnchor="middle" fill="#FFFFFF" fontSize="9.5" fontWeight="900" fontFamily="sans-serif">
          SPay
        </text>
      </svg>
    );
  } else if (norm.includes("kas") || norm.includes("tunai") || norm.includes("wallet") || norm.includes("dompet")) {
    content = (
      <svg viewBox="0 0 40 40" className="w-full h-full p-0.5" fill="none" aria-label="Kas Tunai">
        <rect width="40" height="40" rx="8" fill="#0D8A4E" />
        <path d="M10 14C10 12.9 10.9 12 12 12H28C29.1 12 30 12.9 30 14V26C30 27.1 29.1 28 28 28H12C10.9 28 10 27.1 10 26V14Z" stroke="#FFFFFF" strokeWidth="2" strokeLinejoin="round" />
        <path d="M23 18H30V22H23C21.9 22 21 21.1 21 20C21 18.9 21.9 18 23 18Z" fill="#FFFFFF" />
        <circle cx="23.5" cy="20" r="1" fill="#0D8A4E" />
      </svg>
    );
  } else {
    // Badge rekening generik (zero Landmark icon)
    const tag = String(bank || "REK").trim().replace(/[^a-zA-Z0-9]/g, "").slice(0, 4).toUpperCase() || "REK";
    content = (
      <svg viewBox="0 0 40 40" className="w-full h-full p-0.5" fill="none" aria-label={bank || "Rekening"}>
        <rect width="40" height="40" rx="8" fill="#1F2937" />
        <rect x="8" y="11" width="24" height="4" rx="1.5" fill="#9CA3AF" fillOpacity="0.45" />
        <text x="20" y="27" textAnchor="middle" fill="#FFFFFF" fontSize="9.5" fontWeight="800" fontFamily="sans-serif">
          {tag}
        </text>
      </svg>
    );
  }

  return (
    <div
      title={bank}
      style={{ width: pxSize, height: pxSize }}
      className={`brand-logo-frame rounded-[10px] bg-white border border-[#E5E7EB] p-0.5 flex items-center justify-center shrink-0 shadow-xs ${className}`}
    >
      {content}
    </div>
  );
}

export function EkspedisiLogoBadge({ ekspedisi = "", size = 40, className = "" }) {
  const norm = String(ekspedisi || "").toLowerCase();

  let content = null;
  if (norm.includes("jne") || norm.includes("jtr")) {
    content = (
      <div className="w-full h-full bg-[#002D62] rounded-[8px] flex flex-col items-center justify-center text-white">
        <span className="text-[10px] font-bold tracking-tighter text-[#E31E24]">JNE</span>
        <span className="text-[7px] font-bold tracking-widest text-white -mt-1">JTR</span>
      </div>
    );
  } else if (norm.includes("j&t") || norm.includes("jnt")) {
    content = (
      <div className="w-full h-full bg-[#E31E24] rounded-[8px] flex items-center justify-center text-white font-bold text-[10px] tracking-tight">
        J&amp;T
      </div>
    );
  } else if (norm.includes("indah")) {
    content = (
      <div className="w-full h-full bg-[#FF8200] rounded-[8px] flex items-center justify-center text-white font-bold text-[9px] tracking-tight">
        INDAH
      </div>
    );
  } else if (norm.includes("sentral")) {
    content = (
      <div className="w-full h-full bg-[#0082CA] rounded-[8px] flex items-center justify-center text-white font-bold text-[8px] tracking-tight">
        SENTRAL
      </div>
    );
  } else if (norm.includes("lalamove")) {
    content = (
      <div className="w-full h-full bg-[#FF6600] rounded-[8px] flex items-center justify-center text-white font-bold text-[8px] tracking-tight">
        LALA
      </div>
    );
  } else if (norm.includes("deliveree")) {
    content = (
      <div className="w-full h-full bg-[#00B050] rounded-[8px] flex items-center justify-center text-white font-bold text-[7.5px] tracking-tight">
        DELIV
      </div>
    );
  } else if (norm.includes("gobox")) {
    content = (
      <div className="w-full h-full bg-[#0081A0] rounded-[8px] flex items-center justify-center text-white font-bold text-[8px] tracking-tight">
        GOBOX
      </div>
    );
  } else if (norm.includes("sicepat")) {
    content = (
      <div className="w-full h-full bg-[#D42228] rounded-[8px] flex items-center justify-center text-white font-bold text-[8px] tracking-tight">
        SICEPAT
      </div>
    );
  } else if (norm.includes("internal") || norm.includes("armada") || norm.includes("pabrik")) {
    content = (
      <div className="w-full h-full bg-[#8E0E24] rounded-[8px] flex flex-col items-center justify-center text-white">
        <svg viewBox="0 0 24 24" className="w-4 h-4" fill="none" stroke="currentColor" strokeWidth="2">
          <path d="M1 3h15v13H1zM16 8h4l3 3v5h-7V8z" />
          <circle cx="5.5" cy="18.5" r="2.5" />
          <circle cx="18.5" cy="18.5" r="2.5" />
        </svg>
      </div>
    );
  } else {
    content = (
      <div className="w-full h-full bg-[#F3F4F6] rounded-[8px] flex items-center justify-center text-[9px] font-extrabold text-[#4B5563] uppercase">
        {ekspedisi.slice(0, 3) || "EXP"}
      </div>
    );
  }

  return (
    <div
      title={ekspedisi}
      style={{ width: size, height: size }}
      className={`brand-logo-frame rounded-[10px] bg-white border border-[#E5E7EB] p-0.5 flex items-center justify-center shrink-0 shadow-xs ${className}`}
    >
      {content}
    </div>
  );
}
