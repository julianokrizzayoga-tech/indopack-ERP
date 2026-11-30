import { useEffect } from "react";
import { X } from "lucide-react";

export default function SlideOverDrawer({
  open,
  onClose,
  title,
  subtitle,
  widthClass = "max-w-2xl",
  footer,
  children,
}) {
  useEffect(() => {
    if (!open) return;
    const onKey = (e) => {
      if (e.key === "Escape") onClose?.();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [open, onClose]);

  if (!open) return null;

  return (
    <div className="fixed inset-0 z-[80] flex justify-end bg-[#111827]/50 backdrop-blur-[2px]">
      <div className="fixed inset-0" onClick={onClose} />
      <div
        role="dialog"
        aria-modal="true"
        className={`relative z-10 w-full ${widthClass} bg-white dark:bg-[#141821] h-[100dvh] max-h-[100dvh] shadow-[0_12px_36px_rgba(17,24,39,0.2)] border-l border-[#E5E7EB] dark:border-[#262D3D] flex flex-col overflow-hidden`}
      >
        <div className="px-6 py-4 border-b border-[#E5E7EB] dark:border-[#262D3D] flex items-start justify-between gap-4 shrink-0">
          <div className="min-w-0">
            <h3 className="text-base font-extrabold text-[#111827] dark:text-[#F3F4F6] leading-snug">{title}</h3>
            {subtitle && (
              <p className="text-xs text-[#6B7280] dark:text-[#9CA3AF] mt-0.5 leading-relaxed">{subtitle}</p>
            )}
          </div>
          <button
            type="button"
            onClick={onClose}
            aria-label="Tutup panel"
            className="w-8 h-8 rounded-full bg-[#F3F4F6] dark:bg-[#1F2937] hover:bg-[#E5E7EB] dark:hover:bg-[#374151] text-[#6B7280] dark:text-[#D1D5DB] hover:text-[#111827] flex items-center justify-center shrink-0 cursor-pointer"
          >
            <X size={16} />
          </button>
        </div>

        <div className="flex-1 min-h-0 overflow-y-auto px-6 pt-4 pb-6 space-y-4">{children}</div>

        {footer && (
          <div className="px-6 py-4 border-t border-[#E5E7EB] dark:border-[#262D3D] bg-[#F8F9FA] dark:bg-[#0F131B] shrink-0">
            {footer}
          </div>
        )}
      </div>
    </div>
  );
}
