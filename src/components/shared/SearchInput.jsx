import { useState, useEffect, useRef } from "react";
import { Search, X } from "lucide-react";

export default function SearchInput({
  value,
  onChange,
  onDebouncedChange,
  debounceMs = 250,
  placeholder = "Cari...",
  className = "w-56",
  ariaLabel,
}) {
  const [localVal, setLocalVal] = useState(value || "");
  const timerRef = useRef(null);

  useEffect(() => {
    setLocalVal(value || "");
  }, [value]);

  const handleChange = (e) => {
    const val = e.target.value;
    setLocalVal(val);
    if (onChange) onChange(e);

    if (onDebouncedChange) {
      if (timerRef.current) clearTimeout(timerRef.current);
      timerRef.current = setTimeout(() => {
        onDebouncedChange(val);
      }, debounceMs);
    }
  };

  const handleClear = () => {
    setLocalVal("");
    if (onChange) onChange({ target: { value: "" } });
    if (onDebouncedChange) onDebouncedChange("");
  };

  return (
    <div
      className={`flex items-center gap-2 h-10 rounded-xl border border-gray-200 dark:border-white/10 bg-white dark:bg-[#131722] px-3 focus-within:border-[#8E0E24] focus-within:ring-2 focus-within:ring-[#8E0E24]/15 transition-colors ${className}`}
    >
      <Search className="h-4 w-4 shrink-0 text-[#6B7280] dark:text-slate-400" />
      <input
        type="text"
        data-naked-input="true"
        autoComplete="off"
        autoCorrect="off"
        autoCapitalize="off"
        spellCheck={false}
        value={localVal}
        onChange={handleChange}
        placeholder={placeholder}
        aria-label={ariaLabel || placeholder}
        className="bg-transparent border-0 outline-none focus:ring-0 w-full pr-3 text-xs sm:text-sm text-gray-900 dark:text-slate-100 placeholder:text-gray-400 dark:placeholder:text-slate-400 p-0"
      />
      {localVal ? (
        <button
          type="button"
          onClick={handleClear}
          aria-label="Hapus pencarian"
          className="text-[#9CA3AF] hover:text-[#111827] dark:text-slate-400 dark:hover:text-white cursor-pointer shrink-0"
        >
          <X className="h-3.5 w-3.5" />
        </button>
      ) : null}
    </div>
  );
}
