import logoBulat from "../../assets/logo_bulat.jpg";

/**
 * BrandLogo
 * Full-bleed official circular mark for PT IndoPack Lestari
 * Specification: full-bleed 36×36px round mark without outer square border
 */
export function BrandLogo({ size = 36, showText = false }) {
  return (
    <div className="inline-flex items-center gap-2.5 shrink-0 select-none">
      <img
        src="/logo-indopack.png"
        onError={(e) => {
          // Fallback to local asset
          e.currentTarget.onerror = null;
          e.currentTarget.src = logoBulat;
        }}
        alt="PT IndoPack Lestari"
        width={size}
        height={size}
        style={{ width: size, height: size }}
        className="rounded-full object-cover shrink-0 shadow-xs"
      />
      {showText && (
        <div className="leading-tight">
          <div className="text-[13px] font-extrabold text-[#111827] tracking-tight whitespace-nowrap">
            PT IndoPack Lestari
          </div>
          <div className="text-[10.5px] font-semibold text-[#6B7280] whitespace-nowrap">
            ERP Pabrik &amp; Kemasan
          </div>
        </div>
      )}
    </div>
  );
}

function computeInitials(nameOrEmail = "", fallback = "ST") {
  const raw = String(nameOrEmail || "").trim();
  if (!raw) return fallback;
  const base = raw.includes("@") ? raw.split("@")[0] : raw;
  const parts = base
    .replace(/[._-]+/g, " ")
    .trim()
    .split(/\s+/)
    .filter(Boolean);
  if (parts.length >= 2) return `${parts[0][0]}${parts[1][0]}`.toUpperCase();
  return base.slice(0, 2).toUpperCase() || fallback;
}

/**
 * UserInitialsAvatar
 * Menampilkan inisial & nama asli user yang sedang login (tanpa fallback dummy hardcoded).
 */
export function UserInitialsAvatar({ name = "", email = "", role = "Owner", className = "" }) {
  const displayName = String(name || "").trim() || (email ? String(email).split("@")[0] : String(role || "Staf"));
  const initials = computeInitials(name || email, String(role || "ST").slice(0, 2).toUpperCase());
  const title = `${displayName} (${role}) — Klik untuk edit profil`;

  return (
    <div
      title={title}
      className={`w-8 h-8 sm:w-9 sm:h-9 rounded-full bg-[#8E0E24] text-white text-[12px] font-bold flex items-center justify-center shrink-0 tracking-wide select-none shadow-xs border border-[#760B1E] ${className}`}
    >
      {initials}
    </div>
  );
}
