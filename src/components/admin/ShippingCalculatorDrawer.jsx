import { useState, useMemo } from "react";
import { Truck, Search, Package, Calculator, Loader2, CheckCircle2, MapPin, AlertTriangle } from "lucide-react";
import SlideOverDrawer from "../shared/SlideOverDrawer";
import { fetchStoreApi } from "../../utils/api";

const fmtRp = (n) => `Rp ${Math.round(Number(n) || 0).toLocaleString("id-ID")}`;

export default function ShippingCalculatorDrawer({
  open,
  onClose,
  onApplyCourier = null,
}) {
  // 1. Kalkulator Kemasan & Volumetrik Dus (sama dengan kemas_sheet.dart & RUNBOOK)
  const [qtyPcs, setQtyPcs] = useState(5000);
  const [isiPerDus, setIsiPerDus] = useState(1000);
  const [panjangCm, setPanjangCm] = useState(52);
  const [lebarCm, setLebarCm] = useState(42);
  const [tinggiCm, setTinggiCm] = useState(40);
  const [beratDusKg, setBeratDusKg] = useState(8);
  const [nilaiBarang, setNilaiBarang] = useState(2500000);

  // 2. Pencarian Wilayah & Kode Pos BiteShip
  const [asalKodePos, setAsalKodePos] = useState("15111");
  const [tujuanKodePos, setTujuanKodePos] = useState("");
  const [areaQuery, setAreaQuery] = useState("");
  const [areaResults, setAreaResults] = useState([]);
  const [areaLoading, setAreaLoading] = useState(false);
  const [areaTarget, setAreaTarget] = useState("tujuan");

  // 3. Tarif Kurir BiteShip Live
  const [rates, setRates] = useState([]);
  const [ratesLoading, setRatesLoading] = useState(false);
  const [errMsg, setErrMsg] = useState("");

  const kemasan = useMemo(() => {
    const pcs = Math.max(1, Number(qtyPcs) || 0);
    const isi = Math.max(1, Number(isiPerDus) || 1000);
    const dus = Math.max(1, Math.ceil(pcs / isi));
    const p = Math.max(1, Number(panjangCm) || 1);
    const l = Math.max(1, Number(lebarCm) || 1);
    const t = Math.max(1, Number(tinggiCm) || 1);
    const beratFisikTotal = Math.max(0.1, (Number(beratDusKg) || 1) * dus);
    const volDaratPerDus = (p * l * t) / 4000;
    const volUdaraPerDus = (p * l * t) / 6000;
    const volDaratTotal = volDaratPerDus * dus;
    const volUdaraTotal = volUdaraPerDus * dus;
    const beratTagihDarat = Math.max(beratFisikTotal, volDaratTotal);
    const beratTagihUdara = Math.max(beratFisikTotal, volUdaraTotal);
    return {
      dus,
      beratFisikTotal,
      volDaratTotal,
      volUdaraTotal,
      beratTagihDarat,
      beratTagihUdara,
    };
  }, [qtyPcs, isiPerDus, panjangCm, lebarCm, tinggiCm, beratDusKg]);

  const handleCariWilayah = async (e) => {
    e?.preventDefault?.();
    const q = areaQuery.trim();
    if (q.length < 3) {
      setErrMsg("Masukkan minimal 3 huruf nama kecamatan/kota untuk cari kode pos.");
      return;
    }
    setErrMsg("");
    setAreaLoading(true);
    try {
      const res = await fetchStoreApi("/ongkir", {
        method: "POST",
        body: JSON.stringify({ area: true, q }),
      });
      if (res?.error) {
        setErrMsg(res.error);
        setAreaResults([]);
      } else {
        const list = Array.isArray(res?.wilayah) ? res.wilayah : [];
        setAreaResults(list);
        if (list.length === 0) setErrMsg("Wilayah tidak ditemukan. Coba kata kunci kota/kecamatan lain.");
      }
    } catch (err) {
      setErrMsg(err?.message || "Gagal menghubungi layanan wilayah BiteShip.");
    } finally {
      setAreaLoading(false);
    }
  };

  const handleCekTarif = async () => {
    const asal = asalKodePos.trim();
    const tujuan = tujuanKodePos.trim();
    if (!/^\d{5}$/.test(asal) || !/^\d{5}$/.test(tujuan)) {
      setErrMsg("Kode pos asal dan tujuan wajib 5 digit angka (gunakan Cari Wilayah jika belum tahu).");
      return;
    }
    setErrMsg("");
    setRatesLoading(true);
    try {
      const res = await fetchStoreApi("/ongkir", {
        method: "POST",
        body: JSON.stringify({
          asal,
          tujuan,
          items: [
            {
              name: `Kemasan Cup (${kemasan.dus} dus / ${Number(qtyPcs || 0).toLocaleString("id-ID")} pcs)`,
              value: Math.max(0, Math.round(Number(nilaiBarang) || 0)),
              quantity: kemasan.dus,
              weight: Math.max(100, Math.round((Number(beratDusKg) || 1) * 1000)),
              length: Math.max(1, Math.round(Number(panjangCm) || 50)),
              width: Math.max(1, Math.round(Number(lebarCm) || 40)),
              height: Math.max(1, Math.round(Number(tinggiCm) || 40)),
            },
          ],
        }),
      });
      if (res?.error) {
        setErrMsg(res.error);
        setRates([]);
      } else {
        const list = (Array.isArray(res?.tarif) ? res.tarif : []).sort(
          (a, b) => Number(a.harga || 0) - Number(b.harga || 0)
        );
        setRates(list);
        if (list.length === 0) setErrMsg("Tidak ada tarif kurir tersedia untuk rute & dimensi tersebut.");
      }
    } catch (err) {
      setErrMsg(err?.message || "Gagal mengambil tarif kurir BiteShip.");
    } finally {
      setRatesLoading(false);
    }
  };

  return (
    <SlideOverDrawer
      open={open}
      onClose={onClose}
      title="Cek Ongkir BiteShip & Kalkulator Kemasan"
      subtitle="Hitung jumlah dus, berat volumetrik kargo, cari kode pos wilayah, dan cek tarif ekspedisi live."
      widthClass="max-w-2xl"
    >
      <div className="space-y-5">
        {/* BAGIAN 1: KALKULATOR KEMASAN & VOLUMETRIK */}
        <div className="p-4 rounded-xl bg-[#F5F6F8] border border-[#E5E7EB] space-y-3">
          <div className="flex items-center gap-2 text-xs font-extrabold text-[#111827] uppercase tracking-wide">
            <Package size={15} className="text-[#8E0E24]" />
            <span>1. Kalkulator Dus &amp; Berat Volumetrik</span>
          </div>
          <div className="grid grid-cols-2 sm:grid-cols-3 gap-2.5">
            <div>
              <label className="block text-[11px] font-bold text-[#6B7280] mb-1">Total Pesanan (pcs)</label>
              <input type="number" min={1} className="bento-input tabular-nums text-xs" value={qtyPcs} onChange={(e) => setQtyPcs(e.target.value)} />
            </div>
            <div>
              <label className="block text-[11px] font-bold text-[#6B7280] mb-1">Isi per Dus (pcs)</label>
              <input type="number" min={1} className="bento-input tabular-nums text-xs" value={isiPerDus} onChange={(e) => setIsiPerDus(e.target.value)} />
            </div>
            <div>
              <label className="block text-[11px] font-bold text-[#6B7280] mb-1">Berat per Dus (kg)</label>
              <input type="number" min={0.1} step="0.5" className="bento-input tabular-nums text-xs" value={beratDusKg} onChange={(e) => setBeratDusKg(e.target.value)} />
            </div>
            <div>
              <label className="block text-[11px] font-bold text-[#6B7280] mb-1">Panjang Dus (cm)</label>
              <input type="number" min={1} className="bento-input tabular-nums text-xs" value={panjangCm} onChange={(e) => setPanjangCm(e.target.value)} />
            </div>
            <div>
              <label className="block text-[11px] font-bold text-[#6B7280] mb-1">Lebar Dus (cm)</label>
              <input type="number" min={1} className="bento-input tabular-nums text-xs" value={lebarCm} onChange={(e) => setLebarCm(e.target.value)} />
            </div>
            <div>
              <label className="block text-[11px] font-bold text-[#6B7280] mb-1">Tinggi Dus (cm)</label>
              <input type="number" min={1} className="bento-input tabular-nums text-xs" value={tinggiCm} onChange={(e) => setTinggiCm(e.target.value)} />
            </div>
          </div>

          <div className="grid grid-cols-2 sm:grid-cols-4 gap-2 pt-2 border-t border-[#E5E7EB] text-xs">
            <div className="p-2.5 rounded-lg bg-white border border-[#E5E7EB]">
              <div className="text-[10px] font-bold text-[#6B7280] uppercase">Total Koli</div>
              <div className="font-extrabold text-[#111827] tabular-nums mt-0.5">{kemasan.dus} dus</div>
            </div>
            <div className="p-2.5 rounded-lg bg-white border border-[#E5E7EB]">
              <div className="text-[10px] font-bold text-[#6B7280] uppercase">Berat Fisik</div>
              <div className="font-extrabold text-[#111827] tabular-nums mt-0.5">{kemasan.beratFisikTotal.toFixed(1)} kg</div>
            </div>
            <div className="p-2.5 rounded-lg bg-white border border-[#E5E7EB]">
              <div className="text-[10px] font-bold text-[#6B7280] uppercase">Vol. Darat (/4000)</div>
              <div className="font-extrabold text-[#8E0E24] tabular-nums mt-0.5">{kemasan.beratTagihDarat.toFixed(1)} kg</div>
            </div>
            <div className="p-2.5 rounded-lg bg-white border border-[#E5E7EB]">
              <div className="text-[10px] font-bold text-[#6B7280] uppercase">Vol. Udara (/6000)</div>
              <div className="font-extrabold text-[#111827] tabular-nums mt-0.5">{kemasan.beratTagihUdara.toFixed(1)} kg</div>
            </div>
          </div>
        </div>

        {/* BAGIAN 2: CARI WILAYAH & KODE POS BITESHIP */}
        <div className="p-4 rounded-xl bg-white border border-[#E5E7EB] space-y-3">
          <div className="flex items-center justify-between gap-2">
            <div className="flex items-center gap-2 text-xs font-extrabold text-[#111827] uppercase tracking-wide">
              <MapPin size={15} className="text-[#8E0E24]" />
              <span>2. Cari Wilayah &amp; Kode Pos BiteShip</span>
            </div>
            <div className="flex items-center gap-1 text-[11px]">
              <button
                type="button"
                onClick={() => setAreaTarget("asal")}
                className={`px-2 py-0.5 rounded-full font-bold cursor-pointer ${areaTarget === "asal" ? "bg-[#8E0E24] text-white" : "bg-[#F3F4F6] text-[#4B5563]"}`}
              >
                Isi Asal
              </button>
              <button
                type="button"
                onClick={() => setAreaTarget("tujuan")}
                className={`px-2 py-0.5 rounded-full font-bold cursor-pointer ${areaTarget === "tujuan" ? "bg-[#8E0E24] text-white" : "bg-[#F3F4F6] text-[#4B5563]"}`}
              >
                Isi Tujuan
              </button>
            </div>
          </div>

          <form onSubmit={handleCariWilayah} className="flex gap-2">
            <input
              className="bento-input text-xs flex-1"
              placeholder="Ketik kecamatan / kota (contoh: Cikupa, Bandung, Surabaya)..."
              value={areaQuery}
              onChange={(e) => setAreaQuery(e.target.value)}
            />
            <button type="submit" disabled={areaLoading} className="btn-secondary text-xs shrink-0">
              {areaLoading ? <Loader2 size={14} className="animate-spin" /> : <Search size={14} />} Cari
            </button>
          </form>

          {areaResults.length > 0 && (
            <div className="max-h-40 overflow-y-auto divide-y divide-[#E5E7EB] border border-[#E5E7EB] rounded-lg">
              {areaResults.map((a, idx) => (
                <button
                  key={`${a.id || idx}-${a.kodePos}`}
                  type="button"
                  onClick={() => {
                    const kp = String(a.kodePos || "").trim();
                    if (areaTarget === "asal") setAsalKodePos(kp);
                    else setTujuanKodePos(kp);
                    setAreaResults([]);
                  }}
                  className="w-full text-left px-3 py-2 hover:bg-[#FDF2F4] flex items-center justify-between gap-2 text-xs cursor-pointer"
                >
                  <span className="text-[#111827] font-medium truncate">
                    {[a.kecamatan, a.kota, a.provinsi].filter(Boolean).join(", ")}
                  </span>
                  <span className="font-mono font-bold text-[#8E0E24] shrink-0">{a.kodePos}</span>
                </button>
              ))}
            </div>
          )}

          <div className="grid grid-cols-1 sm:grid-cols-3 gap-2.5 pt-1">
            <div>
              <label className="block text-[11px] font-bold text-[#6B7280] mb-1">Kode Pos Asal (Pabrik)</label>
              <input className="bento-input font-mono text-xs" maxLength={5} value={asalKodePos} onChange={(e) => setAsalKodePos(e.target.value.replace(/\D/g, ""))} />
            </div>
            <div>
              <label className="block text-[11px] font-bold text-[#6B7280] mb-1">Kode Pos Tujuan *</label>
              <input className="bento-input font-mono text-xs" maxLength={5} placeholder="Contoh: 12190" value={tujuanKodePos} onChange={(e) => setTujuanKodePos(e.target.value.replace(/\D/g, ""))} />
            </div>
            <div>
              <label className="block text-[11px] font-bold text-[#6B7280] mb-1">Nilai Barang (Asuransi)</label>
              <input type="number" min={0} className="bento-input tabular-nums text-xs" value={nilaiBarang} onChange={(e) => setNilaiBarang(e.target.value)} />
            </div>
          </div>

          <button type="button" onClick={handleCekTarif} disabled={ratesLoading} className="btn-brand w-full py-2.5 text-xs">
            {ratesLoading ? <Loader2 size={14} className="animate-spin" /> : <Calculator size={14} />}
            <span>Cek Tarif Ekspedisi BiteShip Live</span>
          </button>
        </div>

        {errMsg && (
          <div className="p-3 rounded-xl bg-[#FDF2F4] border border-[#FECDD3] text-[#8E0E24] text-xs font-semibold flex items-center gap-2">
            <AlertTriangle size={15} className="shrink-0" />
            <span>{errMsg}</span>
          </div>
        )}

        {/* BAGIAN 3: HASIL TARIF KURIR */}
        {rates.length > 0 && (
          <div className="space-y-2">
            <div className="text-xs font-extrabold text-[#111827] uppercase tracking-wide flex items-center gap-2">
              <Truck size={15} className="text-[#8E0E24]" />
              <span>Pilihan Tarif Ekspedisi ({rates.length} layanan)</span>
            </div>
            <div className="space-y-2 max-h-72 overflow-y-auto pr-1">
              {rates.map((r, idx) => (
                <div key={`${r.kode}-${r.kodeLayanan}-${idx}`} className="p-3 rounded-xl border border-[#E5E7EB] bg-white flex items-center justify-between gap-3 hover:border-[#8E0E24]/50">
                  <div className="min-w-0">
                    <div className="text-xs font-extrabold text-[#111827] truncate">
                      {r.kurir} · {r.layanan}
                    </div>
                    <div className="text-[11px] text-[#6B7280] mt-0.5">
                      Estimasi: {r.estimasi || "-"} · Kode: <span className="font-mono">{r.kode}/{r.kodeLayanan}</span>
                    </div>
                  </div>
                  <div className="flex items-center gap-2.5 shrink-0">
                    <div className="text-right">
                      <div className="text-xs font-extrabold text-[#8E0E24] tabular-nums">{fmtRp(r.harga)}</div>
                      <div className="text-[10px] text-[#6B7280]">ditanggung customer</div>
                    </div>
                    {onApplyCourier && (
                      <button
                        type="button"
                        onClick={() => {
                          onApplyCourier(`${r.kurir} ${r.layanan} (Est. ${fmtRp(r.harga)})`, r);
                          onClose?.();
                        }}
                        className="btn-secondary text-[11px] py-1 px-2.5"
                      >
                        <CheckCircle2 size={13} /> Pakai
                      </button>
                    )}
                  </div>
                </div>
              ))}
            </div>
          </div>
        )}
      </div>
    </SlideOverDrawer>
  );
}
