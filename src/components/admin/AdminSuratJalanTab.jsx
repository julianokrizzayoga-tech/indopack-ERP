import { useState, useEffect } from "react";
import { Truck, Plus, Printer, X, Download, QrCode, CheckCircle2, AlertTriangle, Calculator } from "lucide-react";
import { fetchStoreApi } from "../../utils/api";
import { exportToExcel } from "../../utils/excelExport";
import { EkspedisiLogoBadge, OFFICIAL_EKSPEDISI } from "../shared/BrandBadges";
import ShippingCalculatorDrawer from "./ShippingCalculatorDrawer";
import PeriodFilterBar from "../shared/PeriodFilterBar";
import { getPeriodLabel, isTodayDate, matchPeriodDate } from "../../utils/periodFilter";

function parseQrSku(raw) {
  const txt = String(raw || "").trim();
  if (!txt) return "";
  try {
    const obj = JSON.parse(txt);
    if (obj && typeof obj === "object") return String(obj.sku || obj.id || "").trim();
  } catch {
    // Plain barcode string
  }
  return txt;
}

export default function AdminSuratJalanTab({ userRole = "Owner" }) {
  const [list, setList] = useState([]);
  const [products, setProducts] = useState([]);
  const [invoices, setInvoices] = useState([]);
  const [selectedInvoiceId, setSelectedInvoiceId] = useState("");
  const [scanInput, setScanInput] = useState("");
  const [scanResult, setScanResult] = useState(null);
  const [loading, setLoading] = useState(true);
  const [isOpen, setIsOpen] = useState(false);
  const [isCourierPickerOpen, setIsCourierPickerOpen] = useState(false);
  const [isShippingCalcOpen, setIsShippingCalcOpen] = useState(false);
  const [podTarget, setPodTarget] = useState(null);
  const [podForm, setPodForm] = useState({ namaPenerima: "", buktiFotoPath: "", isCodPaid: false });
  const [sjTab, setSjTab] = useState("AKTIF"); // AKTIF | RIWAYAT
  const [riwayatPeriod, setRiwayatPeriod] = useState("today");
  const [riwayatCustom, setRiwayatCustom] = useState({ start: "", end: "" });
  const [form, setForm] = useState({ customerName: "", address: "", driverName: "", vehicleNo: "", ekspedisi: "Kurir Internal / Armada Pabrik" });

  const load = async () => {
    setLoading(true);
    try {
      const [res, pRes, iRes] = await Promise.all([
        fetchStoreApi("/surat-jalan"),
        fetchStoreApi("/products"),
        String(userRole || "").toLowerCase() === "operator" ? Promise.resolve(null) : fetchStoreApi("/invoices")
      ]);
      if (res?.success) setList(res.data || []);
      if (pRes?.success) setProducts(pRes.data || []);
      if (iRes?.success) setInvoices(iRes.data || []);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    load();
  }, []);

  const handleValidateScan = (e) => {
    if (e.key !== "Enter") return;
    e.preventDefault();
    const sku = parseQrSku(scanInput);
    if (!sku) return;
    const key = sku.toLowerCase();
    const prod = products.find(
      (p) =>
        String(p.sku || "").toLowerCase() === key ||
        String(p.kodeBarang || "").toLowerCase() === key ||
        String(p.id || "").toLowerCase() === key
    );
    const prodName = (prod?.name || prod?.nama || "").toLowerCase();

    const targetInvoices = selectedInvoiceId
      ? invoices.filter((inv) => String(inv.id) === String(selectedInvoiceId))
      : invoices.filter((inv) => String(inv.status || "").toLowerCase() !== "lunas");

    const matchingInvoices = (targetInvoices.length ? targetInvoices : invoices).filter((inv) => {
      const items = Array.isArray(inv.items) ? inv.items : [];
      return items.some((it) => {
        const itSku = String(it.sku || it.productId || it.id || "").toLowerCase();
        const itName = String(it.name || it.productName || it.nama || "").toLowerCase();
        return itSku === key || (prodName && itName && (itName === prodName || itName.includes(prodName) || prodName.includes(itName)));
      });
    });

    if (matchingInvoices.length > 0) {
      const labels = matchingInvoices.slice(0, 2).map((inv) => `${inv.invoiceNumber || inv.id} (${inv.customerName || inv.customer || "-"})`).join(", ");
      setScanResult({
        ok: true,
        text: `COCOK DIMUAT: ${prod?.name || prod?.nama || sku} sesuai muatan ${labels}`
      });
    } else {
      setScanResult({
        ok: false,
        text: `PERINGATAN SALAH BARANG! "${prod?.name || prod?.nama || sku}" tidak terdaftar pada invoice muatan target.`
      });
    }
    setScanInput("");
  };

  const handleCreate = async (e) => {
    e.preventDefault();
    await fetchStoreApi("/surat-jalan", { method: "POST", body: JSON.stringify(form) });
    setIsOpen(false);
    setForm({ customerName: "", address: "", driverName: "", vehicleNo: "" });
    load();
  };

  const sjDoneDate = (sj) => sj.diterimaTanggal || sj.updatedAt || sj.tanggal || sj.createdAt;
  const aktifList = list.filter((sj) => {
    const st = String(sj.status || "").toUpperCase();
    return st !== "DITERIMA" || isTodayDate(sjDoneDate(sj));
  });
  const riwayatList = list.filter((sj) => {
    const st = String(sj.status || "").toUpperCase();
    return st === "DITERIMA" && matchPeriodDate(sjDoneDate(sj), riwayatPeriod, riwayatCustom.start, riwayatCustom.end);
  });
  const displayedList = sjTab === "AKTIF" ? aktifList : riwayatList;

  const handleExport = () => {
    exportToExcel(`surat-jalan-indopack-${new Date().toISOString().slice(0, 10)}.xlsx`, [
      {
        name: "Surat Jalan",
        rows: displayedList.map((sj) => ({
          "No Surat Jalan": sj.nomorSuratJalan || sj.id,
          Klien: sj.customerName || "-",
          Alamat: sj.address || "-",
          Supir: sj.driverName || "-",
          "No Polisi": sj.vehicleNo || "-",
          Tanggal: sj.tanggal || sj.createdAt || "-",
          Status: sj.status || "-"
        }))
      }
    ]);
  };

  return (
    <div className="bento-card p-5 space-y-4">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h3 className="text-base font-extrabold text-[#111827]">Surat Jalan &amp; Tanda Terima Pengiriman</h3>
          <p className="text-xs text-[#6B7280]">Kelola pengiriman armada, validasi muatan QR, dan konfirmasi bukti terima (POD &amp; COD)</p>
        </div>
        <div className="flex flex-wrap gap-2">
          <button type="button" onClick={() => setIsShippingCalcOpen(true)} className="btn-secondary text-xs">
            <Calculator size={14} /> Cek Ongkir &amp; Kemasan
          </button>
          <button onClick={handleExport} className="inline-flex items-center gap-1.5 px-3.5 py-2 rounded-xl bg-[#111827] text-white text-xs font-bold cursor-pointer">
            <Download size={14} /> Export Excel
          </button>
          <button onClick={() => setIsOpen(true)} className="inline-flex items-center gap-1.5 px-4 py-2 rounded-xl bg-[#8E0E24] text-white text-xs font-bold cursor-pointer">
            <Plus size={14} /> Terbitkan Surat Jalan
          </button>
        </div>
      </div>

      <div className="flex flex-wrap items-center justify-between gap-2">
        <div className="inline-flex items-center gap-1.5 bg-[#F5F6F8] dark:bg-[#111827] p-1 rounded-full border border-[#E5E7EB] dark:border-[#374151]">
          <button
            type="button"
            onClick={() => setSjTab("AKTIF")}
            className={`px-3.5 py-1.5 rounded-full text-xs font-bold cursor-pointer whitespace-nowrap ${
              sjTab === "AKTIF"
                ? "bg-[#8E0E24] text-white"
                : "text-[#6B7280] dark:text-[#D1D5DB] hover:text-[#111827]"
            }`}
          >
            Aktif / Berjalan ({aktifList.length})
          </button>
          <button
            type="button"
            onClick={() => setSjTab("RIWAYAT")}
            className={`px-3.5 py-1.5 rounded-full text-xs font-bold cursor-pointer whitespace-nowrap ${
              sjTab === "RIWAYAT"
                ? "bg-[#8E0E24] text-white"
                : "text-[#6B7280] dark:text-[#D1D5DB] hover:text-[#111827]"
            }`}
          >
            Riwayat Terkirim ({riwayatList.length})
          </button>
        </div>
        {sjTab === "RIWAYAT" && (
          <span className="px-3 py-1 rounded-full bg-[#ECFDF3] dark:bg-[#064E3B]/40 text-[#0C844B] dark:text-[#6EE7B7] border border-[#BBF7D0] dark:border-[#0C844B]/40 text-xs font-bold">
            Terkirim {getPeriodLabel(riwayatPeriod, riwayatCustom.start, riwayatCustom.end)}: {riwayatList.length} Surat Jalan
          </span>
        )}
      </div>

      {sjTab === "RIWAYAT" && (
        <div className="p-3 rounded-[14px] bg-[#F5F6F8] dark:bg-[#111827] border border-[#E5E7EB] dark:border-[#374151]">
          <PeriodFilterBar
            period={riwayatPeriod}
            onPeriodChange={setRiwayatPeriod}
            customStart={riwayatCustom.start}
            customEnd={riwayatCustom.end}
            onCustomChange={setRiwayatCustom}
          />
        </div>
      )}

      <div className="p-4 rounded-[16px] bg-[#F5F6F8] border border-[#E5E7EB] space-y-2.5">
        <div className="flex items-center justify-between flex-wrap gap-2">
          <div className="flex items-center gap-2 text-xs font-bold">
            <QrCode size={15} className="text-[#8E0E24]" /> Scan Validasi QR Dus (Anti-Salah Kirim)
          </div>
          <select
            className="bento-input w-full sm:w-64 text-xs"
            value={selectedInvoiceId}
            onChange={(e) => { setSelectedInvoiceId(e.target.value); setScanResult(null); }}
          >
            <option value="">Cek Terhadap Semua Invoice Aktif</option>
            {invoices.map((inv) => (
              <option key={inv.id} value={inv.id}>{inv.invoiceNumber || inv.id} - {inv.customerName || inv.customer || "Customer"}</option>
            ))}
          </select>
        </div>
        <input
          className="bento-input tabular-nums w-full"
          placeholder='Scan QR/Barcode dus sebelum masuk armada lalu tekan Enter (misal {"sku":"..."})'
          value={scanInput}
          onChange={(e) => setScanInput(e.target.value)}
          onKeyDown={handleValidateScan}
        />
        {scanResult && (
          <div className={`p-3 rounded-xl text-xs font-bold flex items-center gap-2 ${scanResult.ok ? "bg-emerald-50 text-emerald-700" : "bg-[#FDF2F4] text-[#8E0E24]"}`}>
            {scanResult.ok ? <CheckCircle2 size={15} /> : <AlertTriangle size={15} />}
            <span>{scanResult.text}</span>
          </div>
        )}
      </div>

      <div className="overflow-x-auto">
        <table className="w-full text-left text-xs">
          <thead>
            <tr className="border-b border-[#E5E7EB] text-[#6B7280] uppercase text-[11px] font-bold">
              <th className="py-2.5 px-3">No. Surat Jalan</th>
              <th className="py-2.5 px-3">Tujuan / Klien</th>
              <th className="py-2.5 px-3">Armada / Supir</th>
              <th className="py-2.5 px-3">Tanggal</th>
              <th className="py-2.5 px-3">Status</th>
              <th className="py-2.5 px-3 text-right">Aksi</th>
            </tr>
          </thead>
          <tbody className="divide-y divide-[#E5E7EB]">
            {loading ? (
              <tr><td colSpan={6} className="py-8 text-center text-[#6B7280]">Memuat surat jalan...</td></tr>
            ) : displayedList.length === 0 ? (
              <tr><td colSpan={6} className="py-8 text-center text-[#6B7280]">{sjTab === "AKTIF" ? "Tidak ada surat jalan aktif." : "Belum ada surat jalan terkirim pada periode ini."}</td></tr>
            ) : (
              displayedList.map((sj) => (
                <tr key={sj.id} className="hover:bg-[#F8F9FA]">
                  <td className="py-3 px-3 num-mono font-bold text-[#8E0E24]">{sj.nomorSuratJalan || sj.id}</td>
                  <td className="py-3 px-3">
                    <div className="font-bold text-[#111827]">{sj.customerName || sj.customer?.name || "-"}</div>
                    <div className="text-[11px] text-[#6B7280]">{sj.address || "-"}</div>
                  </td>
                  <td className="py-3 px-3 text-[#111827]">
                    <div className="flex items-center gap-2">
                      <EkspedisiLogoBadge ekspedisi={sj.driverName || sj.ekspedisi || "Internal"} size={28} />
                      <div>
                        <div className="font-semibold text-xs text-[#111827]">{sj.driverName || "Armada Pabrik"}</div>
                        {sj.vehicleNo && <div className="text-[11px] num-mono text-[#6B7280]">{sj.vehicleNo}</div>}
                      </div>
                    </div>
                  </td>
                  <td className="py-3 px-3 num-mono text-[#6B7280]">{String(sj.tanggal || sj.createdAt || "-").slice(0, 10)}</td>
                  <td className="py-3 px-3">
                    <div className="flex flex-wrap items-center gap-1">
                      <span className={`px-2.5 py-0.5 rounded-full text-[11px] font-bold whitespace-nowrap ${
                        String(sj.status || "").toUpperCase() === "DITERIMA" ? "bg-emerald-50 text-emerald-700 dark:bg-[#064E3B]/40 dark:text-[#6EE7B7]" : "bg-amber-50 text-amber-700 dark:bg-[#78350F]/40 dark:text-[#FCD34D]"
                      }`}>
                        {String(sj.status || "TERKIRIM").toUpperCase()}
                      </span>
                      {String(sj.status || "").toUpperCase() === "DITERIMA" && isTodayDate(sjDoneDate(sj)) && (
                        <span className="px-2 py-0.5 rounded-full bg-[#ECFDF3] dark:bg-[#064E3B]/40 text-[#0C844B] dark:text-[#6EE7B7] text-[10px] font-bold whitespace-nowrap">
                          Terkirim Hari Ini
                        </span>
                      )}
                    </div>
                  </td>
                  <td className="py-3 px-3 text-right whitespace-nowrap space-x-1.5">
                    {String(sj.status || "").toUpperCase() !== "DITERIMA" && (
                      <button
                        type="button"
                        onClick={() => {
                          setPodTarget(sj);
                          setPodForm({ namaPenerima: sj.customerName || sj.customer?.name || "", buktiFotoPath: "", isCodPaid: false });
                        }}
                        className="btn-brand py-1 px-2.5 text-xs"
                      >
                        Konfirmasi POD
                      </button>
                    )}
                    <button type="button" onClick={() => window.print()} className="btn-secondary py-1 px-2.5 text-xs">
                      <Printer size={13} /> Cetak
                    </button>
                  </td>
                </tr>
              ))
            )}
          </tbody>
        </table>
      </div>

      {podTarget && (
        <div className="fixed inset-0 z-50 bg-[#111827]/40 flex items-center justify-center p-4">
          <form
            onSubmit={async (e) => {
              e.preventDefault();
              await fetchStoreApi(`/surat-jalan/${podTarget.id}`, {
                method: "PUT",
                body: JSON.stringify({
                  status: "DITERIMA",
                  namaPenerima: podForm.namaPenerima,
                  buktiFotoPath: podForm.buktiFotoPath || "pod-foto-diterima.jpg",
                  isCodPaid: userRole !== "Operator" && podForm.isCodPaid,
                  diterimaTanggal: Date.now(),
                }),
              });
              setPodTarget(null);
              load();
            }}
            className="bento-card w-full max-w-md p-6 space-y-3"
          >
            <div className="flex justify-between items-center">
              <h3 className="font-extrabold text-base text-[#111827]">Konfirmasi Tanda Terima (POD)</h3>
              <button type="button" onClick={() => setPodTarget(null)} className="cursor-pointer"><X size={16} /></button>
            </div>
            <div className="text-xs text-[#6B7280]">Surat Jalan: <strong className="num-mono text-[#111827]">{podTarget.nomorSuratJalan || podTarget.id}</strong></div>
            <input
              className="bento-input"
              placeholder="Nama Penerima di Lokasi *"
              value={podForm.namaPenerima}
              onChange={(e) => setPodForm({ ...podForm, namaPenerima: e.target.value })}
              required
            />
            <div>
              <label className="text-xs font-semibold text-[#6B7280] block mb-1">Foto Surat Jalan Bertanda Tangan / Bukti WA *</label>
              <input
                type="file"
                accept="image/*,application/pdf"
                className="bento-input"
                onChange={(e) => setPodForm({ ...podForm, buktiFotoPath: e.target.files?.[0]?.name || "" })}
                required
              />
            </div>
            {userRole !== "Operator" && (
              <label className="inline-flex items-center gap-2 text-xs font-semibold text-[#111827] cursor-pointer">
                <input
                  type="checkbox"
                  checked={podForm.isCodPaid}
                  onChange={(e) => setPodForm({ ...podForm, isCodPaid: e.target.checked })}
                />
                Tandai Pelunasan COD Tunai Sekaligus
              </label>
            )}
            <button type="submit" className="btn-brand w-full py-2.5">Simpan Tanda Terima</button>
          </form>
        </div>
      )}

      {isOpen && (
        <div className="fixed inset-0 z-50 bg-[#111827]/40 flex items-center justify-center p-4">
          <form onSubmit={handleCreate} className="bento-card w-full max-w-md p-6 space-y-3">
            <div className="flex justify-between items-center">
              <h3 className="font-extrabold text-base flex items-center gap-1.5 text-[#111827]"><Truck size={16} className="text-[#8E0E24]" /> Terbitkan Surat Jalan</h3>
              <button type="button" onClick={() => setIsOpen(false)} className="cursor-pointer"><X size={16} /></button>
            </div>
            <select
              className="bento-input text-xs"
              defaultValue=""
              onChange={(e) => {
                const inv = invoices.find((x) => String(x.id) === e.target.value);
                if (!inv) return;
                setForm((prev) => ({
                  ...prev,
                  customerName: inv.customerName || inv.customer?.name || "",
                  address: inv.customerAddress || inv.customer?.address || inv.address || ""
                }));
              }}
            >
              <option value="">Tarik Otomatis dari Invoice (Opsional)</option>
              {invoices.map((inv) => (
                <option key={inv.id} value={inv.id}>{inv.nomorInvoice || inv.id} - {inv.customerName || inv.customer?.name || "Pelanggan"}</option>
              ))}
            </select>
            <input className="bento-input" placeholder="Nama Klien / Penerima *" value={form.customerName} onChange={(e) => setForm({ ...form, customerName: e.target.value })} required />
            <input className="bento-input" placeholder="Alamat Pengiriman" value={form.address} onChange={(e) => setForm({ ...form, address: e.target.value })} />
            <div className="p-3 rounded-xl bg-[#F5F6F8] border border-[#E5E7EB] flex items-center justify-between gap-2">
              <div className="flex items-center gap-2.5 min-w-0">
                <EkspedisiLogoBadge ekspedisi={form.ekspedisi || "Internal"} size={34} />
                <div className="min-w-0">
                  <div className="text-[10px] font-bold uppercase text-[#6B7280]">Ekspedisi / Armada</div>
                  <div className="text-xs font-bold text-[#111827] truncate">{form.ekspedisi || "Kurir Internal / Armada Pabrik"}</div>
                </div>
              </div>
              <div className="flex items-center gap-1.5 shrink-0">
                <button type="button" onClick={() => setIsShippingCalcOpen(true)} className="btn-secondary text-xs py-1 px-2">
                  Cek Ongkir
                </button>
                <button type="button" onClick={() => setIsCourierPickerOpen(true)} className="btn-secondary text-xs py-1 px-2.5">
                  Pilih Ekspedisi
                </button>
              </div>
            </div>
            <div className="grid grid-cols-2 gap-2">
              <input className="bento-input" placeholder="Nama Supir / Kurir" value={form.driverName} onChange={(e) => setForm({ ...form, driverName: e.target.value })} />
              <input className="bento-input tabular-nums" placeholder="Plat Nomor / Resi" value={form.vehicleNo} onChange={(e) => setForm({ ...form, vehicleNo: e.target.value })} />
            </div>
            <button type="submit" className="btn-brand w-full py-2.5">Terbitkan Surat Jalan</button>
          </form>
        </div>
      )}

      {/* MODAL #27: PILIH EKSPEDISI & KARGO BERLOGO */}
      {isCourierPickerOpen && (
        <div className="fixed inset-0 z-[60] bg-[#111827]/50 flex items-center justify-center p-4">
          <div className="bento-card w-full max-w-lg p-6 space-y-4 max-h-[85vh] overflow-y-auto">
            <div className="flex justify-between items-center border-b border-[#E5E7EB] pb-3">
              <div>
                <h3 className="font-extrabold text-base text-[#111827]">Pilih Ekspedisi &amp; Kargo Resmi</h3>
                <p className="text-xs text-[#6B7280]">Ongkir kargo &amp; COD pengiriman ditanggung customer sesuai volume dus</p>
              </div>
              <button type="button" onClick={() => setIsCourierPickerOpen(false)} className="cursor-pointer"><X size={16} /></button>
            </div>
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
              {OFFICIAL_EKSPEDISI.map((ek) => {
                const selected = form.ekspedisi === ek.name;
                return (
                  <button
                    key={ek.id}
                    type="button"
                    onClick={() => {
                      setForm((prev) => ({
                        ...prev,
                        ekspedisi: ek.name,
                        driverName: prev.driverName || ek.name,
                      }));
                      setIsCourierPickerOpen(false);
                    }}
                    className={`text-left p-3 rounded-xl border flex items-center gap-3 cursor-pointer transition-colors ${
                      selected ? "border-[#8E0E24] bg-[#FDF2F4]" : "border-[#E5E7EB] bg-white hover:bg-[#F5F6F8]"
                    }`}
                  >
                    <EkspedisiLogoBadge ekspedisi={ek.name} size={38} />
                    <div className="min-w-0 flex-1">
                      <div className="text-xs font-bold text-[#111827] truncate">{ek.name}</div>
                      <div className="text-[11px] text-[#6B7280] flex items-center gap-1.5">
                        <span>{ek.category}</span>
                        {ek.divisor > 0 && <span className="tabular-nums">• Div /{ek.divisor}</span>}
                      </div>
                    </div>
                  </button>
                );
              })}
            </div>
          </div>
        </div>
      )}

      <ShippingCalculatorDrawer
        open={isShippingCalcOpen}
        onClose={() => setIsShippingCalcOpen(false)}
        onApplyCourier={(label) => setForm((prev) => ({ ...prev, ekspedisi: label }))}
      />
    </div>
  );
}
