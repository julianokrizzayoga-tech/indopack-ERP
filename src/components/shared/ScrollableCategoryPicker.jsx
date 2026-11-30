import { useState, useMemo, useRef, useEffect } from "react";
import { Search, Plus, Trash2, Check, AlertCircle, ChevronDown, Sparkles, X } from "lucide-react";

/**
 * ScrollableCategoryPicker
 * Reusable component for Category Selection in:
 * - Modal + Catat Kas (#33)
 * - Filter Cashflow (#03)
 * - Impor Mutasi Bank Massal (#37)
 * - Batch Upload Struk Massal (#38)
 * - Master SKU (#17, #18)
 * - Master BOM (#43, #44)
 */
export default function ScrollableCategoryPicker({
  categories = [],
  suggestedCategories = [],
  selected = "",
  onSelect = () => {},
  onAddCategory = () => {},
  onDeleteCategory = () => {},
  label = "Kategori",
  placeholder = "Pilih kategori...",
  allowManage = true,
  className = "",
  inline = false, // If true, render inline list instead of dropdown
}) {
  const [isOpen, setIsOpen] = useState(false);
  const [searchQuery, setSearchQuery] = useState("");
  const [newCatName, setNewCatName] = useState("");
  const [deleteCandidate, setDeleteCandidate] = useState(null);
  const containerRef = useRef(null);

  // Close dropdown on outside click
  useEffect(() => {
    if (inline) return;
    const handleClickOutside = (e) => {
      if (containerRef.current && !containerRef.current.contains(e.target)) {
        setIsOpen(false);
      }
    };
    document.addEventListener("mousedown", handleClickOutside);
    return () => document.removeEventListener("mousedown", handleClickOutside);
  }, [inline]);

  // Normalize list
  const allList = useMemo(() => {
    return Array.from(new Set(categories.map((c) => (typeof c === "string" ? c : c.name || "")))).filter(Boolean);
  }, [categories]);

  const filteredList = useMemo(() => {
    if (!searchQuery.trim()) return allList;
    return allList.filter((c) => c.toLowerCase().includes(searchQuery.toLowerCase().trim()));
  }, [allList, searchQuery]);

  // Suggested
  const activeSuggested = useMemo(() => {
    if (!suggestedCategories || suggestedCategories.length === 0) {
      // Default common suggestions
      return ["Bahan Baku Cup", "Tinta Sablon", "Operasional & Listrik", "Gaji Karyawan", "Logistik & Ekspedisi"].filter((s) =>
        allList.includes(s)
      );
    }
    return suggestedCategories.filter((s) => allList.includes(s));
  }, [suggestedCategories, allList]);

  const handleSelect = (cat) => {
    onSelect(cat);
    if (!inline) setIsOpen(false);
    setSearchQuery("");
  };

  const handleAdd = (e) => {
    e.preventDefault();
    const clean = newCatName.trim();
    if (!clean) return;
    onAddCategory(clean);
    onSelect(clean);
    setNewCatName("");
  };

  const confirmDelete = (cat, e) => {
    e.stopPropagation();
    setDeleteCandidate(cat);
  };

  const executeDelete = () => {
    if (deleteCandidate) {
      onDeleteCategory(deleteCandidate);
      if (selected === deleteCandidate) {
        onSelect("");
      }
      setDeleteCandidate(null);
    }
  };

  const renderContent = () => (
    <div className="bg-white dark:bg-[#131722] rounded-xl border border-[#E5E7EB] dark:border-white/10 shadow-lg overflow-hidden flex flex-col w-full">
      {/* Search Bar */}
      <div className="p-2.5 border-b border-[#E5E7EB] dark:border-white/10 bg-[#F9FAFB] dark:bg-[#1A202E] flex items-center gap-2">
        <Search size={14} className="text-[#6B7280] dark:text-slate-400 shrink-0" />
        <input
          type="text"
          value={searchQuery}
          onChange={(e) => setSearchQuery(e.target.value)}
          placeholder="Cari atau ketik kategori..."
          className="w-full bg-transparent dark:!bg-transparent border-0 text-xs text-[#111827] dark:text-slate-100 placeholder:text-[#9CA3AF] dark:placeholder:text-slate-400 focus:outline-none"
          autoFocus={!inline}
        />
        {searchQuery && (
          <button
            type="button"
            onClick={() => setSearchQuery("")}
            className="text-[#6B7280] hover:text-[#111827] px-1 cursor-pointer inline-flex items-center"
            aria-label="Hapus pencarian"
          >
            <X size={13} />
          </button>
        )}
      </div>

      {/* Scrollable Container (max-height: 240px with strict scrollbar) */}
      <div
        className="max-h-[240px] overflow-y-auto divide-y divide-[#F3F4F6] p-1.5"
        style={{
          scrollbarWidth: "thin",
          scrollbarColor: "#CBD5E1 transparent",
        }}
      >
        {/* Disarankan dari kebiasaan (hanya jika tanpa search) */}
        {!searchQuery && activeSuggested.length > 0 && (
          <div className="pb-2 mb-1 border-b border-[#E5E7EB]">
            <div className="flex items-center gap-1.5 px-2 py-1 text-[11px] font-bold text-[#8E0E24]">
              <Sparkles size={12} />
              <span>Disarankan dari Kebiasaan</span>
            </div>
            <div className="flex flex-wrap gap-1 px-2 pt-1">
              {activeSuggested.map((sug) => {
                const isSelected = selected === sug;
                return (
                  <button
                    key={sug}
                    type="button"
                    onClick={() => handleSelect(sug)}
                    className={`text-[11px] px-2.5 py-1 rounded-full font-medium transition-colors cursor-pointer ${
                      isSelected
                        ? "bg-[#8E0E24] text-white"
                        : "bg-[#FDF2F4] text-[#8E0E24] hover:bg-[#FCE7EB] border border-[#F5C2C7]"
                    }`}
                  >
                    {sug}
                  </button>
                );
              })}
            </div>
          </div>
        )}

        {/* Semua Kategori */}
        <div className="pt-1">
          <div className="px-2 py-1 text-[10.5px] font-bold text-[#9CA3AF] uppercase tracking-wider">
            Semua Kategori ({filteredList.length})
          </div>
          {filteredList.length === 0 ? (
            <div className="px-3 py-4 text-center text-xs text-[#6B7280]">
              Tidak ditemukan kategori &quot;{searchQuery}&quot;. Tekan tambah di bawah untuk membuat baru.
            </div>
          ) : (
            filteredList.map((cat) => {
              const isSelected = selected === cat;
              return (
                <div
                  key={cat}
                  onClick={() => handleSelect(cat)}
                  className={`group flex items-center justify-between px-2.5 py-1.5 rounded-lg text-xs cursor-pointer transition-colors ${
                    isSelected
                      ? "bg-[#FDF2F4] text-[#8E0E24] dark:bg-[#8E0E24]/25 dark:text-rose-200 font-bold"
                      : "text-[#111827] hover:bg-[#F3F4F6] dark:text-slate-100 dark:hover:bg-[#1E2536] dark:hover:text-white"
                  }`}
                >
                  <div className="flex items-center gap-2 truncate">
                    <span className="truncate">{cat}</span>
                    {isSelected && <Check size={14} className="text-[#8E0E24] shrink-0" />}
                  </div>

                  {allowManage && (
                    <button
                      type="button"
                      onClick={(e) => confirmDelete(cat, e)}
                      title={`Hapus kategori ${cat}`}
                      className="opacity-0 group-hover:opacity-100 p-1 text-[#9CA3AF] hover:text-[#DC2626] transition-opacity rounded cursor-pointer"
                    >
                      <Trash2 size={13} />
                    </button>
                  )}
                </div>
              );
            })
          )}
        </div>
      </div>

      {/* Bar Tambah Kategori Baru (div agar aman berada di dalam form induk mana pun) */}
      {allowManage && (
        <div className="p-2 border-t border-[#E5E7EB] bg-[#F9FAFB] flex items-center gap-1.5">
          <input
            type="text"
            value={newCatName}
            onChange={(e) => setNewCatName(e.target.value)}
            onKeyDown={(e) => {
              if (e.key === "Enter") {
                e.preventDefault();
                e.stopPropagation();
                handleAdd(e);
              }
            }}
            placeholder="+ Tambah baru..."
            className="flex-1 bg-white border border-[#E5E7EB] rounded-lg px-2.5 py-1 text-xs text-[#111827] placeholder:text-[#9CA3AF] focus:outline-none focus:ring-1 focus:ring-[#8E0E24]"
          />
          <button
            type="button"
            onClick={handleAdd}
            disabled={!newCatName.trim()}
            className="px-2.5 py-1 bg-[#8E0E24] hover:bg-[#760B1E] disabled:bg-[#E5E7EB] text-white rounded-lg text-xs font-semibold flex items-center gap-1 transition-colors cursor-pointer"
          >
            <Plus size={13} />
            <span>Simpan</span>
          </button>
        </div>
      )}

      {/* Confirmation Modal for Delete (Soft Delete Guard) */}
      {deleteCandidate && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/40 backdrop-blur-xs">
          <div className="bg-white rounded-[16px] p-5 max-w-sm w-full border border-[#E5E7EB] shadow-[0_8px_24px_rgba(17,24,39,0.08)] space-y-3">
            <div className="flex items-start gap-3">
              <div className="p-2 rounded-xl bg-amber-50 text-amber-600 shrink-0">
                <AlertCircle size={20} />
              </div>
              <div>
                <h4 className="text-sm font-bold text-[#111827]">Hapus atau Arsipkan Kategori?</h4>
                <p className="text-xs text-[#4B5563] mt-1 leading-relaxed">
                  Apakah Anda yakin ingin menghapus kategori <strong>&quot;{deleteCandidate}&quot;</strong>?
                  Jika kategori sudah dipakai dalam pembukuan lampau, sistem akan melakukan <em>arsip aman</em> tanpa merusak laporan historis.
                </p>
              </div>
            </div>

            <div className="flex items-center justify-end gap-2 pt-2 border-t border-[#E5E7EB]">
              <button
                type="button"
                onClick={() => setDeleteCandidate(null)}
                className="px-3 py-1.5 rounded-lg border border-[#E5E7EB] text-xs font-semibold text-[#4B5563] hover:bg-[#F3F4F6] cursor-pointer"
              >
                Batal
              </button>
              <button
                type="button"
                onClick={executeDelete}
                className="px-3.5 py-1.5 rounded-lg bg-[#DC2626] hover:bg-[#B91C1C] text-white text-xs font-bold transition-colors cursor-pointer"
              >
                Ya, Hapus / Arsip
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );

  if (inline) {
    return <div className={`w-full ${className}`}>{renderContent()}</div>;
  }

  return (
    <div ref={containerRef} className={`relative block w-full ${className}`}>
      {label && <label className="block text-[11px] font-semibold text-[#4B5563] dark:text-slate-300 mb-1">{label}</label>}
      <button
        type="button"
        onClick={() => setIsOpen(!isOpen)}
        className="w-full h-11 flex items-center justify-between gap-2 px-3.5 bg-white dark:bg-[#0F131D] border border-[#E5E7EB] dark:border-white/10 rounded-xl text-[13px] text-[#111827] dark:text-slate-100 hover:border-[#8E0E24] focus:outline-none focus:ring-2 focus:ring-[#8E0E24]/20 focus:border-[#8E0E24] transition-colors cursor-pointer"
      >
        <span className={`truncate ${selected ? "font-semibold text-[#111827] dark:text-slate-100" : "text-[#9CA3AF] dark:text-slate-400"}`}>
          {selected || placeholder}
        </span>
        <ChevronDown size={15} className="text-[#6B7280] dark:text-slate-400 shrink-0" />
      </button>

      {isOpen && (
        <div className="absolute left-0 right-0 top-full mt-1.5 z-40 w-full min-w-[260px]">
          {renderContent()}
        </div>
      )}
    </div>
  );
}
