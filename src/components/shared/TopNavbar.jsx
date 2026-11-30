import { useEffect, useState, useRef } from "react";
import { Search, LogOut, Bell, CheckCheck, AlertTriangle, Info, Sparkles, ChevronDown, Sun, Moon } from "lucide-react";
import { BrandLogo, UserInitialsAvatar } from "./BrandLogo";
import SlideOverDrawer from "./SlideOverDrawer";
import { fetchStoreApi } from "../../utils/api";

export const NAV_MENUS = [
  { id: "ringkasan", label: "Overview", path: "/admin" },
  { id: "penjualan", label: "Penjualan", path: "/penjualan" },
  { id: "produksi", label: "Produksi", path: "/produksi" },
  { id: "gudang", label: "Gudang & PO", path: "/gudang" },
  { id: "surat_jalan", label: "Surat Jalan", path: "/surat-jalan" },
  { id: "keuangan", label: "Cashflow", path: "/cashflow" },
  { id: "pelanggan_laporan", label: "Laporan", path: "/laporan" },
];

export const LAINNYA_GROUPS = [
  {
    group: "Relasi & Penjualan",
    items: [
      { id: "customer", path: "/customer", label: "Master & Profil Customer" },
      { id: "supplier", path: "/supplier", label: "Master & Profil Supplier" },
      { id: "prospek", path: "/prospek", label: "CRM Prospek & Surat Marketing" },
      { id: "piutang", path: "/piutang", label: "Tagihan & Umur Piutang" },
      { id: "tindak-lanjut", path: "/tindak-lanjut", label: "Tindak Lanjut & Antrean Tagih" },
    ],
  },
  {
    group: "Produksi & Gudang",
    items: [
      { id: "bom-hpp", path: "/bom-hpp", label: "Master BOM & Kalkulator HPP" },
      { id: "opname", path: "/opname", label: "Stok Opname Fisik", operatorAllowed: true },
      { id: "sisa-sablon", path: "/sisa-sablon", label: "Rekap Sisa Sablon", operatorAllowed: true },
    ],
  },
  {
    group: "Keuangan & Pembukuan",
    items: [
      { id: "rekening", path: "/rekening", label: "Rekening Bank Resmi" },
      { id: "gaji", path: "/gaji", label: "Gaji Karyawan" },
      { id: "tutup-buku", path: "/tutup-buku", label: "Jurnal & Tutup Buku", ownerOnly: true },
    ],
  },
  {
    group: "Sistem & Pengaturan",
    items: [
      { id: "persetujuan", path: "/persetujuan", label: "Persetujuan Owner (ACC)", ownerOnly: true },
      { id: "etalase-mitra", path: "/etalase-mitra", label: "Etalase Web & Logo Mitra" },
      { id: "impor-pembukaan", path: "/impor-pembukaan", label: "Impor Pembukaan Excel", ownerOnly: true },
      { id: "log-aktivitas", path: "/log-aktivitas", label: "Log Aktivitas & Audit Trail" },
      { id: "staf-rbac", path: "/staf-rbac", label: "Staf & Hak Akses RBAC" },
      { id: "profil-wa", path: "/profil-wa", label: "Profil Usaha, Mesin & WA" },
    ],
  },
];

export default function TopNavbar({
  activeTab,
  activeRoute = "",
  onSelectTab,
  onSelectRoute,
  onOpenSearch,
  onOpenAssistant,
  onLogout,
  userEmail = "",
  userRole = "Owner",
  badges = {},
}) {
  const [notifOpen, setNotifOpen] = useState(false);
  const [notifs, setNotifs] = useState([]);
  const [loadingNotif, setLoadingNotif] = useState(false);
  const [lainnyaOpen, setLainnyaOpen] = useState(false);
  const [lainnyaSearch, setLainnyaSearch] = useState("");
  const lainnyaRef = useRef(null);
  const [profileOpen, setProfileOpen] = useState(false);
  const [myProfile, setMyProfile] = useState({ name: "", phone: "", telegramId: "" });
  const [profileForm, setProfileForm] = useState({ name: "", phone: "", telegramId: "" });
  const [profileSaving, setProfileSaving] = useState(false);
  const [profileMsg, setProfileMsg] = useState("");
  const [isDark, setIsDark] = useState(() => {
    try {
      return document.documentElement.classList.contains("dark") || localStorage.getItem("indopack_theme") === "dark";
    } catch {
      return false;
    }
  });

  const handleToggleTheme = () => {
    const next = !isDark;
    setIsDark(next);
    try {
      document.documentElement.classList.toggle("dark", next);
      localStorage.setItem("indopack_theme", next ? "dark" : "light");
    } catch {
      // ignore
    }
  };

  const normRole = String(userRole || "").trim().toLowerCase();
  const isOperator = normRole === "operator";
  const isOwner = normRole === "owner" || normRole === "super admin" || normRole === "superadmin";

  const loadNotifications = async () => {
    setLoadingNotif(true);
    try {
      const res = await fetchStoreApi("/notifications");
      if (res?.success && Array.isArray(res.data)) {
        setNotifs(res.data);
      }
    } catch {
      // silent
    } finally {
      setLoadingNotif(false);
    }
  };

  useEffect(() => {
    loadNotifications();
    fetchStoreApi("/users/me/profile")
      .then((res) => {
        if (res?.success && res.data) {
          const p = {
            name: String(res.data.name || "").trim(),
            phone: String(res.data.phone || "").trim(),
            telegramId: String(res.data.telegramId || "").trim(),
          };
          setMyProfile(p);
          setProfileForm(p);
        }
      })
      .catch(() => {});
    const timer = setInterval(loadNotifications, 60000);
    return () => clearInterval(timer);
  }, []);

  const handleSaveProfile = async (e) => {
    e.preventDefault();
    if (!profileForm.name.trim()) return;
    setProfileSaving(true);
    setProfileMsg("");
    try {
      const res = await fetchStoreApi("/users/me/profile", {
        method: "PUT",
        body: JSON.stringify(profileForm),
      });
      if (res?.success && res.data) {
        const updated = {
          name: String(res.data.name || profileForm.name).trim(),
          phone: String(res.data.phone || "").trim(),
          telegramId: String(res.data.telegramId || "").trim(),
        };
        setMyProfile(updated);
        setProfileForm(updated);
        setProfileMsg("Profil berhasil diperbarui!");
        setTimeout(() => setProfileOpen(false), 700);
      } else {
        setProfileMsg(res?.error || "Gagal memperbarui profil.");
      }
    } finally {
      setProfileSaving(false);
    }
  };

  useEffect(() => {
    const handleKey = (e) => {
      if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === "k") {
        e.preventDefault();
        onOpenSearch?.();
      }
      if (e.key === "Escape") {
        setNotifOpen(false);
        setLainnyaOpen(false);
      }
    };
    const handleClickOutside = (e) => {
      if (lainnyaRef.current && !lainnyaRef.current.contains(e.target)) {
        setLainnyaOpen(false);
      }
    };
    window.addEventListener("keydown", handleKey);
    window.addEventListener("mousedown", handleClickOutside);
    return () => {
      window.removeEventListener("keydown", handleKey);
      window.removeEventListener("mousedown", handleClickOutside);
    };
  }, [onOpenSearch]);

  const unreadCount = notifs.filter((n) => !n.read && !n.isRead).length;

  const handleSelectNav = (menu) => {
    setLainnyaOpen(false);
    setLainnyaSearch("");
    if (onSelectRoute && menu?.path) onSelectRoute(menu.path, menu.id);
    else onSelectTab?.(menu.id);
  };

  const handleMarkRead = async (n) => {
    setNotifs((prev) => prev.map((x) => (x.id === n.id ? { ...x, read: true, isRead: true } : x)));
    if (n.id && !String(n.id).startsWith("live-")) {
      fetchStoreApi(`/notifications/${encodeURIComponent(n.id)}/read`, { method: "PUT", body: JSON.stringify({}) }).catch(() => {});
    }
    const text = `${n.title || ""} ${n.message || ""} ${n.type || ""}`.toLowerCase();
    if (text.includes("stok") || text.includes("sku") || text.includes("bom")) handleSelectNav({ id: "gudang", path: "/gudang" });
    else if (text.includes("invoice") || text.includes("piutang") || text.includes("order")) handleSelectNav({ id: "penjualan", path: "/penjualan" });
    else if (text.includes("kas") || text.includes("bayar") || text.includes("hutang")) handleSelectNav({ id: "keuangan", path: "/cashflow" });
    else if (text.includes("jadwal") || text.includes("rotary")) handleSelectNav({ id: "produksi", path: "/produksi" });
    setNotifOpen(false);
  };

  const handleMarkAllRead = async () => {
    setNotifs((prev) => prev.map((x) => ({ ...x, read: true, isRead: true })));
    await fetchStoreApi("/notifications/read-all", { method: "PUT", body: JSON.stringify({}) }).catch(() => {});
  };

  const visibleMenus = isOperator
    ? NAV_MENUS.filter((m) => m.id === "produksi" || m.id === "gudang" || m.id === "surat_jalan")
    : NAV_MENUS;

  const visibleLainnyaGroups = LAINNYA_GROUPS.map((g) => ({
    ...g,
    items: g.items.filter((item) => {
      if (isOperator) return Boolean(item.operatorAllowed);
      return !item.ownerOnly || isOwner;
    }),
  })).filter((g) => g.items.length > 0);

  const qLainnya = lainnyaSearch.trim().toLowerCase();
  const filteredLainnyaGroups = qLainnya
    ? visibleLainnyaGroups
        .map((g) => ({
          ...g,
          items: g.items.filter(
            (item) => item.label.toLowerCase().includes(qLainnya) || g.group.toLowerCase().includes(qLainnya)
          ),
        }))
        .filter((g) => g.items.length > 0)
    : visibleLainnyaGroups;

  const totalLainnyaBadge = visibleLainnyaGroups
    .flatMap((g) => g.items)
    .reduce((sum, item) => sum + Number(badges?.[item.path] || 0), 0);

  const normalizedRoute = String(activeRoute || "").replace(/\/+$/, "") || "/admin";
  const activeLainnyaItem = visibleLainnyaGroups
    .flatMap((g) => g.items)
    .find((item) => item.path === normalizedRoute);
  const isLainnyaActive = Boolean(activeLainnyaItem) || ["pengaturan", "bom_hpp", "persetujuan", "tindak_lanjut", "sisa_sablon"].includes(activeTab);

  return (
    <header className="sticky top-0 z-40 w-full bg-white dark:bg-[#131722] border-b border-[#E5E7EB] dark:border-white/10">
      <div className="max-w-[1400px] mx-auto w-full px-4 sm:px-6 h-16 flex items-center justify-between gap-2 min-w-0">
        {/* Logo 36x36 full-bleed */}
        <button
          type="button"
          onClick={() => handleSelectNav(visibleMenus[0])}
          className="cursor-pointer shrink-0"
          title="Beranda IndoPack ERP"
        >
          <BrandLogo size={36} />
        </button>

        {/* 1 Baris Navigasi Utuh (7 menu utama + Lainnya App Switcher dropdown di luar overflow) */}
        <nav aria-label="Navigasi Utama ERP" className="flex items-center gap-0.5 min-w-0 py-1">
          <div className="flex items-center gap-0.5 overflow-x-auto no-scrollbar min-w-0">
            {visibleMenus.map((menu) => {
              const active = !activeLainnyaItem && (activeRoute ? menu.path === normalizedRoute || (normalizedRoute === "/login" && menu.path === "/admin") || (normalizedRoute === "/stok" && menu.path === "/gudang") : activeTab === menu.id);
              return (
                <button
                  key={menu.id}
                  type="button"
                  onClick={() => handleSelectNav(menu)}
                  className={`px-2.5 py-1.5 rounded-full text-[12px] font-semibold whitespace-nowrap transition-colors cursor-pointer shrink-0 ${
                    active
                      ? "bg-[#8E0E24] text-white shadow-xs"
                      : "text-[#6B7280] hover:text-[#111827] hover:bg-[#F3F4F6] dark:text-slate-300 dark:hover:text-white dark:hover:bg-[#1E2536]"
                  }`}
                >
                  {menu.label}
                </button>
              );
            })}
          </div>

          {visibleLainnyaGroups.length > 0 && (
            <div ref={lainnyaRef} className="relative shrink-0">
              <button
                type="button"
                aria-haspopup="menu"
                aria-expanded={lainnyaOpen}
                onClick={() => setLainnyaOpen((v) => !v)}
                className={`inline-flex items-center gap-1 px-2.5 py-1.5 rounded-full text-[12px] font-semibold whitespace-nowrap transition-colors cursor-pointer ${
                  isLainnyaActive || lainnyaOpen
                    ? "bg-[#8E0E24] text-white shadow-xs"
                    : "text-[#6B7280] hover:text-[#111827] hover:bg-[#F3F4F6] dark:text-slate-300 dark:hover:text-white dark:hover:bg-[#1E2536]"
                }`}
              >
                <span>{activeLainnyaItem ? activeLainnyaItem.label.split("&")[0].trim() : "Lainnya"}</span>
                {totalLainnyaBadge > 0 && (
                  <span className="ml-0.5 px-1.5 py-0.2 rounded-full text-[10px] font-extrabold bg-amber-400 text-[#111827] leading-tight">
                    {totalLainnyaBadge > 99 ? "99+" : totalLainnyaBadge}
                  </span>
                )}
                <ChevronDown size={13} className={`transition-transform ${lainnyaOpen ? "rotate-180" : ""}`} />
              </button>

              {lainnyaOpen && (
                <div
                  role="menu"
                  className="max-sm:fixed max-sm:inset-x-4 max-sm:top-16 sm:absolute sm:right-0 sm:mt-2 w-[min(560px,calc(100vw-2rem))] max-h-[78vh] overflow-y-auto rounded-2xl bg-white dark:bg-[#131722] border border-[#E5E7EB] dark:border-white/10 shadow-xl p-3 z-50 space-y-3"
                >
                  <div className="relative">
                    <Search size={13} className="absolute left-3 top-1/2 -translate-y-1/2 text-[#9CA3AF] dark:text-slate-400" />
                    <input
                      type="text"
                      value={lainnyaSearch}
                      onChange={(e) => setLainnyaSearch(e.target.value)}
                      placeholder="Cari menu & fitur ERP..."
                      className="w-full pl-8 pr-3 py-1.5 rounded-xl bg-[#F5F6F8] dark:bg-[#0F131D] border border-[#E5E7EB] dark:border-white/10 text-xs text-[#111827] dark:text-slate-100 placeholder-[#6B7280] dark:placeholder-slate-400 focus:outline-none focus:border-[#8E0E24]"
                    />
                  </div>
                  {filteredLainnyaGroups.length === 0 ? (
                    <div className="py-6 text-center text-xs text-[#6B7280] dark:text-slate-400">
                      Menu &ldquo;{lainnyaSearch.trim()}&rdquo; tidak ditemukan.
                    </div>
                  ) : (
                    <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                      {filteredLainnyaGroups.map((grp) => (
                        <div key={grp.group} className="space-y-1">
                          <div className="px-2 pt-1 pb-0.5 text-[10px] font-extrabold uppercase tracking-wider text-[#9CA3AF] dark:text-slate-400">
                            {grp.group}
                          </div>
                          {grp.items.map((item) => {
                            const isCurrent = item.path === normalizedRoute;
                            const count = Number(badges?.[item.path] || 0);
                            return (
                              <button
                                key={item.path}
                                type="button"
                                role="menuitem"
                                onClick={() => handleSelectNav(item)}
                                className={`w-full text-left px-2.5 py-2 rounded-xl text-xs font-semibold flex items-center justify-between gap-2 cursor-pointer transition-colors border-l-2 ${
                                  isCurrent
                                    ? "bg-[#FDF2F4] text-[#8E0E24] border-[#8E0E24] dark:bg-[#8E0E24]/25 dark:text-rose-200 dark:border-[#8E0E24]"
                                    : "border-transparent text-[#111827] hover:bg-[#F3F4F6] focus:bg-[#F3F4F6] hover:border-[#8E0E24]/60 dark:text-slate-100 dark:hover:bg-[#1E2536] dark:focus:bg-[#1E2536] dark:hover:text-white dark:focus:text-white dark:hover:border-[#8E0E24] focus:outline-none"
                                }`}
                              >
                                <span className="truncate">{item.label}</span>
                                <span className="flex items-center gap-1 shrink-0">
                                  {count > 0 && (
                                    <span className="text-[10px] font-extrabold px-1.5 py-0.5 rounded-full bg-[#8E0E24] text-white">
                                      {count}
                                    </span>
                                  )}
                                  {item.ownerOnly && (
                                    <span className="text-[9.5px] font-bold uppercase px-1.5 py-0.5 rounded bg-[#FDF2F4] text-[#8E0E24] dark:bg-[#8E0E24]/30 dark:text-rose-200 dark:border dark:border-[#8E0E24]/50">
                                      Owner
                                    </span>
                                  )}
                                </span>
                              </button>
                            );
                          })}
                        </div>
                      ))}
                    </div>
                  )}
                </div>
              )}
            </div>
          )}
        </nav>

        {/* Action Controls & User Avatar */}
        <div className="flex items-center gap-2 shrink-0 pr-0">
          {/* Compact Search icon on medium viewports */}
          <button
            type="button"
            onClick={onOpenSearch}
            title="Cari dokumen (⌘K)"
            aria-label="Cari dokumen"
            className="inline-flex xl:hidden w-9 h-9 rounded-full bg-[#F3F4F6] hover:bg-[#E5E7EB] border border-[#E5E7EB] text-[#6B7280] dark:bg-[#1A202E] dark:hover:bg-[#1E2536] dark:border-white/10 dark:text-slate-200 items-center justify-center cursor-pointer transition-colors shrink-0"
          >
            <Search size={14} />
          </button>

          {/* Full Search pill on >=1280px */}
          <button
            type="button"
            onClick={onOpenSearch}
            className="relative hidden xl:inline-flex items-center gap-1.5 pl-3 pr-10 py-1.5 rounded-full bg-[#F3F4F6] hover:bg-[#E5E7EB] border border-[#E5E7EB] text-[12px] text-[#6B7280] dark:bg-[#1A202E] dark:hover:bg-[#1E2536] dark:border-white/10 dark:text-slate-200 whitespace-nowrap cursor-pointer transition-colors"
          >
            <Search size={13} className="text-[#6B7280] dark:text-slate-400 shrink-0" />
            <span>Cari...</span>
            <kbd className="absolute right-2 top-1/2 -translate-y-1/2 px-1.5 py-0.5 rounded border border-[#E5E7EB] bg-white text-[10px] font-bold text-[#4B5563] dark:border-white/10 dark:bg-[#0F131D] dark:text-slate-200 leading-none pointer-events-none">
              ⌘K
            </kbd>
          </button>

          {/* Tombol Sakelar Tema Light / Dark Mode */}
          <button
            type="button"
            onClick={handleToggleTheme}
            title={isDark ? "Beralih ke Mode Terang" : "Beralih ke Mode Gelap"}
            aria-label={isDark ? "Mode Terang" : "Mode Gelap"}
            className="inline-flex h-9 w-9 items-center justify-center rounded-full border border-[#E5E7EB] bg-[#F3F4F6] hover:bg-[#E5E7EB] text-[#4B5563] dark:bg-[#1A202E] dark:hover:bg-[#1E2536] dark:border-white/10 dark:text-slate-200 transition-colors cursor-pointer shrink-0"
          >
            {isDark ? <Sun size={15} className="text-[#FBBF24]" /> : <Moon size={15} />}
          </button>

          {/* Tombol Asisten Admin (Khusus Admin / Owner, Hidden 100% untuk Operator) */}
          {!isOperator && (
            <button
              type="button"
              onClick={onOpenAssistant}
              className="inline-flex h-9 items-center gap-1.5 whitespace-nowrap rounded-full border border-[#F5C2C7] bg-[#FDF2F4] px-2.5 font-semibold text-[12px] text-[#8E0E24] hover:bg-[#8E0E24] hover:text-white transition-colors cursor-pointer shadow-xs"
              title="Buka AI Asisten Admin IndoPack (Zona B)"
            >
              <Sparkles className="h-3.5 w-3.5 shrink-0" />
              <span className="hidden md:inline">Asisten Admin</span>
            </button>
          )}

          {/* Notification Bell + Slide-Over Drawer (Stitch #37) */}
          <div className="relative">
            <button
              type="button"
              onClick={() => {
                setNotifOpen(true);
                loadNotifications();
              }}
              title="Notifikasi Sistem"
              aria-label="Notifikasi"
              className="relative w-9 h-9 rounded-full bg-[#F2F4F7] hover:bg-[#E5E7EB] text-[#111827] border border-[#E5E7EB] dark:bg-[#1A202E] dark:hover:bg-[#1E2536] dark:text-slate-100 dark:border-white/10 flex items-center justify-center cursor-pointer transition-colors shrink-0"
            >
              <Bell size={15} />
              {unreadCount > 0 && (
                <span className="absolute -top-1 -right-1 min-w-[18px] h-[18px] px-1 rounded-full bg-[#8E0E24] text-white text-[10px] font-bold flex items-center justify-center tabular-nums">
                  {unreadCount > 99 ? "99+" : unreadCount}
                </span>
              )}
            </button>
          </div>

          <SlideOverDrawer
            open={notifOpen}
            onClose={() => setNotifOpen(false)}
            title="Notifikasi & Peringatan Sistem"
            subtitle={unreadCount > 0 ? `${unreadCount} peringatan aktif membutuhkan perhatian` : "Semua notifikasi telah terbaca"}
            widthClass="max-w-md"
            footer={
              unreadCount > 0 ? (
                <button
                  type="button"
                  onClick={handleMarkAllRead}
                  className="btn-secondary w-full justify-center text-xs"
                >
                  <CheckCheck size={14} /> Tandai Semua Sudah Dibaca
                </button>
              ) : null
            }
          >
            {loadingNotif && notifs.length === 0 ? (
              <div className="py-12 text-center text-xs text-[#6B7280] dark:text-slate-400">Memuat notifikasi dari server...</div>
            ) : notifs.length === 0 ? (
              <div className="py-12 text-center text-xs text-[#6B7280] dark:text-slate-400">Belum ada notifikasi baru.</div>
            ) : (
              <div className="divide-y divide-[#E5E7EB] dark:divide-white/10 -mx-2">
                {notifs.slice(0, 30).map((n, idx) => {
                  const isRead = Boolean(n.read || n.isRead);
                  const isWarn =
                    String(n.severity || n.type || "").toLowerCase().includes("warn") ||
                    String(n.title || "").toLowerCase().includes("kritis");
                  return (
                    <button
                      key={n.id || idx}
                      type="button"
                      onClick={() => handleMarkRead(n)}
                      className={`w-full text-left px-3 py-3.5 rounded-xl hover:bg-[#F5F6F8] dark:hover:bg-[#1E2536] flex items-start gap-3 transition-colors cursor-pointer ${
                        isRead ? "opacity-60" : "bg-[#FDF2F4]/60 dark:bg-[#8E0E24]/20"
                      }`}
                    >
                      <span
                        className={`w-8 h-8 rounded-xl flex items-center justify-center shrink-0 mt-0.5 ${
                          isWarn ? "bg-[#FDF2F4] text-[#8E0E24] dark:bg-[#8E0E24]/30 dark:text-rose-300" : "bg-[#F2F4F7] text-[#111827] dark:bg-[#1A202E] dark:text-slate-100"
                        }`}
                      >
                        {isWarn ? <AlertTriangle size={15} /> : <Info size={15} />}
                      </span>
                      <div className="min-w-0 flex-1">
                        <div className="text-xs font-bold text-[#111827] dark:text-slate-100 leading-snug">
                          {n.title || "Info Sistem"}
                        </div>
                        <div className="text-[11px] text-[#6B7280] dark:text-slate-300 mt-0.5 leading-relaxed">
                          {n.message || n.body || "-"}
                        </div>
                        {n.createdAt && (
                          <div className="text-[10px] text-[#6B7280] dark:text-slate-400 mt-1 tabular-nums">
                            {String(n.createdAt).slice(0, 16).replace("T", " ")}
                          </div>
                        )}
                      </div>
                    </button>
                  );
                })}
              </div>
            )}
          </SlideOverDrawer>

          {/* User Avatar & Nama Asli (Klik untuk Edit Profil Saya) */}
          <button
            type="button"
            onClick={() => {
              setProfileForm({ ...myProfile, name: myProfile.name || (userEmail ? userEmail.split("@")[0] : "") });
              setProfileMsg("");
              setProfileOpen(true);
            }}
            className="inline-flex items-center gap-2 rounded-full pr-2.5 pl-0.5 py-0.5 hover:bg-[#F3F4F6] dark:hover:bg-[#1E2536] transition-colors cursor-pointer shrink-0"
            title="Profil Saya / Edit Akun"
          >
            <UserInitialsAvatar name={myProfile.name} email={userEmail} role={userRole} />
            <span className="hidden lg:inline text-[12px] font-bold text-[#111827] max-w-[110px] truncate">
              {myProfile.name || (userEmail ? userEmail.split("@")[0] : userRole)}
            </span>
          </button>

          {profileOpen && (
            <div className="fixed inset-0 z-50 bg-[#111827]/45 flex items-center justify-center p-4">
              <form onSubmit={handleSaveProfile} className="bento-card w-full max-w-md p-6 space-y-4">
                <div className="flex items-center justify-between border-b border-[#E5E7EB] pb-3">
                  <div>
                    <h3 className="text-base font-extrabold text-[#111827]">Profil Saya / Edit Akun</h3>
                    <p className="text-xs text-[#6B7280]">{userEmail} • Role: {userRole}</p>
                  </div>
                  <button
                    type="button"
                    onClick={() => setProfileOpen(false)}
                    className="px-2 py-1 rounded-lg text-xs font-bold text-[#6B7280] hover:bg-[#F3F4F6] cursor-pointer"
                  >
                    Tutup
                  </button>
                </div>
                <div>
                  <label className="block text-xs font-semibold text-[#374151] mb-1">Nama Lengkap / Nama Tampilan *</label>
                  <input
                    required
                    minLength={2}
                    className="bento-input"
                    value={profileForm.name}
                    onChange={(e) => setProfileForm((p) => ({ ...p, name: e.target.value }))}
                    placeholder="Masukkan nama lengkap resmi"
                  />
                </div>
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                  <div>
                    <label className="block text-xs font-semibold text-[#374151] mb-1">No. WhatsApp</label>
                    <input
                      className="bento-input"
                      value={profileForm.phone}
                      onChange={(e) => setProfileForm((p) => ({ ...p, phone: e.target.value }))}
                      placeholder="08xxxxxxxxxx"
                    />
                  </div>
                  <div>
                    <label className="block text-xs font-semibold text-[#374151] mb-1">Telegram ID</label>
                    <input
                      className="bento-input"
                      value={profileForm.telegramId}
                      onChange={(e) => setProfileForm((p) => ({ ...p, telegramId: e.target.value }))}
                      placeholder="Opsional"
                    />
                  </div>
                </div>
                {profileMsg && (
                  <div className="text-xs font-semibold text-[#0D8A4E] bg-[#ECFDF3] border border-[#BBF7D0] rounded-xl px-3 py-2">
                    {profileMsg}
                  </div>
                )}
                <div className="flex justify-end gap-2 pt-1">
                  <button type="button" onClick={() => setProfileOpen(false)} className="btn-secondary text-xs">
                    Batal
                  </button>
                  <button type="submit" disabled={profileSaving} className="btn-brand text-xs">
                    {profileSaving ? "Menyimpan..." : "Simpan Perubahan"}
                  </button>
                </div>
              </form>
            </div>
          )}

          {/* Logout */}
          <button
            type="button"
            onClick={onLogout}
            title="Keluar dari Web Admin"
            className="w-9 h-9 rounded-full bg-[#F3F4F6] hover:bg-[#FDF2F4] text-[#6B7280] hover:text-[#8E0E24] border border-[#E5E7EB] flex items-center justify-center cursor-pointer transition-colors shrink-0"
          >
            <LogOut size={15} />
          </button>
        </div>
      </div>
    </header>
  );
}
