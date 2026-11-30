import { useEffect, useRef, useState } from "react";
import {
  AlertTriangle,
  Download,
  ExternalLink,
  Eye,
  FileText,
  Image as ImageIcon,
  Loader2,
  Paperclip,
  Trash2,
  Upload,
  X,
} from "lucide-react";
import { getAdminIdToken, getApiBaseUrl } from "../../utils/api";

export const DOC_TYPE_OPTIONS = [
  { id: "BUKTI_TRANSFER", label: "Bukti Transfer", badgeClass: "bg-[#ECFDF3] text-[#0C844B] border-[#BBF7D0]" },
  { id: "PI_INVOICE", label: "PI Invoice", badgeClass: "bg-[#EFF6FF] text-[#1D4ED8] border-[#BFDBFE]" },
  { id: "SURAT_JALAN", label: "Surat Jalan (DO)", badgeClass: "bg-[#FFFBEB] text-[#B45309] border-[#FDE68A]" },
  { id: "FAKTUR_RESMI", label: "Faktur Resmi", badgeClass: "bg-[#FDF2F4] text-[#8E0E24] border-[#F5C2C7]" },
  { id: "NOTA_ONGKIR", label: "Nota Ongkir", badgeClass: "bg-[#F5F3FF] text-[#6D28D9] border-[#DDD6FE]" },
  { id: "DOKUMEN_LAIN", label: "Dokumen Lain", badgeClass: "bg-[#F2F4F7] text-[#4B5563] border-[#E5E7EB]" },
];

export function getDocTypeMeta(docType) {
  const clean = String(docType || "").trim().toUpperCase();
  return DOC_TYPE_OPTIONS.find((d) => d.id === clean) || DOC_TYPE_OPTIONS[DOC_TYPE_OPTIONS.length - 1];
}

export async function uploadBuktiKasBinary(file) {
  if (!file) throw new Error("Berkas belum dipilih.");
  if (file.size > 5 * 1024 * 1024) throw new Error("Ukuran berkas maksimal 5 MB.");
  const token = await getAdminIdToken();
  const buf = await file.arrayBuffer();
  const res = await fetch(`${getApiBaseUrl()}/bukti-kas`, {
    method: "POST",
    headers: {
      "Content-Type": "application/octet-stream",
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: buf,
  });
  const json = await res.json().catch(() => ({}));
  if (!res.ok || !json?.id) {
    throw new Error(json?.error || `Gagal mengunggah berkas (${res.status})`);
  }
  return {
    buktiKasId: json.id,
    fileName: file.name,
    mimeType: file.type || "",
  };
}

export async function uploadPoDocumentBinary(file, category = "surat_jalan") {
  if (!file) throw new Error("Berkas belum dipilih.");
  if (file.size > 5 * 1024 * 1024) throw new Error("Ukuran berkas maksimal 5 MB.");
  const token = await getAdminIdToken();
  const buf = await file.arrayBuffer();
  const endpoint = `${getApiBaseUrl()}/purchase-orders/documents?category=${encodeURIComponent(category)}&fileName=${encodeURIComponent(file.name)}`;
  const res = await fetch(endpoint, {
    method: "POST",
    headers: {
      "Content-Type": "application/octet-stream",
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: buf,
  });
  const json = await res.json().catch(() => ({}));
  if (!res.ok || !json?.success || !json?.data?.id) {
    throw new Error(json?.error || `Gagal mengunggah dokumen PO (${res.status})`);
  }
  return {
    poDocId: json.data.id,
    meta: json.data,
    fileName: json.data.fileName || file.name,
    mimeType: json.data.mime || file.type || "",
  };
}

export default function DocAttachmentsModal({
  open,
  onClose,
  title = "Dokumen & Lampiran",
  subtitle = "",
  attachments = [],
  loading = false,
  canEdit = true,
  allowedDocTypes = null,
  onUploadFile,
  onDeleteAttachment,
}) {
  const fileInputRef = useRef(null);
  const typeChoices = Array.isArray(allowedDocTypes) && allowedDocTypes.length > 0
    ? DOC_TYPE_OPTIONS.filter((d) => allowedDocTypes.includes(d.id))
    : DOC_TYPE_OPTIONS;

  const [selectedDocType, setSelectedDocType] = useState(typeChoices[0]?.id || "BUKTI_TRANSFER");
  const [customLabel, setCustomLabel] = useState("");
  const [uploading, setUploading] = useState(false);
  const [deletingId, setDeletingId] = useState("");
  const [actionError, setActionError] = useState("");

  const [activeAtt, setActiveAtt] = useState(null);
  const [previewUrl, setPreviewUrl] = useState("");
  const [previewMime, setPreviewMime] = useState("");
  const [previewLoading, setPreviewLoading] = useState(false);
  const [previewError, setPreviewError] = useState("");

  useEffect(() => {
    if (!open) {
      setActiveAtt(null);
      setPreviewUrl("");
      setPreviewError("");
      setActionError("");
      setCustomLabel("");
      return;
    }
    setSelectedDocType(typeChoices[0]?.id || "BUKTI_TRANSFER");
  }, [open]);

  useEffect(() => {
    if (!open) return;
    if (attachments.length === 0) {
      setActiveAtt(null);
      return;
    }
    if (!activeAtt || !attachments.some((a) => a.id === activeAtt.id)) {
      setActiveAtt(attachments[0]);
    }
  }, [open, attachments]);

  useEffect(() => {
    if (!open || !activeAtt) {
      setPreviewUrl("");
      setPreviewError("");
      return undefined;
    }
    let alive = true;
    let objectUrl = "";

    const loadPreview = async () => {
      setPreviewLoading(true);
      setPreviewError("");
      setPreviewUrl("");
      try {
        if (activeAtt.poDocId || activeAtt.buktiKasId) {
          const token = await getAdminIdToken();
          const endpoint = activeAtt.poDocId
            ? `${getApiBaseUrl()}/purchase-orders/documents/${encodeURIComponent(activeAtt.poDocId)}`
            : `${getApiBaseUrl()}/bukti-kas/${encodeURIComponent(activeAtt.buktiKasId)}`;
          const res = await fetch(endpoint, {
            headers: token ? { Authorization: `Bearer ${token}` } : {},
          });
          if (!res.ok) {
            throw new Error(`Gagal memuat berkas (${res.status})`);
          }
          const blob = await res.blob();
          if (!alive) return;
          objectUrl = URL.createObjectURL(blob);
          setPreviewMime(blob.type || activeAtt.mimeType || "image/jpeg");
          setPreviewUrl(objectUrl);
        } else if (activeAtt.url) {
          setPreviewMime(activeAtt.mimeType || (String(activeAtt.url).startsWith("data:application/pdf") ? "application/pdf" : "image/jpeg"));
          setPreviewUrl(activeAtt.url);
        } else {
          setPreviewError("Berkas tidak memiliki sumber pratinjau.");
        }
      } catch (err) {
        if (alive) setPreviewError(err.message || "Gagal membuka pratinjau dokumen.");
      } finally {
        if (alive) setPreviewLoading(false);
      }
    };

    loadPreview();
    return () => {
      alive = false;
      if (objectUrl) URL.revokeObjectURL(objectUrl);
    };
  }, [open, activeAtt?.id, activeAtt?.buktiKasId, activeAtt?.poDocId, activeAtt?.url]);

  useEffect(() => {
    if (!open) return undefined;
    const onKey = (e) => {
      if (e.key === "Escape") onClose?.();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [open, onClose]);

  if (!open) return null;

  const handleFilePicked = async (e) => {
    const file = e.target.files?.[0];
    e.target.value = "";
    if (!file || !onUploadFile) return;

    const allowed = new Set(["image/jpeg", "image/png", "image/webp", "application/pdf"]);
    if (!allowed.has(file.type) && !/\.(jpe?g|png|webp|pdf)$/i.test(file.name)) {
      setActionError("Format berkas harus JPG, PNG, WebP, atau PDF.");
      return;
    }
    if (file.size > 5 * 1024 * 1024) {
      setActionError("Ukuran berkas maksimal 5 MB.");
      return;
    }

    setUploading(true);
    setActionError("");
    try {
      await onUploadFile(file, selectedDocType, customLabel.trim() || file.name);
      setCustomLabel("");
    } catch (err) {
      setActionError(err.message || "Gagal mengunggah dokumen.");
    } finally {
      setUploading(false);
    }
  };

  const handleDelete = async (att) => {
    if (!onDeleteAttachment || !att?.id) return;
    setDeletingId(att.id);
    setActionError("");
    try {
      await onDeleteAttachment(att);
    } catch (err) {
      setActionError(err.message || "Gagal menghapus lampiran.");
    } finally {
      setDeletingId("");
    }
  };

  const isPdf = String(previewMime || activeAtt?.mimeType || "").includes("pdf") ||
    /\.pdf$/i.test(String(activeAtt?.fileName || ""));

  return (
    <div
      className="fixed inset-0 z-[70] bg-[#111827]/70 backdrop-blur-[2px] flex items-center justify-center p-4"
      onClick={onClose}
    >
      <div
        role="dialog"
        aria-modal="true"
        className="bg-white dark:bg-[#111827] rounded-[16px] border border-[#E5E7EB] dark:border-[#374151] shadow-[0_12px_32px_rgba(17,24,39,0.18)] w-full max-w-5xl max-h-[90vh] flex flex-col overflow-hidden"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="px-5 py-3.5 border-b border-[#E5E7EB] dark:border-[#374151] flex items-center justify-between gap-3">
          <div className="min-w-0">
            <div className="flex items-center gap-2">
              <Paperclip size={16} className="text-[#8E0E24] shrink-0" />
              <h3 className="text-sm font-extrabold text-[#111827] dark:text-[#F9FAFB] truncate">{title}</h3>
              <span className="px-2 py-0.5 rounded-full bg-[#FDF2F4] text-[#8E0E24] text-[10.5px] font-bold shrink-0">
                {attachments.length} file
              </span>
            </div>
            {subtitle && (
              <p className="text-[11px] text-[#6B7280] dark:text-[#9CA3AF] truncate mt-0.5">{subtitle}</p>
            )}
          </div>
          <button
            type="button"
            onClick={onClose}
            aria-label="Tutup modal lampiran"
            className="w-8 h-8 rounded-full bg-[#F2F4F7] dark:bg-[#1F2937] hover:bg-[#E5E7EB] text-[#4B5563] dark:text-[#D1D5DB] flex items-center justify-center cursor-pointer"
          >
            <X size={16} />
          </button>
        </div>

        {canEdit && onUploadFile && (
          <div className="px-5 py-3 border-b border-[#E5E7EB] dark:border-[#374151] bg-[#F8F9FA] dark:bg-[#1B202C] flex flex-wrap items-center gap-2">
            <select
              value={selectedDocType}
              onChange={(e) => setSelectedDocType(e.target.value)}
              disabled={uploading}
              className="bento-input text-xs py-1.5 w-full sm:w-44"
            >
              {typeChoices.map((opt) => (
                <option key={opt.id} value={opt.id}>{opt.label}</option>
              ))}
            </select>
            <input
              type="text"
              value={customLabel}
              onChange={(e) => setCustomLabel(e.target.value)}
              placeholder="Catatan / No. Surat (opsional)..."
              disabled={uploading}
              className="bento-input text-xs py-1.5 flex-1 min-w-[160px]"
            />
            <input
              ref={fileInputRef}
              type="file"
              accept="image/jpeg,image/png,image/webp,application/pdf"
              onChange={handleFilePicked}
              className="hidden"
              disabled={uploading}
            />
            <button
              type="button"
              onClick={() => fileInputRef.current?.click()}
              disabled={uploading}
              className="btn-brand py-1.5 px-3 text-xs shrink-0"
            >
              {uploading ? <Loader2 size={13} className="animate-spin" /> : <Upload size={13} />}
              <span>{uploading ? "Mengunggah..." : "+ Tambah Dokumen / Surat"}</span>
            </button>
          </div>
        )}

        {actionError && (
          <div className="mx-5 mt-3 px-3 py-2 rounded-xl bg-[#FDF2F4] border border-[#F5C2C7] text-xs font-semibold text-[#8E0E24] flex items-center gap-2">
            <AlertTriangle size={14} className="shrink-0" />
            <span>{actionError}</span>
          </div>
        )}

        <div className="flex-1 min-h-[340px] grid grid-cols-1 lg:grid-cols-12 overflow-hidden">
          <div className="lg:col-span-5 border-b lg:border-b-0 lg:border-r border-[#E5E7EB] dark:border-[#374151] overflow-y-auto p-4 space-y-2">
            {loading ? (
              <div className="py-12 flex flex-col items-center justify-center gap-2 text-xs text-[#6B7280]">
                <Loader2 size={20} className="animate-spin text-[#8E0E24]" />
                <span>Memuat daftar dokumen...</span>
              </div>
            ) : attachments.length === 0 ? (
              <div className="py-12 text-center space-y-1.5 text-xs text-[#6B7280]">
                <FileText size={28} className="mx-auto text-[#9CA3AF]" />
                <div className="font-bold text-[#111827] dark:text-[#F3F4F6]">Belum Ada Dokumen</div>
                <p>Klik <b>+ Tambah Dokumen / Surat</b> di atas untuk melampirkan Bukti Transfer, PI Invoice, DO, atau Faktur.</p>
              </div>
            ) : (
              attachments.map((att) => {
                const meta = getDocTypeMeta(att.docType);
                const selected = activeAtt?.id === att.id;
                const isAttPdf = String(att.mimeType || "").includes("pdf") || /\.pdf$/i.test(String(att.fileName || ""));
                return (
                  <div
                    key={att.id}
                    onClick={() => setActiveAtt(att)}
                    className={`rounded-xl border p-3 cursor-pointer transition-colors space-y-1.5 ${
                      selected
                        ? "border-[#8E0E24] bg-[#FDF2F4]/70 dark:bg-[#8E0E24]/15"
                        : "border-[#E5E7EB] dark:border-[#374151] bg-white dark:bg-[#0D1117] hover:bg-[#F9FAFB]"
                    }`}
                  >
                    <div className="flex items-start justify-between gap-2">
                      <span className={`px-2 py-0.5 rounded-full text-[10px] font-bold border ${meta.badgeClass}`}>
                        {meta.label}
                      </span>
                      <div className="flex items-center gap-1 shrink-0" onClick={(e) => e.stopPropagation()}>
                        <button
                          type="button"
                          onClick={() => setActiveAtt(att)}
                          title="Pratinjau"
                          className="p-1 rounded-lg text-[#4B5563] hover:text-[#111827] hover:bg-[#F3F4F6] cursor-pointer"
                        >
                          <Eye size={13} />
                        </button>
                        {canEdit && onDeleteAttachment && (
                          <button
                            type="button"
                            disabled={deletingId === att.id}
                            onClick={() => handleDelete(att)}
                            title="Hapus lampiran"
                            className="p-1 rounded-lg text-[#6B7280] hover:text-[#8E0E24] hover:bg-[#FDF2F4] cursor-pointer disabled:opacity-40"
                          >
                            {deletingId === att.id ? <Loader2 size={13} className="animate-spin" /> : <Trash2 size={13} />}
                          </button>
                        )}
                      </div>
                    </div>
                    <div className="text-xs font-bold text-[#111827] dark:text-[#F3F4F6] flex items-center gap-1.5 truncate">
                      {isAttPdf ? <FileText size={13} className="text-[#8E0E24] shrink-0" /> : <ImageIcon size={13} className="text-[#0C844B] shrink-0" />}
                      <span className="truncate">{att.label || att.fileName}</span>
                    </div>
                    <div className="text-[10.5px] text-[#6B7280] truncate">
                      {att.fileName}{att.uploadedAt ? ` · ${String(att.uploadedAt).slice(0, 10)}` : ""}
                    </div>
                  </div>
                );
              })
            )}
          </div>

          <div className="lg:col-span-7 bg-[#F5F6F8] dark:bg-[#0D1117] p-4 flex flex-col overflow-hidden">
            {activeAtt ? (
              <>
                <div className="flex items-center justify-between gap-2 pb-2.5 shrink-0">
                  <div className="text-xs font-bold text-[#111827] dark:text-[#F3F4F6] truncate">
                    {activeAtt.fileName || activeAtt.label}
                  </div>
                  {previewUrl && (
                    <div className="flex items-center gap-1.5 shrink-0">
                      <a href={previewUrl} target="_blank" rel="noreferrer" className="btn-secondary py-1 px-2.5 text-[11px]">
                        <ExternalLink size={12} /> Buka Tab Baru
                      </a>
                      <a href={previewUrl} download={activeAtt.fileName || "dokumen"} className="btn-brand py-1 px-2.5 text-[11px]">
                        <Download size={12} /> Unduh
                      </a>
                    </div>
                  )}
                </div>
                <div className="flex-1 flex items-center justify-center overflow-auto rounded-xl border border-[#E5E7EB] dark:border-[#374151] bg-white dark:bg-[#111827] p-2 min-h-[260px]">
                  {previewLoading ? (
                    <div className="flex flex-col items-center gap-2 text-xs text-[#6B7280]">
                      <Loader2 size={22} className="animate-spin text-[#8E0E24]" />
                      <span>Mengambil pratinjau dokumen...</span>
                    </div>
                  ) : previewError ? (
                    <div className="text-center space-y-1.5 p-4 text-xs text-[#8E0E24]">
                      <AlertTriangle size={22} className="mx-auto" />
                      <div className="font-bold">Gagal Membuka Dokumen</div>
                      <p className="text-[#6B7280]">{previewError}</p>
                    </div>
                  ) : previewUrl ? (
                    isPdf ? (
                      <iframe title={activeAtt.fileName || "Pratinjau PDF"} src={previewUrl} className="w-full h-[58vh] rounded-lg" />
                    ) : (
                      <img src={previewUrl} alt={activeAtt.fileName || "Lampiran"} className="max-h-[58vh] max-w-full object-contain rounded-lg" />
                    )
                  ) : null}
                </div>
              </>
            ) : (
              <div className="flex-1 flex items-center justify-center text-xs text-[#6B7280]">
                Pilih dokumen di sebelah kiri untuk pratinjau.
              </div>
            )}
          </div>
        </div>
      </div>
    </div>
  );
}
