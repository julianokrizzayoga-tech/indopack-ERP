import { useState, useRef, useEffect } from "react";
import {
  X,
  Sparkles,
  Send,
  Paperclip,
  AlertTriangle,
  CheckCircle2,
  Copy,
  ExternalLink,
  ShieldAlert,
  ShieldCheck,
  ArrowRight,
  BarChart3,
  MessageSquare,
  Clock,
  Award,
  Calendar,
} from "lucide-react";
import { fetchStoreApi } from "../../utils/api";

function sanitizeAgentText(text) {
  if (!text) return "";
  return String(text)
    .replace(/\r\n/g, "\n")
    .split("\n")
    .map((line) =>
      line
        .replace(/^\s*#{1,6}\s+/g, "")
        .replace(/^\s*>\s?/g, "")
        .replace(/^\s*[-*+]\s+/g, "• ")
        .replace(/```[a-zA-Z0-9_-]*/g, "")
        .replace(/`/g, "")
        .replace(/\*\*/g, "")
        .replace(/\*/g, "")
        .replace(/#/g, "")
        .replace(/[ \t]+$/g, "")
    )
    .join("\n")
    .replace(/\n{3,}/g, "\n\n")
    .trim();
}

const QUICK_CHIPS = [
  { id: "summary", label: "Ringkasan Finansial Hari Ini", icon: "chart" },
  { id: "imbalance", label: "Cek Ketimpangan Body vs Tutup", icon: "alert" },
  { id: "schedule", label: "Jadwal Sablon Rotary Hari Ini", icon: "calendar" },
  { id: "wa_schedule", label: "Format Note WA Produksi", icon: "message" },
  { id: "ar_aging", label: "Piutang & Aging Jatuh Tempo", icon: "clock" },
  { id: "performance", label: "Performa Karyawan Shift", icon: "award" },
];

function QuickChipIcon({ kind }) {
  if (kind === "alert") return <AlertTriangle size={12} />;
  if (kind === "calendar") return <Calendar size={12} />;
  if (kind === "message") return <MessageSquare size={12} />;
  if (kind === "clock") return <Clock size={12} />;
  if (kind === "award") return <Award size={12} />;
  return <BarChart3 size={12} />;
}

export default function AdminAssistantDrawer({
  isOpen = false,
  onClose = () => {},
  userRole = "Owner",
  userEmail = "",
  onNavigateTab = () => {},
  orders = [],
  stockItems = [],
  scheduleItems = [],
  cashflowItems = [],
}) {
  const sapaanNama = userEmail
    ? String(userEmail).split("@")[0].replace(/[._-]+/g, " ").replace(/\b\w/g, (c) => c.toUpperCase())
    : userRole;

  const [messages, setMessages] = useState([
    {
      id: "m-welcome",
      role: "assistant",
      timestamp: new Date().toLocaleTimeString("id-ID", { hour: "2-digit", minute: "2-digit" }),
      content:
        `Halo ${sapaanNama}! Saya Asisten Admin PT IndoPack Lestari (Zona B). Saya terhubung langsung ke basis data operasional pabrik, stok FIFO, kasir, dan jadwal mesin rotary. Anda juga dapat melampirkan file Excel pembukuan/stok, mutasi bank CSV/XLSX, atau foto bukti transfer untuk diproses otomatis.`,
      actionCards: [],
    },
  ]);
  const [inputValue, setInputValue] = useState("");
  const [isProcessing, setIsProcessing] = useState(false);
  const [approvalModal, setApprovalModal] = useState(null); // { title, description, onApprove }
  const messagesEndRef = useRef(null);
  const fileInputRef = useRef(null);

  const isOperator = String(userRole).toLowerCase() === "operator";

  useEffect(() => {
    messagesEndRef.current?.scrollIntoView({ behavior: "smooth" });
  }, [messages]);

  if (!isOpen) return null;

  // Strict RBAC check
  if (isOperator) {
    return (
      <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/50 backdrop-blur-xs">
        <div className="bg-white rounded-[16px] max-w-md w-full p-6 border border-[#E5E7EB] shadow-[0_8px_24px_rgba(17,24,39,0.08)] text-center space-y-4">
          <div className="w-12 h-12 rounded-full bg-[#FDF2F4] text-[#8E0E24] mx-auto flex items-center justify-center">
            <ShieldAlert size={24} />
          </div>
          <div>
            <h3 className="text-base font-bold text-[#111827]">Akses Ditolak (HTTP 403 Forbidden)</h3>
            <p className="text-xs text-[#6B7280] mt-1.5 leading-relaxed">
              Asisten Admin (Hermes AI Agent Zona B) memiliki akses ke data finansial rahasia, saldo bank, dan margin HPP. Fitur ini <strong>hanya dapat diakses oleh Owner dan Admin</strong>.
            </p>
          </div>
          <button
            type="button"
            onClick={onClose}
            className="w-full py-2.5 rounded-xl bg-[#8E0E24] text-white text-xs font-bold hover:bg-[#760B1E] transition-colors cursor-pointer"
          >
            Tutup
          </button>
        </div>
      </div>
    );
  }

  // Real tool handler
  const handleExecuteTool = async (queryText) => {
    setIsProcessing(true);
    const timeNow = new Date().toLocaleTimeString("id-ID", { hour: "2-digit", minute: "2-digit" });

    // User Message
    const userMsg = {
      id: `u-${Date.now()}`,
      role: "user",
      timestamp: timeNow,
      content: queryText,
    };
    setMessages((prev) => [...prev, userMsg]);

    const q = queryText.toLowerCase();

    // Call backend API /api/agent/chat if available, otherwise analyze real props
    let botReply = {
      id: `a-${Date.now()}`,
      role: "assistant",
      timestamp: new Date().toLocaleTimeString("id-ID", { hour: "2-digit", minute: "2-digit" }),
      content: "",
      actionCards: [],
    };

    try {
      const serverRes = await fetchStoreApi("/agent/chat", {
        method: "POST",
        body: JSON.stringify({ message: queryText, role: userRole }),
      });

      if (serverRes?.success && serverRes.data) {
        botReply.content = sanitizeAgentText(serverRes.data.content);
        botReply.actionCards = mapActionCards(serverRes.data.actionCards || []);
        setMessages((prev) => [...prev, botReply]);
        setIsProcessing(false);
        return;
      }
    } catch {
      // koneksi server /api/agent/chat gagal — jangan pernah tampilkan angka fiktif
    }

    botReply.content =
      "Koneksi ke Server Asisten Admin (/api/agent/chat) Terputus\n\n" +
      "Untuk menjaga integritas data pabrik dan keuangan (Zero Hallucination), Asisten Admin tidak menampilkan angka perkiraan offline. " +
      "Pastikan Anda sudah login sebagai Owner/Admin dan koneksi API aktif, lalu kirim ulang pertanyaan Anda.";
    botReply.actionCards = [
      {
        id: "act-retry-agent",
        title: "Coba Kirim Ulang Query",
        description: "Sambungkan ulang ke database ERP melalui endpoint /api/agent/chat.",
        actionLabel: "Coba Lagi",
        onAction: () => handleExecuteTool(queryText),
      },
    ];

    setMessages((prev) => [...prev, botReply]);
    setIsProcessing(false);
  };

  const handleConfirmAgentAction = async (confirmToken) => {
    setIsProcessing(true);
    try {
      const res = await fetchStoreApi("/agent/confirm-action", {
        method: "POST",
        body: JSON.stringify({ confirmToken }),
      });
      setMessages((prev) => [
        ...prev,
        {
          id: `a-cfm-${Date.now()}`,
          role: "assistant",
          timestamp: new Date().toLocaleTimeString("id-ID", { hour: "2-digit", minute: "2-digit" }),
          content: sanitizeAgentText(
            res?.success ? res.data?.content || "Tindakan berhasil dieksekusi." : res?.error || "Konfirmasi gagal diproses."
          ),
          actionCards: mapActionCards(res?.data?.actionCards || []),
        },
      ]);
    } catch (err) {
      setMessages((prev) => [
        ...prev,
        {
          id: `a-cfme-${Date.now()}`,
          role: "assistant",
          timestamp: new Date().toLocaleTimeString("id-ID", { hour: "2-digit", minute: "2-digit" }),
          content: `Gagal mengeksekusi konfirmasi: ${err?.message || "Koneksi terputus."}`,
          actionCards: [],
        },
      ]);
    } finally {
      setIsProcessing(false);
    }
  };

  const mapActionCards = (cards = []) =>
    cards.map((card) => ({
      ...card,
      onAction: () => {
        if (card.type === "CONFIRM_AGENT_ACTION" && card.confirmToken) {
          handleConfirmAgentAction(card.confirmToken);
          return;
        }
        if (card.type === "COPY" && card.copyText) {
          navigator.clipboard?.writeText(card.copyText);
          return;
        }
        if (card.type === "WA" && card.waText) {
          window.open(`https://wa.me/?text=${encodeURIComponent(card.waText)}`, "_blank", "noopener,noreferrer");
          return;
        }
        if (card.type === "APPROVAL_GATE") {
          setApprovalModal({
            title: card.approvalTitle || card.title,
            description: card.approvalDescription || card.description,
            onApprove: () => {
              if (card.tab) onNavigateTab(card.tab);
              onClose();
            },
          });
          return;
        }
        if (card.tab) {
          onNavigateTab(card.tab);
          onClose();
        }
      },
    }));

  const handleAttachFile = async (e) => {
    const file = e.target.files?.[0];
    e.target.value = "";
    if (!file || isProcessing) return;
    setIsProcessing(true);
    const caption = inputValue.trim();
    setInputValue("");
    const timeNow = new Date().toLocaleTimeString("id-ID", { hour: "2-digit", minute: "2-digit" });
    setMessages((prev) => [
      ...prev,
      {
        id: `u-file-${Date.now()}`,
        role: "user",
        timestamp: timeNow,
        content: caption ? `Lampiran: ${file.name}\n${caption}` : `Lampiran: ${file.name}`,
      },
    ]);
    try {
      const base64 = await new Promise((resolve, reject) => {
        const reader = new FileReader();
        reader.onload = () => resolve(String(reader.result || ""));
        reader.onerror = reject;
        reader.readAsDataURL(file);
      });
      const res = await fetchStoreApi("/agent/upload", {
        method: "POST",
        body: JSON.stringify({
          fileName: file.name,
          mimeType: file.type,
          base64,
          caption,
        }),
      });
      setMessages((prev) => [
        ...prev,
        {
          id: `a-file-${Date.now()}`,
          role: "assistant",
          timestamp: new Date().toLocaleTimeString("id-ID", { hour: "2-digit", minute: "2-digit" }),
          content: sanitizeAgentText(
            res?.success ? res.data?.content || "File berhasil diproses." : res?.error || "Gagal memproses file."
          ),
          actionCards: mapActionCards(res?.data?.actionCards || []),
        },
      ]);
    } catch (err) {
      setMessages((prev) => [
        ...prev,
        {
          id: `a-ferr-${Date.now()}`,
          role: "assistant",
          timestamp: new Date().toLocaleTimeString("id-ID", { hour: "2-digit", minute: "2-digit" }),
          content: `Gagal mengunggah file ${file.name}: ${err?.message || "Periksa koneksi server."}`,
          actionCards: [],
        },
      ]);
    } finally {
      setIsProcessing(false);
    }
  };

  const handleSendMessage = (e) => {
    e.preventDefault();
    if (!inputValue.trim() || isProcessing) return;
    const text = inputValue.trim();
    setInputValue("");
    handleExecuteTool(text);
  };

  return (
    <div className="fixed inset-0 z-50 overflow-hidden bg-black/40 backdrop-blur-xs flex justify-end animate-fade-in">
      <div className="w-full max-w-xl bg-white h-full flex flex-col shadow-[0_8px_24px_rgba(17,24,39,0.08)] border-l border-[#E5E7EB]">
        {/* Header */}
        <div className="px-5 py-4 border-b border-[#E5E7EB] flex items-center justify-between bg-white">
          <div className="flex items-center gap-3">
            <div className="w-9 h-9 rounded-full bg-[#8E0E24] text-white flex items-center justify-center shrink-0 shadow-xs">
              <Sparkles size={18} />
            </div>
            <div>
              <div className="flex items-center gap-2">
                <h3 className="text-sm font-bold text-[#111827]">Asisten Admin IndoPack</h3>
                <span className="px-2 py-0.5 rounded-full text-[10px] font-bold bg-[#FDF2F4] text-[#8E0E24] border border-[#F5C2C7]">
                  Zona B · Terverifikasi
                </span>
              </div>
              <p className="text-[11px] text-[#6B7280]">
                AI Agent ERP terhubung ke database langsung &amp; mesin rotary
              </p>
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            className="p-1.5 rounded-full text-[#6B7280] hover:text-[#111827] hover:bg-[#F3F4F6] transition-colors cursor-pointer"
          >
            <X size={18} />
          </button>
        </div>

        {/* Quick Chips Bar */}
        <div className="px-5 py-2.5 bg-[#F9FAFB] border-b border-[#E5E7EB] flex items-center gap-1.5 overflow-x-auto no-scrollbar">
          {QUICK_CHIPS.map((chip) => (
            <button
              key={chip.id}
              type="button"
              disabled={isProcessing}
              onClick={() => handleExecuteTool(chip.label)}
              className="inline-flex items-center gap-1.5 text-[11.5px] font-semibold px-3 py-1 rounded-full bg-white hover:bg-[#FDF2F4] text-[#374151] hover:text-[#8E0E24] border border-[#E5E7EB] whitespace-nowrap transition-colors cursor-pointer shrink-0 disabled:opacity-50"
            >
              <QuickChipIcon kind={chip.icon} />
              <span>{chip.label}</span>
            </button>
          ))}
        </div>

        {/* Messages Stream */}
        <div className="flex-1 overflow-y-auto p-5 space-y-4 bg-[#F5F6F8]">
          {messages.map((m) => {
            const isUser = m.role === "user";
            return (
              <div
                key={m.id}
                className={`flex flex-col ${isUser ? "items-end pr-4 mr-1" : "items-start"}`}
              >
                <div
                  className={`max-w-[88%] rounded-[16px] p-4 text-xs leading-relaxed ${
                    isUser
                      ? "bg-[#8E0E24] text-white rounded-br-xs shadow-sm font-medium"
                      : "bg-white text-[#111827] border border-[#E5E7EB] rounded-bl-xs shadow-xs"
                  }`}
                >
                  <div className="whitespace-pre-wrap font-sans">{sanitizeAgentText(m.content)}</div>

                  {/* Action Cards (Tool Output) */}
                  {m.actionCards && m.actionCards.length > 0 && (
                    <div className="mt-3 pt-3 border-t border-[#E5E7EB] space-y-2">
                      {m.actionCards.map((act) => (
                        <div
                          key={act.id}
                          className="p-3 rounded-xl bg-[#F9FAFB] border border-[#E5E7EB] flex items-center justify-between gap-3"
                        >
                          <div className="min-w-0 flex-1">
                            <div className="text-[12px] font-bold text-[#111827] truncate">
                              {act.title}
                            </div>
                            <div className="text-[11px] text-[#6B7280] truncate mt-0.5">
                              {act.description}
                            </div>
                          </div>
                          <button
                            type="button"
                            onClick={act.onAction}
                            className="px-3 py-1.5 rounded-lg bg-[#8E0E24] hover:bg-[#760B1E] text-white text-[11px] font-bold shrink-0 transition-colors cursor-pointer flex items-center gap-1"
                          >
                            <span>{act.actionLabel}</span>
                            <ArrowRight size={12} />
                          </button>
                        </div>
                      ))}
                    </div>
                  )}
                </div>
                <span className="text-[10px] text-[#9CA3AF] px-1 mt-1 tabular-nums">
                  {m.timestamp}
                </span>
              </div>
            );
          })}

          {isProcessing && (
            <div className="flex items-center gap-2 p-3 bg-white rounded-xl border border-[#E5E7EB] text-xs text-[#6B7280] w-fit animate-pulse">
              <Sparkles size={14} className="text-[#8E0E24] animate-spin" />
              <span>Asisten sedang mengecek data ERP &amp; jadwal mesin...</span>
            </div>
          )}
          <div ref={messagesEndRef} />
        </div>

        {/* Input Bar */}
        <form
          onSubmit={handleSendMessage}
          className="p-4 bg-white border-t border-[#E5E7EB] flex items-center gap-2"
        >
          <input
            ref={fileInputRef}
            type="file"
            accept=".xlsx,.xls,.csv,.jpg,.jpeg,.png,.webp"
            className="hidden"
            onChange={handleAttachFile}
          />
          <button
            type="button"
            disabled={isProcessing}
            onClick={() => fileInputRef.current?.click()}
            title="Lampirkan Excel Pembukuan/Stok, Mutasi Bank (.csv/.xlsx), atau Foto Bukti Transfer"
            className="w-10 h-10 rounded-full bg-[#F9FAFB] hover:bg-[#FDF2F4] border border-[#E5E7EB] text-[#4B5563] hover:text-[#8E0E24] flex items-center justify-center shrink-0 transition-colors cursor-pointer disabled:opacity-50"
          >
            <Paperclip size={16} />
          </button>
          <input
            type="text"
            value={inputValue}
            onChange={(e) => setInputValue(e.target.value)}
            disabled={isProcessing}
            placeholder="Tanya stok, rekonsiliasi saldo, atau lampirkan Excel/foto struk..."
            className="flex-1 bg-[#F9FAFB] border border-[#E5E7EB] rounded-full px-4 py-2.5 text-xs text-[#111827] placeholder:text-[#9CA3AF] focus:outline-none focus:ring-1 focus:ring-[#8E0E24] focus:bg-white"
          />
          <button
            type="submit"
            disabled={!inputValue.trim() || isProcessing}
            className="w-10 h-10 rounded-full bg-[#8E0E24] hover:bg-[#760B1E] disabled:bg-[#D1D5DB] text-white flex items-center justify-center shrink-0 transition-colors cursor-pointer shadow-sm"
          >
            <Send size={15} />
          </button>
        </form>
      </div>

      {/* Approval Gate Modal */}
      {approvalModal && (
        <div className="fixed inset-0 z-60 flex items-center justify-center p-4 bg-black/50 backdrop-blur-xs">
          <div className="bg-white rounded-[16px] max-w-md w-full p-6 border border-[#E5E7EB] shadow-[0_8px_24px_rgba(17,24,39,0.08)] space-y-4">
            <div className="flex items-start gap-3">
              <div className="p-2.5 rounded-xl bg-[#FDF2F4] text-[#8E0E24] shrink-0">
                <AlertTriangle size={22} />
              </div>
              <div>
                <h3 className="text-sm font-bold text-[#111827]">{approvalModal.title}</h3>
                <p className="text-xs text-[#4B5563] mt-1 leading-relaxed">
                  {approvalModal.description}
                </p>
                <div className="mt-2 p-2 rounded-lg bg-[#F9FAFB] text-[11px] text-[#6B7280] flex items-center gap-1.5">
                  <ShieldCheck size={13} className="shrink-0 text-[#8E0E24]" />
                  <span><strong>Approval Gate:</strong> Transaksi atau pesan tidak akan dikirim sebelum Anda mengonfirmasi tindakan ini.</span>
                </div>
              </div>
            </div>

            <div className="flex items-center justify-end gap-2.5 pt-2 border-t border-[#E5E7EB]">
              <button
                type="button"
                onClick={() => setApprovalModal(null)}
                className="px-4 py-2 rounded-lg border border-[#E5E7EB] text-xs font-semibold text-[#4B5563] hover:bg-[#F3F4F6] cursor-pointer"
              >
                Batal
              </button>
              <button
                type="button"
                onClick={() => {
                  approvalModal.onApprove();
                  setApprovalModal(null);
                }}
                className="px-4 py-2 rounded-lg bg-[#8E0E24] hover:bg-[#760B1E] text-white text-xs font-bold transition-colors cursor-pointer"
              >
                Konfirmasi &amp; Eksekusi
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
