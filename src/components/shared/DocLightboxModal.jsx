import { useEffect, useRef, useState } from "react";
import { AlertTriangle, CheckCircle2, Download, ExternalLink, FileText, Image as ImageIcon, Loader2, Trash2, Upload, X } from "lucide-react";
import { getAdminIdToken, getApiBaseUrl } from "../../utils/api";

const CATEGORY_LABELS = {
  surat_jalan: "Surat Jalan Supplier",
  faktur_supplier: "Invoice / Faktur Supplier",
  fisik_qc: "Foto Fisik / Reject QC"
};

export function DocLightboxModal({ doc, title, onClose }) {
  const [blobUrl, setBlobUrl] = useState("");
  const [mime, setMime] = useState("");
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState("");

  useEffect(() => {
    if (!doc?.id) return undefined;
    let active = true;
    let createdUrl = "";

    const loadDoc = async () => {
      setLoading(true);
      setError("");
      setBlobUrl("");
      try {
        const token = await getAdminIdToken();
        const url = `${getApiBaseUrl()}/purchase-orders/documents/${encodeURIComponent(doc.id)}`;
        const res = await fetch(url, {
          headers: token ? { Authorization: `Bearer ${token}` } : {}
        });
        if (!res.ok) {
          let errMsg = `Gagal memuat dokumen (${res.status})`;
          try {
            const j = await res.json();
            if (j?.error) errMsg = j.error;
          } catch {
            // ignore non-json error
          }
          throw new Error(errMsg);
        }
        const blob = await res.blob();
        if (!active) return;
        createdUrl = URL.createObjectURL(blob);
        setMime(blob.type || doc.mime || "image/jpeg");
        setBlobUrl(createdUrl);
      } catch (err) {
        if (active) setError(err.message || "Gagal membuka pratinjau dokumen.");
      } finally {
        if (active) setLoading(false);
      }
    };

    loadDoc();
    return () => {
      active = false;
      if (createdUrl) URL.revokeObjectURL(createdUrl);
    };
  }, [doc?.id, doc?.mime]);

  useEffect(() => {
    if (!doc?.id) return undefined;
    const onKey = (e) => {
      if (e.key === "Escape") onClose?.();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [doc?.id, onClose]);

  if (!doc?.id) return null;

  const isPdf = String(mime || doc.mime || "").includes("pdf");
  const catLabel = CATEGORY_LABELS[doc.category] || title || "Dokumen PO";

  return (
    <div className="fixed inset-0 z-[70] bg-[#111827]/70 backdrop-blur-[2px] flex items-center justify-center p-4" onClick={onClose}>
      <div
        role="dialog"
        aria-modal="true"
        className="bg-white rounded-[16px] border border-[#E5E7EB] shadow-[0_8px_24px_rgba(17,24,39,0.08)] w-full max-w-4xl max-h-[90vh] flex flex-col overflow-hidden"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="px-5 py-3.5 border-b border-[#E5E7EB] flex flex-wrap items-center justify-between gap-3">
          <div className="min-w-0">
            <div className="flex items-center gap-2">
              <span className="px-2.5 py-0.5 rounded-full bg-[#FDF2F4] border border-[#F5C2C7] text-[11px] font-bold text-[#8E0E24]">
                {catLabel}
              </span>
              {doc.fileName && (
                <span className="text-xs font-semibold text-[#111827] truncate max-w-[300px]">{doc.fileName}</span>
              )}
            </div>
          </div>

          <div className="flex items-center gap-2 shrink-0">
            {blobUrl && (
              <>
                <a
                  href={blobUrl}
                  target="_blank"
                  rel="noreferrer"
                  className="btn-secondary py-1.5 px-3 text-xs"
                >
                  <ExternalLink size={13} /> Buka Tab
                </a>
                <a
                  href={blobUrl}
                  download={doc.fileName || "dokumen-po"}
                  className="btn-brand py-1.5 px-3 text-xs"
                >
                  <Download size={13} /> Unduh
                </a>
              </>
            )}
            <button
              type="button"
              onClick={onClose}
              aria-label="Tutup pratinjau"
              className="w-8 h-8 rounded-full bg-[#F2F4F7] hover:bg-[#E5E7EB] text-[#4B5563] flex items-center justify-center cursor-pointer"
            >
              <X size={16} />
            </button>
          </div>
        </div>

        <div className="flex-1 overflow-auto bg-[#F5F6F8] p-4 flex items-center justify-center min-h-[320px]">
          {loading ? (
            <div className="flex flex-col items-center gap-2 text-xs text-[#6B7280]">
              <Loader2 size={24} className="animate-spin text-[#8E0E24]" />
              <span>Mengambil dokumen terproteksi...</span>
            </div>
          ) : error ? (
            <div className="bento-card p-6 max-w-md text-center space-y-2 border border-[#F5C2C7] bg-[#FDF2F4]">
              <AlertTriangle size={24} className="text-[#8E0E24] mx-auto" />
              <div className="text-sm font-bold text-[#8E0E24]">Tidak Dapat Membuka Dokumen</div>
              <p className="text-xs text-[#4B5563]">{error}</p>
            </div>
          ) : blobUrl ? (
            isPdf ? (
              <iframe title={doc.fileName || "Pratinjau PDF"} src={blobUrl} className="w-full h-[70vh] rounded-xl border border-[#E5E7EB] bg-white" />
            ) : (
              <img src={blobUrl} alt={doc.fileName || catLabel} className="max-h-[72vh] max-w-full object-contain rounded-xl border border-[#E5E7EB] bg-white" />
            )
          ) : null}
        </div>
      </div>
    </div>
  );
}

export function DocUploadSlot({ label, hint, category, value, onChange, onPreview, required = false, disabled = false }) {
  const inputRef = useRef(null);
  const [uploading, setUploading] = useState(false);
  const [error, setError] = useState("");

  const handleFileChange = async (e) => {
    const file = e.target.files?.[0];
    e.target.value = "";
    if (!file) return;

    const allowedTypes = new Set(["image/jpeg", "image/png", "image/webp", "application/pdf"]);
    if (!allowedTypes.has(file.type) && !/\.(jpe?g|png|webp|pdf)$/i.test(file.name)) {
      setError("Format harus PDF, JPG, atau PNG.");
      return;
    }
    if (file.size > 10 * 1024 * 1024) {
      setError("Ukuran berkas maksimal 10 MB.");
      return;
    }

    setUploading(true);
    setError("");
    try {
      const token = await getAdminIdToken();
      const buf = await file.arrayBuffer();
      const endpoint = `${getApiBaseUrl()}/purchase-orders/documents?category=${encodeURIComponent(category)}&fileName=${encodeURIComponent(file.name)}`;
      const res = await fetch(endpoint, {
        method: "POST",
        headers: {
          "Content-Type": "application/octet-stream",
          ...(token ? { Authorization: `Bearer ${token}` } : {})
        },
        body: buf
      });
      const json = await res.json().catch(() => ({}));
      if (!res.ok || !json?.success) {
        throw new Error(json?.error || `Upload gagal (${res.status})`);
      }
      onChange?.(json.data);
    } catch (err) {
      setError(err.message || "Gagal mengunggah berkas.");
    } finally {
      setUploading(false);
    }
  };

  return (
    <div className="rounded-[12px] border border-dashed border-[#D1D5DB] dark:border-[#374151] bg-[#F8F9FA] dark:bg-[#1B202C] p-3.5 space-y-2">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <div className="min-w-0">
          <div className="text-xs font-bold text-[#111827] dark:text-[#F3F4F6] flex items-center gap-1.5">
            {category === "faktur_supplier" ? <FileText size={14} className="text-[#8E0E24] shrink-0" /> : <ImageIcon size={14} className="text-[#8E0E24] shrink-0" />}
            <span>{label}</span>
            {required && <span className="text-[#8E0E24]">*</span>}
          </div>
          {hint && <p className="text-[11px] text-[#6B7280] dark:text-[#9CA3AF] mt-0.5">{hint}</p>}
        </div>

        <input
          ref={inputRef}
          type="file"
          accept="image/jpeg,image/png,image/webp,application/pdf"
          onChange={handleFileChange}
          className="hidden"
          disabled={disabled || uploading}
        />

        {!value?.id && (
          <button
            type="button"
            disabled={disabled || uploading}
            onClick={() => inputRef.current?.click()}
            className="btn-secondary py-1.5 px-3 text-[11px] shrink-0"
          >
            {uploading ? <Loader2 size={12} className="animate-spin" /> : <Upload size={12} />}
            <span>{uploading ? "Mengunggah..." : "Unggah File (PDF, JPG, PNG)"}</span>
          </button>
        )}
      </div>

      {value?.id && (
        <div className="flex flex-wrap items-center justify-between gap-2 rounded-[10px] bg-white dark:bg-[#11151E] border border-[#BBF7D0] dark:border-[#0C844B]/40 px-3 py-2 text-xs">
          <div className="flex items-center gap-1.5 min-w-0 text-[#0C844B] dark:text-[#6EE7B7] font-semibold">
            <CheckCircle2 size={14} className="shrink-0" />
            <span className="truncate max-w-[220px]">{value.fileName || "Dokumen terunggah"}</span>
          </div>
          <div className="flex items-center gap-1.5 shrink-0">
            {onPreview && (
              <button
                type="button"
                onClick={() => onPreview(value)}
                className="px-2.5 py-1 rounded-[8px] bg-[#F2F4F7] dark:bg-[#1F2937] hover:bg-[#E5E7EB] text-[11px] font-semibold text-[#111827] dark:text-[#F3F4F6] cursor-pointer"
              >
                Pratinjau
              </button>
            )}
            <button
              type="button"
              onClick={() => inputRef.current?.click()}
              disabled={disabled || uploading}
              className="px-2.5 py-1 rounded-[8px] bg-[#F2F4F7] dark:bg-[#1F2937] hover:bg-[#E5E7EB] text-[11px] font-semibold text-[#4B5563] dark:text-[#D1D5DB] cursor-pointer"
            >
              Ganti
            </button>
            <button
              type="button"
              onClick={() => onChange?.(null)}
              disabled={disabled}
              className="px-2 py-1 rounded-[8px] text-[11px] font-semibold text-[#8E0E24] hover:bg-[#FDF2F4] dark:hover:bg-[#8E0E24]/20 inline-flex items-center gap-1 cursor-pointer"
              title="Hapus lampiran"
            >
              <Trash2 size={12} /> Hapus
            </button>
          </div>
        </div>
      )}

      {error && (
        <div className="text-[11px] font-semibold text-[#8E0E24] flex items-center gap-1">
          <AlertTriangle size={12} /> {error}
        </div>
      )}
    </div>
  );
}
