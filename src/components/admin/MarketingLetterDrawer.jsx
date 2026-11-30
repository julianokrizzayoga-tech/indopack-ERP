import { useState, useEffect, useMemo } from "react";
import {
  FileText,
  Plus,
  Trash2,
  Printer,
  Copy,
  Send,
  CheckCircle2,
  ArrowRight,
  Package,
  Building2,
} from "lucide-react";
import SlideOverDrawer from "../shared/SlideOverDrawer";
import IndoDateInput from "../shared/IndoDateInput";
import { fetchStoreApi } from "../../utils/api";

const SABLON_OPTIONS = [
  "Polos (Tanpa Sablon)",
  "Sablon 1 Warna",
  "Sablon 2 Warna",
  "Sablon 3 Warna",
  "Printing Full Color",
];

const MOQ_OPTIONS = ["500 pcs", "1.000 pcs", "2.000 pcs", "5.000 pcs"];
const LEAD_TIME_OPTIONS = [
  "Ready Stock (1–2 Hari Kerja)",
  "3–5 Hari Kerja",
  "3–7 Hari Kerja",
  "7–14 Hari Kerja",
];
const TERMIN_OPTIONS = [
  "DP 50% (Sisa Lunas Sebelum Kirim)",
  "COD / Lunas Sebelum Pengiriman",
  "Tempo 7 Hari (Kontrak B2B)",
  "Tempo 14 Hari (Kontrak B2B)",
  "Tempo 30 Hari (Kontrak B2B)",
];

export function generateNomorSph(seq = 1) {
  const now = new Date();
  const mm = String(now.getMonth() + 1).padStart(2, "0");
  const yy = String(now.getFullYear() % 100).padStart(2, "0");
  const xxxx = String(seq).padStart(4, "0");
  return `SPH/IPL/${mm}/${yy}/${xxxx}`;
}

function getOfficialBankLabel() {
  try {
    const rawPrimary = localStorage.getItem("indopack_primary_bank");
    if (rawPrimary) {
      const b = JSON.parse(rawPrimary);
      if (b && b.bankName && b.accountNumber) {
        return `${b.bankName} ${b.accountNumber} a.n. ${b.accountHolder || "PT IndoPack Lestari"}`;
      }
    }
  } catch {
    // ignore
  }
  return "Hubungi Admin Finance PT IndoPack Lestari untuk Rekening Resmi";
}

export default function MarketingLetterDrawer({
  open,
  onClose,
  initialRecipient = null,
  products = [],
  letterSequence = 1,
  onSavedLetter,
  onConvertedToInvoice,
}) {
  const [templateType, setTemplateType] = useState("QUOTATION"); // "QUOTATION" | "INTRO"
  const [nomorSurat, setNomorSurat] = useState(() => generateNomorSph(letterSequence));
  const [tanggalSurat, setTanggalSurat] = useState(() => new Date().toISOString().slice(0, 10));
  const [companyName, setCompanyName] = useState("");
  const [picName, setPicName] = useState("");
  const [phone, setPhone] = useState("");
  const [address, setAddress] = useState("");
  const [moq, setMoq] = useState("1.000 pcs");
  const [leadTime, setLeadTime] = useState("3–7 Hari Kerja");
  const [termin, setTermin] = useState("DP 50% (Sisa Lunas Sebelum Kirim)");
  const [catatanKhusus, setCatatanKhusus] = useState(
    "Gratis pembuatan desain mockup logo 3D & sampel fisik cup sebelum produksi massal."
  );
  const [items, setItems] = useState([
    {
      bodySku: "Cup PP Injection 16 oz (Oval)",
      lidSku: "Lid Sealer / Flat Lid 92mm",
      sablon: "Sablon 1 Warna",
      qty: 1000,
      unitPrice: 650,
    },
  ]);
  const [copiedWa, setCopiedWa] = useState(false);
  const [converting, setConverting] = useState(false);

  const cupOptions = useMemo(() => {
    const list = (products || []).filter(
      (p) =>
        !String(p.category || "").toLowerCase().includes("lid") &&
        !String(p.name || "").toLowerCase().includes("tutup")
    );
    return list;
  }, [products]);

  const lidOptions = useMemo(() => {
    const list = (products || []).filter(
      (p) =>
        String(p.category || "").toLowerCase().includes("lid") ||
        String(p.name || "").toLowerCase().includes("tutup") ||
        String(p.name || "").toLowerCase().includes("lid")
    );
    return list;
  }, [products]);

  useEffect(() => {
    if (!open) return;
    setNomorSurat(generateNomorSph(letterSequence));
    setTanggalSurat(new Date().toISOString().slice(0, 10));
    setCompanyName(
      initialRecipient?.businessName || initialRecipient?.name || ""
    );
    setPicName(initialRecipient?.name || "");
    setPhone(initialRecipient?.phone || "");
    setAddress(initialRecipient?.address || "");
    if (cupOptions.length > 0) {
      const firstCup = cupOptions[0];
      const firstLid = lidOptions[0];
      setItems([
        {
          bodySku: firstCup.name || "Cup PP Injection 16 oz",
          lidSku: firstLid ? firstLid.name : "Tanpa Tutup (Body Only)",
          sablon: "Sablon 1 Warna",
          qty: 1000,
          unitPrice: Number(firstCup.price || firstCup.hargaJual || 650) || 650,
        },
      ]);
    }
  }, [open, initialRecipient, letterSequence, cupOptions, lidOptions]);

  const totalPenawaran = useMemo(
    () =>
      items.reduce(
        (sum, it) => sum + (Number(it.qty) || 0) * (Number(it.unitPrice) || 0),
        0
      ),
    [items]
  );

  const handleAddRow = () => {
    const defaultCup = cupOptions[0]?.name || "Cup PP Oval 14 oz";
    const defaultPrice = Number(cupOptions[0]?.price || 600) || 600;
    setItems((prev) => [
      ...prev,
      {
        bodySku: defaultCup,
        lidSku: "Tanpa Tutup (Body Only)",
        sablon: "Sablon 1 Warna",
        qty: 1000,
        unitPrice: defaultPrice,
      },
    ]);
  };

  const handleUpdateRow = (idx, patch) => {
    setItems((prev) =>
      prev.map((row, i) => (i === idx ? { ...row, ...patch } : row))
    );
  };

  const handleRemoveRow = (idx) => {
    setItems((prev) => (prev.length <= 1 ? prev : prev.filter((_, i) => i !== idx)));
  };

  const buildLetterRecord = (actionLabel = "Draft") => ({
    id: `SPH-${Date.now()}`,
    nomorSurat,
    tanggalSurat,
    templateType,
    customerId: initialRecipient?.id || null,
    companyName: companyName.trim() || "Calon Mitra B2B",
    picName: picName.trim() || "-",
    phone: phone.trim() || "-",
    address: address.trim() || "Indonesia",
    moq,
    leadTime,
    termin,
    catatanKhusus,
    items: items.map((it) => ({
      ...it,
      bundlingLabel:
        !it.lidSku || it.lidSku === "Tanpa Tutup (Body Only)"
          ? it.bodySku
          : `${it.bodySku} + ${it.lidSku}`,
      subtotal: (Number(it.qty) || 0) * (Number(it.unitPrice) || 0),
    })),
    totalPenawaran,
    status: actionLabel,
    createdAt: new Date().toISOString(),
  });

  const buildWhatsAppText = () => {
    const rec = buildLetterRecord();
    const bankInfo = getOfficialBankLabel();
    const lines = [];
    if (templateType === "INTRO") {
      lines.push("*SURAT PERKENALAN & KATALOG KEMASAN B2B — PT INDOPACK LESTARI*");
      lines.push(`No. Surat: *${rec.nomorSurat}*`);
      lines.push(`Tanggal: ${rec.tanggalSurat}`);
      lines.push("");
      lines.push(
        `Halo *${rec.companyName}*${rec.picName && rec.picName !== "-" ? ` (u.p. ${rec.picName})` : ""},`
      );
      lines.push(
        "Perkenalkan kami dari *PT IndoPack Lestari*, pabrik & pusat produksi kemasan minuman custom (Cup PP, PET, Paper Cup & Lid) untuk jaringan coffee shop, teh, dan F&B di seluruh Indonesia."
      );
    } else {
      lines.push("*SURAT PENAWARAN HARGA RESMI (QUOTATION) — PT INDOPACK LESTARI*");
      lines.push(`No. Penawaran: *${rec.nomorSurat}*`);
      lines.push(`Tanggal: ${rec.tanggalSurat}`);
      lines.push("");
      lines.push(
        `Kepada Yth. *${rec.companyName}*${rec.picName && rec.picName !== "-" ? ` (u.p. ${rec.picName})` : ""},`
      );
      lines.push(
        "Berikut rincian penawaran harga kemasan cup beserta opsi bundling Body + Tutup:"
      );
    }
    lines.push("");
    rec.items.forEach((it, idx) => {
      lines.push(
        `${idx + 1}. *${it.bundlingLabel}* (${it.sablon})`
      );
      lines.push(
        `   • Qty: ${Number(it.qty).toLocaleString("id-ID")} pcs × Rp ${Number(it.unitPrice).toLocaleString("id-ID")} = *Rp ${Number(it.subtotal).toLocaleString("id-ID")}*`
      );
    });
    lines.push("");
    lines.push(`*Total Estimasi Paket: Rp ${rec.totalPenawaran.toLocaleString("id-ID")}*`);
    lines.push(`• Minimum Order (MOQ): ${rec.moq}`);
    lines.push(`• Estimasi Waktu Produksi: ${rec.leadTime}`);
    lines.push(`• Syarat Pembayaran: ${rec.termin}`);
    lines.push(`• Rekening Resmi: ${bankInfo}`);
    if (rec.catatanKhusus) {
      lines.push(`• Fasilitas: ${rec.catatanKhusus}`);
    }
    lines.push("");
    lines.push(
      "Silakan balas pesan ini untuk klaim *Desain Mockup Logo Gratis* atau konfirmasi pemesanan. Terima kasih!"
    );
    return lines.join("\n");
  };

  const handlePrintPdf = () => {
    const rec = buildLetterRecord("PDF Terbit");
    onSavedLetter?.(rec);
    const bankInfo = getOfficialBankLabel();
    const isIntro = templateType === "INTRO";
    const rowsHtml = rec.items
      .map(
        (it, idx) => `
        <tr>
          <td style="text-align:center;">${idx + 1}</td>
          <td>
            <div style="font-weight:700;color:#111827;">${it.bundlingLabel}</div>
            <div style="font-size:11px;color:#6B7280;">Spesifikasi: ${it.sablon} · MOQ ${rec.moq}</div>
          </td>
          <td style="text-align:right;font-variant-numeric:tabular-nums;">${Number(it.qty).toLocaleString("id-ID")} pcs</td>
          <td style="text-align:right;font-variant-numeric:tabular-nums;">Rp ${Number(it.unitPrice).toLocaleString("id-ID")}</td>
          <td style="text-align:right;font-weight:700;font-variant-numeric:tabular-nums;">Rp ${Number(it.subtotal).toLocaleString("id-ID")}</td>
        </tr>`
      )
      .join("");

    const html = `<!DOCTYPE html>
<html lang="id">
<head>
  <meta charset="UTF-8" />
  <title>${rec.nomorSurat} - ${rec.companyName}</title>
  <style>
    @page { size: A4; margin: 16mm; }
    body { font-family: 'Plus Jakarta Sans', 'Segoe UI', Arial, sans-serif; color: #111827; font-size: 12px; line-height: 1.5; margin: 0; }
    .header { display: flex; align-items: center; justify-content: space-between; border-bottom: 3px solid #8E0E24; padding-bottom: 12px; margin-bottom: 16px; }
    .brand-left { display: flex; align-items: center; gap: 14px; }
    .logo { width: 58px; height: 58px; border-radius: 50%; object-fit: cover; }
    .company-title { font-size: 18px; font-weight: 800; color: #8E0E24; letter-spacing: 0.4px; margin: 0; }
    .company-sub { font-size: 11px; color: #4B5563; margin: 2px 0 0 0; }
    .doc-badge { text-align: right; }
    .doc-type { display: inline-block; background: #8E0E24; color: #FFFFFF; font-weight: 800; font-size: 11px; padding: 5px 12px; border-radius: 6px; letter-spacing: 0.5px; }
    .doc-no { font-size: 12px; font-weight: 700; color: #111827; margin-top: 6px; }
    .meta-grid { display: grid; grid-template-columns: 1.2fr 1fr; gap: 14px; background: #F9FAFB; border: 1px solid #E5E7EB; border-radius: 10px; padding: 12px 14px; margin-bottom: 16px; }
    .meta-label { font-size: 10px; font-weight: 700; text-transform: uppercase; color: #6B7280; }
    .meta-val { font-size: 13px; font-weight: 700; color: #111827; margin-top: 2px; }
    table { width: 100%; border-collapse: collapse; margin-top: 10px; margin-bottom: 16px; }
    th { background: #F3F4F6; color: #111827; font-weight: 700; font-size: 11px; text-transform: uppercase; padding: 9px 10px; border: 1px solid #D1D5DB; text-align: left; }
    td { padding: 9px 10px; border: 1px solid #E5E7EB; font-size: 12px; vertical-align: top; }
    .total-bar { display: flex; justify-content: flex-end; margin-bottom: 16px; }
    .total-box { width: 280px; background: #FDF2F4; border: 1px solid #F5C2C7; border-radius: 10px; padding: 10px 14px; display: flex; justify-content: space-between; align-items: center; }
    .terms-box { background: #F9FAFB; border: 1px solid #E5E7EB; border-radius: 10px; padding: 12px 14px; margin-bottom: 22px; font-size: 11.5px; }
    .sig-row { display: flex; justify-content: space-between; align-items: flex-end; margin-top: 28px; }
    .stamp-box { border: 1.5px dashed #8E0E24; color: #8E0E24; font-weight: 700; font-size: 10px; padding: 8px 14px; border-radius: 8px; display: inline-block; margin: 10px 0; }
  </style>
</head>
<body>
  <div class="header">
    <div class="brand-left">
      <img src="/logo-indopack.png" alt="IndoPack Lestari" class="logo" onerror="this.style.display='none'" />
      <div>
        <h1 class="company-title">PT INDOPACK LESTARI</h1>
        <p class="company-sub">Pabrik Cetak &amp; Sablon Kemasan Cup Minuman B2B (PP, PET, Paper Cup &amp; Lid)</p>
        <p class="company-sub">Jln. Edelweis Blok KA No. 27 Bumi Indah Tahap 5, Pasar Kemis, Kab. Tangerang 15560 · Telp/WA: 0813-1642-6595</p>
      </div>
    </div>
    <div class="doc-badge">
      <div class="doc-type">${isIntro ? "SURAT PERKENALAN & KATALOG B2B" : "SURAT PENAWARAN HARGA (QUOTATION)"}</div>
      <div class="doc-no">No: ${rec.nomorSurat}</div>
      <div style="font-size:11px;color:#6B7280;">Tanggal: ${rec.tanggalSurat}</div>
    </div>
  </div>

  <div class="meta-grid">
    <div>
      <div class="meta-label">Kepada Yth. Mitra B2B</div>
      <div class="meta-val">${rec.companyName}</div>
      <div style="font-size:12px;color:#374151;">u.p. ${rec.picName} · WhatsApp: ${rec.phone}</div>
      <div style="font-size:11.5px;color:#6B7280;">Alamat: ${rec.address}</div>
    </div>
    <div>
      <div class="meta-label">Ringkasan Ketentuan</div>
      <div style="font-size:11.5px;margin-top:4px;"><b>MOQ:</b> ${rec.moq}</div>
      <div style="font-size:11.5px;"><b>Estimasi Produksi:</b> ${rec.leadTime}</div>
      <div style="font-size:11.5px;"><b>Termin Pembayaran:</b> ${rec.termin}</div>
    </div>
  </div>

  <p style="margin:0 0 8px 0;">
    Dengan hormat,<br/>
    ${
      isIntro
        ? `Perkenalkan kami dari <b>PT IndoPack Lestari</b>, mitra manufaktur dan cetak sablon kemasan minuman untuk jaringan outlet kopi, teh, dan F&amp;B. Berikut kami lampirkan daftar katalog produk unggulan beserta paket harga bundling <b>Body Cup + Tutup (Lid)</b>:`
        : `Terima kasih atas ketertarikan Anda terhadap produk kemasan <b>PT IndoPack Lestari</b>. Bersama surat ini kami sampaikan penawaran harga resmi beserta rincian paket bundling <b>Body Cup + Tutup (Lid)</b>:`
    }
  </p>

  <table>
    <thead>
      <tr>
        <th style="width:36px;text-align:center;">No</th>
        <th>Deskripsi SKU &amp; Bundling (Body + Tutup)</th>
        <th style="width:105px;text-align:right;">Kuantitas</th>
        <th style="width:115px;text-align:right;">Harga Satuan</th>
        <th style="width:130px;text-align:right;">Total Harga</th>
      </tr>
    </thead>
    <tbody>
      ${rowsHtml}
    </tbody>
  </table>

  <div class="total-bar">
    <div class="total-box">
      <span style="font-size:12px;font-weight:700;color:#8E0E24;">TOTAL PENAWARAN</span>
      <span style="font-size:15px;font-weight:800;color:#8E0E24;">Rp ${rec.totalPenawaran.toLocaleString("id-ID")}</span>
    </div>
  </div>

  <div class="terms-box">
    <div style="font-weight:800;color:#8E0E24;margin-bottom:4px;">SYARAT &amp; KETENTUAN PEMESANAN:</div>
    <ol style="margin:0;padding-left:18px;">
      <li>Minimum Order Quantity (MOQ): <b>${rec.moq}</b> per ukuran/desain.</li>
      <li>Estimasi waktu pengerjaan produksi: <b>${rec.leadTime}</b> sejak desain mockup disetujui dan pembayaran diterima.</li>
      <li>Syarat pembayaran (Term of Payment): <b>${rec.termin}</b>.</li>
      <li>Pembayaran resmi hanya melalui rekening: <b>${bankInfo}</b>.</li>
      <li>Catatan Tambahan: ${rec.catatanKhusus || "-"}</li>
    </ol>
  </div>

  <div class="sig-row">
    <div style="max-width:55%;font-size:11px;color:#4B5563;">
      <b>Konfirmasi Persetujuan (Deal):</b><br/>
      Penawaran ini berlaku selama 14 hari kalender. Silakan hubungi tim Marketing kami untuk pembuatan mockup logo 3D gratis dan penerbitan Proforma Invoice.
    </div>
    <div style="text-align:center;min-width:200px;">
      <div style="font-size:11.5px;">Tangerang, ${rec.tanggalSurat}</div>
      <div style="font-size:11.5px;font-weight:700;">Hormat kami, PT IndoPack Lestari</div>
      <div class="stamp-box">STEMPEL RESMI &amp; TTD<br/>PT INDOPACK LESTARI</div>
      <div style="font-weight:800;text-decoration:underline;font-size:12px;">Divisi Marketing &amp; Commercial B2B</div>
    </div>
  </div>
  <script>window.onload = () => { window.print(); };</script>
</body>
</html>`;

    const win = window.open("", "_blank", "width=920,height=780");
    if (win) {
      win.document.open();
      win.document.write(html);
      win.document.close();
    }
  };

  const handleCopyWa = async () => {
    const text = buildWhatsAppText();
    const rec = buildLetterRecord("Teks WA Disalin");
    onSavedLetter?.(rec);
    try {
      await navigator.clipboard.writeText(text);
      setCopiedWa(true);
      setTimeout(() => setCopiedWa(false), 2500);
    } catch {
      // ignore
    }
  };

  const handleSendWa = () => {
    const text = buildWhatsAppText();
    const rec = buildLetterRecord("Dikirim via WA");
    onSavedLetter?.(rec);
    const cleanPhone = String(phone || "")
      .replace(/[^0-9]/g, "")
      .replace(/^0/, "62");
    const targetUrl = cleanPhone
      ? `https://wa.me/${cleanPhone}?text=${encodeURIComponent(text)}`
      : `https://wa.me/?text=${encodeURIComponent(text)}`;
    window.open(targetUrl, "_blank", "noopener,noreferrer");
  };

  const handleConvertDealToDraftInvoice = async () => {
    if (!companyName.trim() && !picName.trim()) return;
    setConverting(true);
    try {
      let customerId = initialRecipient?.id || null;
      if (!customerId) {
        const custRes = await fetchStoreApi("/customers", {
          method: "POST",
          body: JSON.stringify({
            name: picName.trim() || companyName.trim(),
            businessName: companyName.trim() || picName.trim(),
            phone: phone.trim(),
            address: address.trim(),
            terminDefault: termin.toLowerCase().includes("tempo") ? "tempo14" : "dp",
            batasKredit: 0,
            bolehTanpaDp: false,
          }),
        });
        if (custRes?.data?.id) {
          customerId = custRes.data.id;
        }
      }

      const rec = buildLetterRecord("Deal -> Draft Invoice");
      const nomorInvoice = `INV-SPH-${Date.now().toString().slice(-6)}`;
      const invoicePayload = {
        id: nomorInvoice,
        nomorInvoice,
        customerId,
        customerName: picName.trim() || companyName.trim(),
        customerBusiness: companyName.trim(),
        customerPhone: phone.trim(),
        customerAddress: address.trim(),
        tanggal: tanggalSurat,
        status: "Draft",
        statusPesanan: "Draft",
        statusPembayaran: "Belum Bayar",
        jenisPesanan: items.some((i) => !i.sablon.toLowerCase().includes("polos"))
          ? "Sablon"
          : "Polos",
        totalAmount: totalPenawaran,
        grandTotal: totalPenawaran,
        paidAmount: 0,
        sisaTagihan: totalPenawaran,
        catatan: `Konversi 1-Klik dari Surat Penawaran ${rec.nomorSurat} (${rec.termin})`,
        items: rec.items.map((it, idx) => ({
          id: `${nomorInvoice}-IT-${idx + 1}`,
          name: `${it.bundlingLabel} (${it.sablon})`,
          qty: Number(it.qty) || 1000,
          price: Number(it.unitPrice) || 0,
          subtotal: Number(it.subtotal) || 0,
        })),
      };

      await fetchStoreApi("/invoices", {
        method: "POST",
        body: JSON.stringify(invoicePayload),
      });

      onSavedLetter?.(rec);
      onConvertedToInvoice?.(invoicePayload);
      onClose?.();
    } finally {
      setConverting(false);
    }
  };

  return (
    <SlideOverDrawer
      open={open}
      onClose={onClose}
      title="Generator Surat Marketing & Penawaran B2B"
      subtitle={`Nomor Otomatis: ${nomorSurat} · Output PDF Resmi & WhatsApp`}
      widthClass="max-w-3xl"
    >
      <div className="space-y-4">
        {/* PILIHAN TEMPLATE SURAT */}
        <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5 p-1.5 rounded-2xl bg-[#F3F4F6] border border-[#E5E7EB]">
          <button
            type="button"
            onClick={() => setTemplateType("QUOTATION")}
            className={`py-2.5 px-3.5 rounded-xl text-xs font-bold text-left transition cursor-pointer ${
              templateType === "QUOTATION"
                ? "bg-[#8E0E24] text-white shadow-sm"
                : "text-[#374151] hover:bg-white/60"
            }`}
          >
            <div>1. Surat Penawaran Harga Resmi (Quotation)</div>
            <div className={`text-[10px] font-normal mt-0.5 ${templateType === "QUOTATION" ? "text-white/85" : "text-[#6B7280]"}`}>
              Multi-SKU Bundling Body + Tutup, MOQ, Lead Time &amp; Termin
            </div>
          </button>
          <button
            type="button"
            onClick={() => setTemplateType("INTRO")}
            className={`py-2.5 px-3.5 rounded-xl text-xs font-bold text-left transition cursor-pointer ${
              templateType === "INTRO"
                ? "bg-[#8E0E24] text-white shadow-sm"
                : "text-[#374151] hover:bg-white/60"
            }`}
          >
            <div>2. Surat Perkenalan &amp; Katalog Produk B2B</div>
            <div className={`text-[10px] font-normal mt-0.5 ${templateType === "INTRO" ? "text-white/85" : "text-[#6B7280]"}`}>
              Company Introduction untuk prospek outlet kopi / teh / F&amp;B baru
            </div>
          </button>
        </div>

        {/* IDENTITAS SURAT & PENERIMA */}
        <div className="p-4 rounded-2xl bg-[#F9FAFB] border border-[#E5E7EB] space-y-3">
          <div className="flex items-center justify-between">
            <span className="text-xs font-bold text-[#111827] flex items-center gap-1.5">
              <Building2 size={14} className="text-[#8E0E24]" /> Identitas Penerima &amp; Nomor Surat
            </span>
            <span className="text-[11px] font-bold text-[#8E0E24] bg-[#FDF2F4] px-2.5 py-0.5 rounded-full">
              {nomorSurat}
            </span>
          </div>
          <div className="grid grid-cols-1 sm:grid-cols-3 gap-2.5">
            <div>
              <label className="block text-[11px] font-semibold text-[#6B7280] mb-1">
                Nomor Surat Resmi (SPH)
              </label>
              <input
                className="bento-input text-xs font-bold"
                value={nomorSurat}
                onChange={(e) => setNomorSurat(e.target.value)}
              />
            </div>
            <div>
              <label className="block text-[11px] font-semibold text-[#6B7280] mb-1">
                Tanggal Surat
              </label>
              <IndoDateInput
                size="sm"
                value={tanggalSurat}
                onChange={(iso) => setTanggalSurat(iso)}
                ariaLabel="Tanggal Surat"
              />
            </div>
            <div>
              <label className="block text-[11px] font-semibold text-[#6B7280] mb-1">
                Nama Brand / Perusahaan *
              </label>
              <input
                className="bento-input text-xs"
                placeholder="Contoh: Kopi Senja Nusantara"
                value={companyName}
                onChange={(e) => setCompanyName(e.target.value)}
              />
            </div>
          </div>
          <div className="grid grid-cols-1 sm:grid-cols-3 gap-2.5">
            <div>
              <label className="block text-[11px] font-semibold text-[#6B7280] mb-1">
                Nama PIC / Purchasing
              </label>
              <input
                className="bento-input text-xs"
                placeholder="Nama Penerima"
                value={picName}
                onChange={(e) => setPicName(e.target.value)}
              />
            </div>
            <div>
              <label className="block text-[11px] font-semibold text-[#6B7280] mb-1">
                No. WhatsApp Tujuan
              </label>
              <input
                className="bento-input text-xs"
                placeholder="0812xxxxxxxx"
                value={phone}
                onChange={(e) => setPhone(e.target.value)}
              />
            </div>
            <div>
              <label className="block text-[11px] font-semibold text-[#6B7280] mb-1">
                Alamat / Kota Tujuan
              </label>
              <input
                className="bento-input text-xs"
                placeholder="Kota / Alamat Outlet"
                value={address}
                onChange={(e) => setAddress(e.target.value)}
              />
            </div>
          </div>
        </div>

        {/* MULTI-SKU BUNDLING BODY + TUTUP */}
        <div className="p-4 rounded-2xl bg-white border border-[#E5E7EB] space-y-3">
          <div className="flex items-center justify-between">
            <div>
              <div className="text-xs font-bold text-[#111827] flex items-center gap-1.5">
                <Package size={14} className="text-[#8E0E24]" /> Tabel Produk &amp; Bundling (Body Cup + Tutup/Lid)
              </div>
              <div className="text-[11px] text-[#6B7280]">
                Pilih atau ketik SKU Body Cup beserta pasangan Tutup (polos maupun sablon custom)
              </div>
            </div>
            <button
              type="button"
              onClick={handleAddRow}
              className="inline-flex items-center gap-1 px-3 py-1.5 rounded-xl bg-[#FDF2F4] text-[#8E0E24] text-xs font-bold cursor-pointer"
            >
              <Plus size={13} /> Tambah Baris SKU
            </button>
          </div>

          <div className="space-y-2.5">
            {items.map((row, idx) => {
              const subtotal = (Number(row.qty) || 0) * (Number(row.unitPrice) || 0);
              return (
                <div
                  key={idx}
                  className="p-3 rounded-xl bg-[#F9FAFB] border border-[#E5E7EB] space-y-2"
                >
                  <div className="flex items-center justify-between">
                    <span className="text-[11px] font-bold text-[#8E0E24]">
                      Paket Bundling SKU #{idx + 1}
                    </span>
                    <div className="flex items-center gap-3">
                      <span className="text-xs font-extrabold text-[#111827] tabular-nums">
                        Subtotal: Rp {subtotal.toLocaleString("id-ID")}
                      </span>
                      {items.length > 1 && (
                        <button
                          type="button"
                          onClick={() => handleRemoveRow(idx)}
                          className="text-red-600 hover:text-red-700 cursor-pointer"
                        >
                          <Trash2 size={14} />
                        </button>
                      )}
                    </div>
                  </div>
                  <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
                    <div>
                      <label className="block text-[10px] font-semibold text-[#6B7280] mb-0.5">
                        SKU Body Cup
                      </label>
                      <input
                        list={`cup-list-${idx}`}
                        className="bento-input text-xs"
                        value={row.bodySku}
                        onChange={(e) =>
                          handleUpdateRow(idx, { bodySku: e.target.value })
                        }
                        placeholder="Pilih / ketik Body Cup"
                      />
                      <datalist id={`cup-list-${idx}`}>
                        {cupOptions.map((p) => (
                          <option key={p.id || p.name} value={p.name} />
                        ))}
                      </datalist>
                    </div>
                    <div>
                      <label className="block text-[10px] font-semibold text-[#6B7280] mb-0.5">
                        Pasangan Tutup / Lid (Bundling)
                      </label>
                      <input
                        list={`lid-list-${idx}`}
                        className="bento-input text-xs"
                        value={row.lidSku}
                        onChange={(e) =>
                          handleUpdateRow(idx, { lidSku: e.target.value })
                        }
                        placeholder="Tanpa Tutup / Flat Lid / Dome Lid"
                      />
                      <datalist id={`lid-list-${idx}`}>
                        <option value="Tanpa Tutup (Body Only)" />
                        <option value="Flat Lid 92mm (PET/PP)" />
                        <option value="Dome Lid 92mm" />
                        <option value="Strawless Lid 92mm" />
                        <option value="Lid Sealer Roll Polos / Custom" />
                        {lidOptions.map((l) => (
                          <option key={l.id || l.name} value={l.name} />
                        ))}
                      </datalist>
                    </div>
                  </div>
                  <div className="grid grid-cols-1 sm:grid-cols-3 gap-2">
                    <div>
                      <label className="block text-[10px] font-semibold text-[#6B7280] mb-0.5">
                        Opsi Cetak / Sablon
                      </label>
                      <select
                        className="bento-input text-xs"
                        value={row.sablon}
                        onChange={(e) =>
                          handleUpdateRow(idx, { sablon: e.target.value })
                        }
                      >
                        {SABLON_OPTIONS.map((opt) => (
                          <option key={opt} value={opt}>
                            {opt}
                          </option>
                        ))}
                      </select>
                    </div>
                    <div>
                      <label className="block text-[10px] font-semibold text-[#6B7280] mb-0.5">
                        Kuantitas Penawaran (pcs)
                      </label>
                      <input
                        type="number"
                        min={100}
                        step={100}
                        className="bento-input text-xs tabular-nums"
                        value={row.qty}
                        onChange={(e) =>
                          handleUpdateRow(idx, { qty: Number(e.target.value) || 0 })
                        }
                      />
                    </div>
                    <div>
                      <label className="block text-[10px] font-semibold text-[#6B7280] mb-0.5">
                        Harga Penawaran / pcs (Rp)
                      </label>
                      <input
                        type="number"
                        min={0}
                        className="bento-input text-xs tabular-nums"
                        value={row.unitPrice}
                        onChange={(e) =>
                          handleUpdateRow(idx, {
                            unitPrice: Number(e.target.value) || 0,
                          })
                        }
                      />
                    </div>
                  </div>
                </div>
              );
            })}
          </div>
        </div>

        {/* KETENTUAN MOQ, LEAD TIME & TERMIN */}
        <div className="p-4 rounded-2xl bg-[#F9FAFB] border border-[#E5E7EB] space-y-3">
          <div className="text-xs font-bold text-[#111827]">
            Ketentuan Produksi &amp; Syarat Pembayaran
          </div>
          <div className="grid grid-cols-1 sm:grid-cols-3 gap-2.5">
            <div>
              <label className="block text-[11px] font-semibold text-[#6B7280] mb-1">
                Minimum Order (MOQ)
              </label>
              <select
                className="bento-input text-xs"
                value={moq}
                onChange={(e) => setMoq(e.target.value)}
              >
                {MOQ_OPTIONS.map((m) => (
                  <option key={m} value={m}>
                    {m}
                  </option>
                ))}
              </select>
            </div>
            <div>
              <label className="block text-[11px] font-semibold text-[#6B7280] mb-1">
                Estimasi Waktu Produksi
              </label>
              <select
                className="bento-input text-xs"
                value={leadTime}
                onChange={(e) => setLeadTime(e.target.value)}
              >
                {LEAD_TIME_OPTIONS.map((lt) => (
                  <option key={lt} value={lt}>
                    {lt}
                  </option>
                ))}
              </select>
            </div>
            <div>
              <label className="block text-[11px] font-semibold text-[#6B7280] mb-1">
                Syarat Pembayaran (DP / Tempo)
              </label>
              <select
                className="bento-input text-xs"
                value={termin}
                onChange={(e) => setTermin(e.target.value)}
              >
                {TERMIN_OPTIONS.map((tm) => (
                  <option key={tm} value={tm}>
                    {tm}
                  </option>
                ))}
              </select>
            </div>
          </div>
          <div>
            <label className="block text-[11px] font-semibold text-[#6B7280] mb-1">
              Catatan / Fasilitas Tambahan
            </label>
            <input
              className="bento-input text-xs"
              value={catatanKhusus}
              onChange={(e) => setCatatanKhusus(e.target.value)}
            />
          </div>
        </div>

        {/* TOTAL BAR */}
        <div className="p-4 rounded-2xl bg-[#FDF2F4] border border-[#F5C2C7] flex items-center justify-between">
          <div>
            <div className="text-xs font-bold text-[#8E0E24]">
              Total Nilai Penawaran ({items.length} Paket SKU)
            </div>
            <div className="text-[11px] text-[#6B7280]">
              MOQ {moq} · Produksi {leadTime} · {termin}
            </div>
          </div>
          <div className="text-lg font-extrabold text-[#8E0E24] tabular-nums">
            Rp {totalPenawaran.toLocaleString("id-ID")}
          </div>
        </div>

        {/* TOMBOL AKSI 1-KLIK: PDF RESMI, WA & KONVERSI KE DRAFT INVOICE */}
        <div className="grid grid-cols-1 sm:grid-cols-3 gap-2.5">
          <button
            type="button"
            onClick={handlePrintPdf}
            className="inline-flex items-center justify-center gap-2 py-2.5 px-4 rounded-xl bg-[#8E0E24] text-white text-xs font-bold cursor-pointer hover:bg-[#730B1D]"
          >
            <Printer size={15} /> Unduh / Cetak PDF Resmi
          </button>
          <button
            type="button"
            onClick={handleCopyWa}
            className="inline-flex items-center justify-center gap-2 py-2.5 px-4 rounded-xl bg-[#111827] text-white text-xs font-bold cursor-pointer"
          >
            {copiedWa ? <CheckCircle2 size={15} /> : <Copy size={15} />}
            {copiedWa ? "Teks WA Tersalin!" : "Salin Teks WhatsApp"}
          </button>
          <button
            type="button"
            onClick={handleSendWa}
            className="inline-flex items-center justify-center gap-2 py-2.5 px-4 rounded-xl bg-emerald-600 text-white text-xs font-bold cursor-pointer hover:bg-emerald-700"
          >
            <Send size={15} /> Kirim Langsung ke WA
          </button>
        </div>

        <div className="pt-2 border-t border-[#E5E7EB] flex items-center justify-between gap-3">
          <div className="text-[11px] text-[#6B7280]">
            Saat prospek setuju (<b>Deal</b>), konversi penawaran ini menjadi <b>Draft Invoice</b> dalam 1 klik:
          </div>
          <button
            type="button"
            disabled={converting}
            onClick={handleConvertDealToDraftInvoice}
            className="inline-flex items-center gap-1.5 py-2.5 px-4 rounded-xl border-2 border-[#8E0E24] text-[#8E0E24] bg-white hover:bg-[#FDF2F4] text-xs font-extrabold cursor-pointer shrink-0"
          >
            <FileText size={14} />
            {converting ? "Mengonversi..." : "Konversi ke Draft Invoice (Deal)"}
            <ArrowRight size={14} />
          </button>
        </div>
      </div>
    </SlideOverDrawer>
  );
}
