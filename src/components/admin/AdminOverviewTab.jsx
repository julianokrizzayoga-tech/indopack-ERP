import { useState, useEffect, useMemo } from "react";
import {
  FileText,
  ArrowUpRight,
  ArrowDownRight,
  Receipt,
  Truck,
  Boxes,
  Factory
} from "lucide-react";
import { fetchStoreApi } from "../../utils/api";
import DateRangePopover, { DATE_PRESETS, computePresetRange } from "../shared/DateRangePopover";
import CategoryDonutChart from "../shared/CategoryDonutChart";
import { BankLogoBadge, EkspedisiLogoBadge } from "../shared/BrandBadges";
import { computeAccountBalances, computeCashflowPeriodSummary, isVoidTx } from "../../utils/cashflowBalance";
import { DEFAULT_PRODUCTION_MACHINES, summarizeMachines } from "../shared/MachineManagerModal";

const fmtRp = (v) => `Rp ${Math.round(Number(v || 0)).toLocaleString("id-ID")}`;
const fmtShortRp = (v) => {
  const n = Number(v || 0);
  const abs = Math.abs(n);
  const sign = n < 0 ? "-" : "";
  if (abs >= 1_000_000_000) return `${sign}Rp ${(abs / 1_000_000_000).toFixed(1)}M`;
  if (abs >= 1_000_000) return `${sign}Rp ${(abs / 1_000_000).toFixed(1)}jt`;
  if (abs >= 1_000) return `${sign}Rp ${Math.round(abs / 1_000)}rb`;
  return `${sign}Rp ${Math.round(abs)}`;
};

const MONTH_SHORT_ID = ["Jan", "Feb", "Mar", "Apr", "Mei", "Jun", "Jul", "Agu", "Sep", "Okt", "Nov", "Des"];

function parseIsoDate(raw) {
  if (!raw) return null;
  const s = String(raw).slice(0, 10);
  const d = new Date(`${s}T00:00:00`);
  return Number.isNaN(d.getTime()) ? null : d;
}

function toIso(d) {
  return d.toISOString().slice(0, 10);
}

function ProjectionChart({ actualSeries, projectionSeries, color = "#8E0E24", fillTint = "rgba(142,14,36,0.08)" }) {
  const all = [...actualSeries, ...projectionSeries];
  const rawMax = Math.max(...all.map((p) => Number(p.value) || 0), 0);
  const maxVal = rawMax > 0 ? rawMax : 1_000_000;
  const minVal = Math.min(...all.map((p) => Number(p.value) || 0), 0);
  const span = Math.max(maxVal - minVal, 1_000_000);

  const W = 720;
  const H = 230;
  const padL = 68;
  const padR = 24;
  const padT = 18;
  const padB = 34;
  const plotW = W - padL - padR;
  const plotH = H - padT - padB;

  const totalCount = Math.max(all.length, 2);
  const getX = (idx) => padL + (idx / (totalCount - 1)) * plotW;
  const getY = (val) => padT + plotH - ((val - minVal) / span) * plotH;

  const actualCoords = actualSeries.map((p, i) => ({ ...p, x: getX(i), y: getY(p.value) }));
  const projStartIdx = Math.max(actualSeries.length - 1, 0);
  const projCoords = projectionSeries.map((p, i) => ({
    ...p,
    x: getX(projStartIdx + 1 + i),
    y: getY(p.value)
  }));

  const actualPath = actualCoords.map((c, i) => `${i === 0 ? "M" : "L"}${c.x.toFixed(1)},${c.y.toFixed(1)}`).join(" ");
  const areaPath =
    actualCoords.length > 0
      ? `${actualPath} L${actualCoords[actualCoords.length - 1].x.toFixed(1)},${(padT + plotH).toFixed(1)} L${actualCoords[0].x.toFixed(1)},${(padT + plotH).toFixed(1)} Z`
      : "";

  const projAnchor = actualCoords[actualCoords.length - 1];
  const projPath =
    projAnchor && projCoords.length > 0
      ? [`M${projAnchor.x.toFixed(1)},${projAnchor.y.toFixed(1)}`, ...projCoords.map((c) => `L${c.x.toFixed(1)},${c.y.toFixed(1)}`)].join(" ")
      : "";

  const yTicks = [0, 0.33, 0.66, 1].map((r) => {
    const val = minVal + span * r;
    return { val, y: getY(val) };
  });

  return (
    <div className="w-full overflow-x-auto">
      <svg viewBox={`0 0 ${W} ${H}`} className="chart-svg w-full min-w-[500px] h-[230px]">
        {yTicks.map((t, idx) => (
          <g key={idx}>
            <line x1={padL} y1={t.y} x2={W - padR} y2={t.y} className="chart-grid-line" stroke="#E5E7EB" strokeDasharray="3 3" />
            <text x={padL - 8} y={t.y + 4} textAnchor="end" fontSize="11" fill="#6B7280" className="tabular-nums">
              {fmtShortRp(t.val)}
            </text>
          </g>
        ))}

        {projAnchor && projCoords.length > 0 && (
          <g>
            <rect
              x={projAnchor.x}
              y={padT}
              width={W - padR - projAnchor.x}
              height={plotH}
              className="fill-slate-900/[0.04] dark:fill-slate-400/[0.08]"
            />
            <line
              x1={projAnchor.x}
              y1={padT}
              x2={projAnchor.x}
              y2={padT + plotH}
              className="stroke-[#CBD5E1] dark:stroke-[#334155]"
              strokeDasharray="4 4"
            />
          </g>
        )}

        {areaPath && <path d={areaPath} fill={fillTint} />}
        {actualPath && (
          <path d={actualPath} fill="none" stroke={color} strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round" />
        )}
        {projPath && (
          <path
            d={projPath}
            fill="none"
            stroke={color}
            strokeWidth="2.2"
            strokeDasharray="6 5"
            strokeLinecap="round"
            opacity="0.75"
          />
        )}

        {actualCoords.map((c, i) => (
          <g key={`a-${i}`}>
            <circle cx={c.x} cy={c.y} r="3.8" fill="#FFFFFF" stroke={color} strokeWidth="2.2">
              <title>{`${c.label}: ${fmtRp(c.value)}`}</title>
            </circle>
            {(actualCoords.length <= 8 || i % Math.ceil(actualCoords.length / 6) === 0 || i === actualCoords.length - 1) && (
              <text x={c.x} y={H - 10} textAnchor="middle" fontSize="11" fill="#6B7280">
                {c.label}
              </text>
            )}
          </g>
        ))}

        {projCoords.map((c, i) => (
          <g key={`p-${i}`}>
            <circle cx={c.x} cy={c.y} r="3.5" fill={color} opacity="0.75">
              <title>{`Proyeksi ${c.label}: ${fmtRp(c.value)}`}</title>
            </circle>
            <text x={c.x} y={H - 10} textAnchor="middle" fontSize="11" fill={color} fontWeight="600">
              {c.label}
            </text>
          </g>
        ))}
      </svg>
    </div>
  );
}

const METRIC_TABS = [
  { id: "INVOICE", label: "Omset Invoice" },
  { id: "PEMASUKAN", label: "Pemasukan" },
  { id: "PENGELUARAN", label: "Pengeluaran" },
  { id: "PIUTANG", label: "Piutang" },
  { id: "HUTANG", label: "Hutang" },
  { id: "NILAI_CUP", label: "Nilai Stok Cup" }
];

export default function AdminOverviewTab({ onSwitchTab, onOpenNewOrder }) {
  const [invoices, setInvoices] = useState([]);
  const [products, setProducts] = useState([]);
  const [suratJalan, setSuratJalan] = useState([]);
  const [workOrders, setWorkOrders] = useState([]);
  const [machines, setMachines] = useState(DEFAULT_PRODUCTION_MACHINES);
  const [transactions, setTransactions] = useState([]);
  const [saldoRekening, setSaldoRekening] = useState({});
  const [bankAccounts, setBankAccounts] = useState(() => {
    try {
      const raw = localStorage.getItem("indopack_bank_accounts");
      if (raw) {
        const parsed = JSON.parse(raw);
        if (Array.isArray(parsed)) return parsed.filter((b) => b && b.aktif !== false);
      }
    } catch {}
    return [];
  });
  const [hutangList, setHutangList] = useState([]);
  const [piutangManualList, setPiutangManualList] = useState([]);
  const [chartMode, setChartMode] = useState("BAR"); // BAR (Stitch #01) | LINE (Stitch #07)
  const [selectedBarYm, setSelectedBarYm] = useState(null);
  const [loading, setLoading] = useState(true);

  const todayStr = useMemo(() => toIso(new Date()), []);
  const monthStartStr = useMemo(() => {
    const n = new Date();
    return toIso(new Date(n.getFullYear(), n.getMonth(), 1));
  }, []);

  const [preset, setPreset] = useState("BULAN");
  const [dateFrom, setDateFrom] = useState(monthStartStr);
  const [dateTo, setDateTo] = useState(todayStr);
  const [activeMetric, setActiveMetric] = useState("INVOICE");

  useEffect(() => {
    setLoading(true);
    Promise.all([
      fetchStoreApi("/invoices"),
      fetchStoreApi("/products"),
      fetchStoreApi("/surat-jalan"),
      fetchStoreApi("/transactions"),
      fetchStoreApi("/transactions/saldo-rekening"),
      fetchStoreApi("/app-settings/bank_accounts"),
      fetchStoreApi("/hutang-piutang"),
      fetchStoreApi("/work-orders"),
      fetchStoreApi("/work-orders/machines")
    ])
      .then(([iRes, pRes, sjRes, tRes, sRes, bRes, hpRes, woRes, mcRes]) => {
        if (iRes?.success) setInvoices(iRes.data || []);
        if (pRes?.success) setProducts(pRes.data || []);
        if (sjRes?.success) setSuratJalan(sjRes.data || []);
        if (tRes?.success) setTransactions(tRes.data || []);
        if (sRes?.success && sRes.data) setSaldoRekening(sRes.data);
        if (bRes?.success && Array.isArray(bRes.data)) {
          setBankAccounts(bRes.data.filter((b) => b && b.aktif !== false));
        }
        if (hpRes?.success) {
          setHutangList(hpRes.data?.hutang || []);
          setPiutangManualList((hpRes.data?.piutang || []).filter((p) => p && p.source !== "invoice"));
        }
        if (woRes?.success) setWorkOrders(woRes.data || []);
        if (mcRes?.success && Array.isArray(mcRes.data) && mcRes.data.length > 0) setMachines(mcRes.data);
      })
      .finally(() => setLoading(false));
  }, []);

  const inRange = (rawDate) => {
    if (!dateFrom && !dateTo) return true;
    const d = parseIsoDate(rawDate);
    if (!d) return true;
    if (dateFrom) {
      const f = parseIsoDate(dateFrom);
      if (f && d < f) return false;
    }
    if (dateTo) {
      const t = parseIsoDate(dateTo);
      if (t && d > t) return false;
    }
    return true;
  };

  const filteredTx = useMemo(
    () => transactions.filter((t) => inRange(t.tanggal || t.date || t.createdAt)),
    [transactions, dateFrom, dateTo]
  );

  const filteredInvoices = useMemo(
    () => invoices.filter((inv) => inRange(inv.tanggal || inv.createdAt)),
    [invoices, dateFrom, dateTo]
  );

  const filteredHutang = useMemo(
    () => hutangList.filter((h) => inRange(h.tanggal || h.createdAt || h.jatuhTempo)),
    [hutangList, dateFrom, dateTo]
  );

  const txMasuk = useMemo(
    () =>
      filteredTx.filter((t) => {
        if (isVoidTx(t)) return false;
        const kat = String(t.kategori || t.category || "").toLowerCase();
        if (t.jenisTransaksi === "TRANSFER_ANTAR_REKENING" || kat.includes("transfer antar")) return false;
        const tp = String(t.type || t.tipe || "").toLowerCase();
        return tp === "in" || tp === "income" || tp === "masuk";
      }),
    [filteredTx]
  );

  const txKeluar = useMemo(
    () =>
      filteredTx.filter((t) => {
        if (isVoidTx(t)) return false;
        const kat = String(t.kategori || t.category || "").toLowerCase();
        if (t.jenisTransaksi === "TRANSFER_ANTAR_REKENING" || kat.includes("transfer antar")) return false;
        const tp = String(t.type || t.tipe || "").toLowerCase();
        return tp === "out" || tp === "expense" || tp === "keluar";
      }),
    [filteredTx]
  );

  const totalInvoiceOmset = useMemo(
    () => filteredInvoices.reduce((s, i) => s + Number(i.totalAmount ?? i.grandTotal ?? 0), 0),
    [filteredInvoices]
  );
  const belumLunasPeriode = useMemo(
    () => filteredInvoices.filter((i) => Number(i.sisaTagihan || 0) > 0 && i.status !== "paid" && i.status !== "lunas"),
    [filteredInvoices]
  );

  const accountBalances = useMemo(
    () => computeAccountBalances(transactions, bankAccounts),
    [transactions, bankAccounts]
  );

  const totalPemasukan = useMemo(() => {
    if (!dateFrom && !dateTo) {
      return accountBalances.totalPemasukan ?? (accountBalances.totalOpening + accountBalances.totalOpMasuk);
    }
    return computeCashflowPeriodSummary(transactions, bankAccounts, { dateFrom, dateTo }).totalMasuk;
  }, [dateFrom, dateTo, accountBalances, transactions, bankAccounts]);
  const totalPengeluaran = useMemo(
    () => txKeluar.reduce((s, t) => s + Number(t.nominal ?? t.amount ?? 0), 0),
    [txKeluar]
  );

  const totalUangKasBank = useMemo(() => {
    if (transactions.length > 0 || bankAccounts.length > 0) {
      return accountBalances.totalSaldoAktual;
    }
    const vals = Object.values(saldoRekening || {});
    if (vals.length > 0) return vals.reduce((s, v) => s + Number(v || 0), 0);
    return 0;
  }, [accountBalances, transactions.length, bankAccounts.length, saldoRekening]);

  const allUnpaidInv = useMemo(
    () =>
      invoices.filter((i) => {
        if (i?.isVoid) return false;
        const st = String(i.status || "").toLowerCase();
        if (st === "paid" || st === "lunas" || st === "void") return false;
        const sisa = Number(
          i.sisaTagihan ?? Math.max(0, Number(i.totalTagihan ?? i.totalAmount ?? i.grandTotal ?? 0) - Number(i.jumlahBayar ?? i.dpMasuk ?? 0))
        );
        return sisa > 0;
      }),
    [invoices]
  );
  const activeManualPiutangList = useMemo(
    () =>
      piutangManualList.filter(
        (p) => Math.max(0, Number(p.sisa ?? (Number(p.total || 0) - Number(p.sudahBayar || 0)))) > 0
      ),
    [piutangManualList]
  );

  const totalPiutangAll = useMemo(() => {
    const invSum = allUnpaidInv.reduce(
      (s, i) =>
        s +
        Number(
          i.sisaTagihan ?? Math.max(0, Number(i.totalTagihan ?? i.totalAmount ?? i.grandTotal ?? 0) - Number(i.jumlahBayar ?? i.dpMasuk ?? 0))
        ),
      0
    );
    const manualSum = activeManualPiutangList.reduce(
      (s, p) => s + Math.max(0, Number(p.sisa ?? (Number(p.total || 0) - Number(p.sudahBayar || 0)))),
      0
    );
    return invSum + manualSum;
  }, [allUnpaidInv, activeManualPiutangList]);

  const allActiveHutang = useMemo(
    () =>
      hutangList.filter((h) => {
        if (h?.isVoid) return false;
        if (String(h.tipe || "HUTANG").toUpperCase() === "PIUTANG") return false;
        const st = String(h.status || "").toLowerCase();
        if (st === "lunas" || st === "done" || st === "void") return false;
        const sisa = Number(h.sisa ?? h.sisaHutang ?? h.total ?? h.nominal ?? h.totalNilai ?? 0);
        return sisa > 0;
      }),
    [hutangList]
  );
  const totalHutangAll = useMemo(
    () =>
      allActiveHutang.reduce(
        (s, h) => s + Math.max(0, Number(h.sisa ?? h.sisaHutang ?? h.total ?? h.nominal ?? h.totalNilai ?? 0)),
        0
      ),
    [allActiveHutang]
  );

  const totalStok = useMemo(
    () => products.reduce((s, p) => s + Math.max(0, Number(p.stock) || 0), 0),
    [products]
  );
  const nilaiStokCupBeli = useMemo(
    () =>
      products.reduce((s, p) => {
        const qty = Math.max(0, Number(p.stock) || 0);
        const hpp = Number(p.costPrice ?? p.hargaBeli ?? Math.round((Number(p.price) || 0) * 0.68));
        return s + qty * hpp;
      }, 0),
    [products]
  );
  const potensiNilaiJualCup = useMemo(
    () =>
      products.reduce((s, p) => {
        const qty = Math.max(0, Number(p.stock) || 0);
        return s + qty * Number(p.price || 0);
      }, 0),
    [products]
  );

  const totalKekayaanBersih = totalUangKasBank + totalPiutangAll + nilaiStokCupBeli - totalHutangAll;
  const criticalSkus = products.filter((p) => (Number(p.stock) || 0) <= 1000);

  const buildSeries = (items, getDate, getVal) => {
    const map = new Map();
    items.forEach((it) => {
      const d = parseIsoDate(getDate(it));
      const key = d ? toIso(d) : todayStr;
      map.set(key, (map.get(key) || 0) + Number(getVal(it) || 0));
    });
    const sortedKeys = Array.from(map.keys()).sort();
    let actual = [];
    if (sortedKeys.length === 0) {
      actual = [
        { label: "P-3", value: 0 },
        { label: "P-2", value: 0 },
        { label: "P-1", value: 0 },
        { label: "Kini", value: 0 }
      ];
    } else if (sortedKeys.length <= 10) {
      actual = sortedKeys.map((k) => ({ label: k.slice(5), value: map.get(k) || 0 }));
    } else {
      const bucketSize = Math.ceil(sortedKeys.length / 6);
      for (let i = 0; i < sortedKeys.length; i += bucketSize) {
        const slice = sortedKeys.slice(i, i + bucketSize);
        const sum = slice.reduce((acc, k) => acc + (map.get(k) || 0), 0);
        actual.push({ label: slice[0].slice(5), value: sum });
      }
    }

    const n = actual.length;
    const avg = actual.reduce((s, a) => s + a.value, 0) / Math.max(n, 1);
    const firstHalf = actual.slice(0, Math.max(1, Math.floor(n / 2)));
    const secondHalf = actual.slice(Math.max(1, Math.floor(n / 2)));
    const avg1 = firstHalf.reduce((s, a) => s + a.value, 0) / Math.max(firstHalf.length, 1);
    const avg2 = secondHalf.reduce((s, a) => s + a.value, 0) / Math.max(secondHalf.length, 1);
    const stepDelta = (avg2 - avg1) / Math.max(n / 2, 1);
    const lastVal = actual[n - 1]?.value ?? avg;

    const projection = [1, 2, 3].map((step) => ({
      label: `Proy +${step}`,
      value: Math.max(0, Math.round(lastVal + stepDelta * step * 0.65))
    }));

    const growthPct = avg1 > 0 ? Math.round(((avg2 - avg1) / avg1) * 100) : 0;
    const projected30d = Math.round(projection.reduce((s, p) => s + p.value, 0));

    return { actual, projection, avg, growthPct, projected30d };
  };

  const seriesMap = useMemo(() => {
    const inv = buildSeries(filteredInvoices, (i) => i.tanggal || i.createdAt, (i) => i.totalAmount ?? i.grandTotal ?? 0);
    const masuk = buildSeries(txMasuk, (t) => t.tanggal || t.date || t.createdAt, (t) => t.nominal ?? t.amount ?? 0);
    const keluar = buildSeries(txKeluar, (t) => t.tanggal || t.date || t.createdAt, (t) => t.nominal ?? t.amount ?? 0);
    const piutang = buildSeries(belumLunasPeriode, (i) => i.tanggal || i.createdAt, (i) => i.sisaTagihan || 0);
    const hutang = buildSeries(
      filteredHutang.filter((h) => String(h.status || "").toLowerCase() !== "lunas"),
      (h) => h.tanggal || h.createdAt || h.jatuhTempo,
      (h) => h.sisaHutang ?? h.nominal ?? h.totalNilai ?? 0
    );

    const topCup = [...products]
      .map((p) => {
        const qty = Math.max(0, Number(p.stock) || 0);
        const hpp = Number(p.costPrice || Math.round((Number(p.price) || 0) * 0.68));
        return { label: String(p.sku || p.name || p.nama || "SKU").slice(0, 8), value: qty * hpp };
      })
      .sort((a, b) => b.value - a.value)
      .slice(0, 6);
    const cupAvg = topCup.reduce((s, x) => s + x.value, 0) / Math.max(topCup.length, 1);
    const cupSeries = {
      actual: topCup.length >= 2 ? topCup : [{ label: "Stok", value: nilaiStokCupBeli }, { label: "Target", value: nilaiStokCupBeli }],
      projection: [
        { label: "Restock +1", value: Math.round(cupAvg * 1.05) },
        { label: "Restock +2", value: Math.round(cupAvg * 1.1) }
      ],
      avg: cupAvg,
      growthPct: 0,
      projected30d: nilaiStokCupBeli
    };

    return { INVOICE: inv, PEMASUKAN: masuk, PENGELUARAN: keluar, PIUTANG: piutang, HUTANG: hutang, NILAI_CUP: cupSeries };
  }, [filteredInvoices, txMasuk, txKeluar, belumLunasPeriode, filteredHutang, products, nilaiStokCupBeli]);

  const metricMeta = {
    INVOICE: {
      title: "Analitik Omset Invoice",
      color: "#8E0E24",
      fillTint: "rgba(142,14,36,0.08)",
      total: totalInvoiceOmset,
      countLabel: `${filteredInvoices.length} invoice • ${belumLunasPeriode.length} belum lunas`,
      targetTab: "penjualan",
      targetLabel: "Buka Penjualan"
    },
    PEMASUKAN: {
      title: "Analitik Pemasukan Kas",
      color: "#059669",
      fillTint: "rgba(5,150,105,0.09)",
      total: totalPemasukan,
      countLabel: `${txMasuk.length} transaksi masuk`,
      targetTab: "keuangan",
      targetLabel: "Buka Keuangan"
    },
    PENGELUARAN: {
      title: "Analitik Pengeluaran Operasional",
      color: "#DC2626",
      fillTint: "rgba(220,38,38,0.08)",
      total: totalPengeluaran,
      countLabel: `${txKeluar.length} transaksi keluar`,
      targetTab: "keuangan",
      targetLabel: "Buka Keuangan"
    },
    PIUTANG: {
      title: "Analitik Piutang Pelanggan",
      color: "#2563EB",
      fillTint: "rgba(37,99,235,0.08)",
      total: totalPiutangAll,
      countLabel: `${allUnpaidInv.length} faktur belum lunas`,
      targetTab: "penjualan",
      targetLabel: "Kelola Piutang"
    },
    HUTANG: {
      title: "Analitik Hutang Supplier",
      color: "#D97706",
      fillTint: "rgba(217,119,6,0.09)",
      total: totalHutangAll,
      countLabel: `${allActiveHutang.length} tagihan supplier aktif`,
      targetTab: "keuangan",
      targetLabel: "Buka Hutang"
    },
    NILAI_CUP: {
      title: "Valuasi Stok Cup (Harga Beli)",
      color: "#0F766E",
      fillTint: "rgba(15,118,110,0.09)",
      total: nilaiStokCupBeli,
      countLabel: `${products.length} SKU • ${totalStok.toLocaleString("id-ID")} pcs`,
      targetTab: "gudang",
      targetLabel: "Buka Gudang"
    }
  };

  const activeBreakdown = useMemo(() => {
    const groups = new Map();
    if (activeMetric === "INVOICE") {
      filteredInvoices.forEach((i) => {
        const k = i.customerName || "Pelanggan B2B";
        groups.set(k, (groups.get(k) || 0) + Number(i.totalAmount ?? i.grandTotal ?? 0));
      });
    } else if (activeMetric === "PEMASUKAN") {
      txMasuk.forEach((t) => {
        const k = t.category || t.kategori || "Pelunasan B2B";
        groups.set(k, (groups.get(k) || 0) + Number(t.nominal ?? t.amount ?? 0));
      });
    } else if (activeMetric === "PENGELUARAN") {
      txKeluar.forEach((t) => {
        const k = t.category || t.kategori || "Operasional Pabrik";
        groups.set(k, (groups.get(k) || 0) + Number(t.nominal ?? t.amount ?? 0));
      });
    } else if (activeMetric === "PIUTANG") {
      allUnpaidInv.forEach((i) => {
        const k = i.customerName || "Pelanggan B2B";
        groups.set(k, (groups.get(k) || 0) + Number(i.sisaTagihan || 0));
      });
    } else if (activeMetric === "HUTANG") {
      allActiveHutang.forEach((h) => {
        const k = h.supplier || h.namaSupplier || "Supplier Bahan";
        groups.set(k, (groups.get(k) || 0) + Number(h.sisaHutang ?? h.nominal ?? h.totalNilai ?? 0));
      });
    } else {
      products.forEach((p) => {
        const qty = Math.max(0, Number(p.stock) || 0);
        const hpp = Number(p.costPrice || Math.round((Number(p.price) || 0) * 0.68));
        groups.set(p.name || p.nama || p.sku || "SKU", qty * hpp);
      });
    }
    const list = Array.from(groups.entries())
      .map(([label, value]) => ({ label, value }))
      .sort((a, b) => b.value - a.value)
      .slice(0, 4);
    const maxV = Math.max(...list.map((l) => l.value), 1);
    return list.map((l) => ({ ...l, pct: Math.round((l.value / maxV) * 100) }));
  }, [activeMetric, filteredInvoices, txMasuk, txKeluar, allUnpaidInv, allActiveHutang, products]);

  // Operational summary table rows (Invoices + Transactions merged, latest 8)
  const operationalRows = useMemo(() => {
    const invRows = filteredInvoices.map((inv) => ({
      id: `inv-${inv.id}`,
      tanggal: String(inv.tanggal || inv.createdAt || "-").slice(0, 10),
      ref: inv.nomorInvoice || inv.id,
      pihak: inv.customerName || "Pelanggan B2B",
      jenis: "Faktur Penjualan",
      status: inv.status === "paid" || inv.status === "lunas" ? "Lunas" : "Belum Lunas",
      statusTone: inv.status === "paid" || inv.status === "lunas" ? "ok" : "warn",
      nominal: Number(inv.totalAmount ?? inv.grandTotal ?? 0),
      tab: "penjualan"
    }));
    const txRows = filteredTx.map((t, idx) => {
      const tp = String(t.type || t.tipe || "").toLowerCase();
      const isIn = tp === "in" || tp === "income" || tp === "masuk";
      return {
        id: `tx-${t.id || idx}`,
        tanggal: String(t.tanggal || t.date || t.createdAt || "-").slice(0, 10),
        ref: t.rekening || "Kas",
        pihak: t.description || t.keterangan || t.category || "Mutasi Kas",
        jenis: isIn ? "Kas Masuk" : "Kas Keluar",
        status: isIn ? "Masuk" : "Keluar",
        statusTone: isIn ? "ok" : "danger",
        nominal: Number(t.nominal ?? t.amount ?? 0),
        tab: "keuangan"
      };
    });
    return [...invRows, ...txRows]
      .sort((a, b) => String(b.tanggal).localeCompare(String(a.tanggal)))
      .slice(0, 8);
  }, [filteredInvoices, filteredTx]);

  const currentSeries = seriesMap[activeMetric];
  const currentMeta = metricMeta[activeMetric];

  const pendingSuratJalanCount = suratJalan.filter(
    (s) => String(s.status || "").toUpperCase() !== "DITERIMA"
  ).length;
  const totalActionItems =
    allUnpaidInv.length + activeManualPiutangList.length + criticalSkus.length + allActiveHutang.length + pendingSuratJalanCount;

  const firstUnpaid = allUnpaidInv[0];
  const firstCritical = criticalSkus[0];
  const priorityAlert =
    allUnpaidInv.length + activeManualPiutangList.length > 0
      ? {
          tag: "PIUTANG BELUM LUNAS · PRIORITAS",
          title: firstUnpaid
            ? `${allUnpaidInv.length + activeManualPiutangList.length} Tagihan Aktif · ${firstUnpaid?.nomorInvoice || firstUnpaid?.id || "-"}`
            : `${activeManualPiutangList.length} Piutang Awal / Luar Aktif`,
          desc: `${firstUnpaid?.customerName || activeManualPiutangList[0]?.pihak || "Pelanggan B2B"} · Total sisa ${fmtRp(totalPiutangAll)} menunggu pelunasan.`,
          tab: "keuangan",
          path: "/cashflow/piutang"
        }
      : criticalSkus.length > 0
      ? {
          tag: "STOK KRITIS · PERLU RESTOCK",
          title: `${criticalSkus.length} dari ${products.length} SKU Menipis (≤ 1.000 pcs)`,
          desc: `${firstCritical?.name || firstCritical?.nama || "SKU Produk"} tersisa ${Number(
            firstCritical?.stock || 0
          ).toLocaleString("id-ID")} pcs.`,
          tab: "gudang",
          path: "/stok"
        }
      : allActiveHutang.length > 0
      ? {
          tag: "TAGIHAN SUPPLIER AKTIF",
          title: `${allActiveHutang.length} Tagihan Supplier Terbuka`,
          desc: `Total kewajiban ${fmtRp(totalHutangAll)} menunggu pembayaran.`,
          tab: "keuangan",
          path: "/cashflow/hutang"
        }
      : {
          tag: "STATUS OPERASIONAL TERKENDALI",
          title: "Tidak Ada Antrean Mendesak",
          desc: "Seluruh faktur, stok gudang, dan pengiriman terpantau aman.",
          tab: "penjualan",
          path: "/penjualan"
        };

  const actionRows = [
    {
      id: "unpaid",
      label: `${allUnpaidInv.length + activeManualPiutangList.length} Piutang menunggu pelunasan`,
      pill: "Tagih",
      tone: allUnpaidInv.length + activeManualPiutangList.length > 0 ? "bg-[#FEF3C7] text-[#B45309]" : "bg-[#F2F4F7] text-[#4B5563]",
      icon: FileText,
      tab: "keuangan",
      path: "/cashflow/piutang"
    },
    {
      id: "critical",
      label: `${criticalSkus.length} SKU kritis (Stok ≤ 1.000 pcs)`,
      pill: "Buat PO",
      tone: criticalSkus.length > 0 ? "bg-[#FDF2F4] text-[#8E0E24]" : "bg-[#F2F4F7] text-[#4B5563]",
      icon: Boxes,
      tab: "gudang",
      path: "/stok"
    },
    {
      id: "hutang",
      label: `${allActiveHutang.length} Tagihan supplier terbuka`,
      pill: "Review",
      tone: allActiveHutang.length > 0 ? "bg-[#EFF6FF] text-[#1D4ED8]" : "bg-[#F2F4F7] text-[#4B5563]",
      icon: Receipt,
      tab: "keuangan",
      path: "/cashflow/hutang"
    },
    {
      id: "sj",
      label: `${suratJalan.length} Pengiriman & surat jalan`,
      pill: "Lacak",
      tone: "bg-[#F2F4F7] text-[#4B5563]",
      icon: Truck,
      tab: "surat_jalan",
      path: "/surat-jalan"
    }
  ];

  return (
    <div className="space-y-5">
      {/* 1-Row Period Filter Bar with Calendar Popover */}
      <div className="bento-card px-4 py-3 flex flex-wrap items-center justify-between gap-3">
        <div className="flex items-center gap-1.5 flex-wrap">
          {DATE_PRESETS.map((p) => (
            <button
              key={p.id}
              type="button"
              onClick={() => {
                const { from, to } = computePresetRange(p.id);
                setPreset(p.id);
                setDateFrom(from);
                setDateTo(to);
              }}
              className={`px-3.5 py-1.5 rounded-full text-xs font-semibold transition-colors cursor-pointer whitespace-nowrap ${
                preset === p.id
                  ? "bg-[#8E0E24] text-white"
                  : "bg-[#F3F4F6] text-[#111827] hover:bg-[#E5E7EB]"
              }`}
            >
              {p.label}
            </button>
          ))}
        </div>

        <DateRangePopover
          dateFrom={dateFrom}
          dateTo={dateTo}
          preset={preset}
          onChange={({ from, to, preset: nextP }) => {
            setDateFrom(from);
            setDateTo(to);
            setPreset(nextP);
          }}
        />
      </div>

      {/* Row 1: 5 Equal White Desktop KPI Cards (Clickable Drill-Down -> Modul Terkait) */}
      <div className="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-5 items-stretch gap-4">
        {/* KPI 1: Ekuitas Bersih Usaha -> Cashflow Arus Kas */}
        <button
          type="button"
          onClick={() => onSwitchTab("keuangan", "/cashflow")}
          title="Buka Cashflow → Arus Kas & Multi-Bank"
          className="group text-left rounded-[16px] border border-[#E5E7EB] hover:border-[#8E0E24] hover:ring-1 hover:ring-[#8E0E24]/20 bg-white p-4 shadow-[0_1px_3px_rgba(17,24,39,0.04)] flex h-full flex-col justify-between transition-all cursor-pointer"
        >
          <div className="flex items-center justify-between gap-2">
            <span className="text-xs text-[#6B7280] group-hover:text-[#111827] whitespace-nowrap">Ekuitas Bersih Usaha</span>
            <ArrowUpRight size={14} className="text-[#9CA3AF] transition-transform group-hover:translate-x-0.5 group-hover:-translate-y-0.5 group-hover:text-[#8E0E24]" aria-hidden="true" />
          </div>
          <div className="mt-2.5 flex flex-col items-start gap-2">
            <span className="text-[20px] leading-7 tracking-[-0.3px] font-bold tabular-nums text-[#8E0E24] whitespace-nowrap">
              {loading ? "..." : fmtRp(totalKekayaanBersih)}
            </span>
            <span className="inline-flex items-center whitespace-nowrap rounded-full bg-[#ECFDF3] px-2.5 py-0.5 text-[11px] font-semibold tabular-nums text-[#0C844B]">
              Kas &amp; Bank {fmtShortRp(totalUangKasBank)}
            </span>
          </div>
        </button>

        {/* KPI 2: Total Invoice -> Penjualan & Daftar Invoice */}
        <button
          type="button"
          onClick={() => onSwitchTab("penjualan", "/penjualan")}
          title="Buka Penjualan & Daftar Invoice"
          className="group text-left rounded-[16px] border border-[#E5E7EB] hover:border-[#8E0E24] hover:ring-1 hover:ring-[#8E0E24]/20 bg-white p-4 shadow-[0_1px_3px_rgba(17,24,39,0.04)] flex h-full flex-col justify-between transition-all cursor-pointer"
        >
          <div className="flex items-center justify-between gap-2">
            <span className="text-xs text-[#6B7280] group-hover:text-[#111827] whitespace-nowrap">Total Invoice</span>
            <ArrowUpRight size={14} className="text-[#9CA3AF] transition-transform group-hover:translate-x-0.5 group-hover:-translate-y-0.5 group-hover:text-[#8E0E24]" aria-hidden="true" />
          </div>
          <div className="mt-2.5 flex flex-col items-start gap-2">
            <span className="text-[20px] leading-7 tracking-[-0.3px] font-bold tabular-nums text-[#111827] whitespace-nowrap">
              {loading ? "..." : fmtRp(totalInvoiceOmset)}
            </span>
            <span className="text-xs text-[#4B5563] tabular-nums whitespace-nowrap">
              {filteredInvoices.length} invoice aktif
            </span>
          </div>
        </button>

        {/* KPI 3: Total Piutang Aktif -> Cashflow Tab Piutang */}
        <button
          type="button"
          onClick={() => onSwitchTab("keuangan", "/cashflow/piutang")}
          title="Lihat Rincian Piutang (Invoice Customer & Piutang Awal/Luar)"
          className="group text-left rounded-[16px] border border-[#E5E7EB] hover:border-[#8E0E24] hover:ring-1 hover:ring-[#8E0E24]/20 bg-white p-4 shadow-[0_1px_3px_rgba(17,24,39,0.04)] flex h-full flex-col justify-between transition-all cursor-pointer"
        >
          <div className="flex items-center justify-between gap-2">
            <span className="text-xs text-[#6B7280] group-hover:text-[#111827] whitespace-nowrap">Total Piutang Aktif</span>
            <ArrowUpRight size={14} className="text-[#9CA3AF] transition-transform group-hover:translate-x-0.5 group-hover:-translate-y-0.5 group-hover:text-[#8E0E24]" aria-hidden="true" />
          </div>
          <div className="mt-2.5 flex flex-col items-start gap-2">
            <span className="text-[20px] leading-7 tracking-[-0.3px] font-bold tabular-nums text-[#B45309] whitespace-nowrap">
              {loading ? "..." : fmtRp(totalPiutangAll)}
            </span>
            <span className="inline-flex items-center whitespace-nowrap rounded-full bg-[#FEF3C7] px-2.5 py-0.5 text-[11px] font-semibold tabular-nums text-[#B45309]">
              {allUnpaidInv.length + activeManualPiutangList.length} belum lunas · Rincian &rsaquo;
            </span>
          </div>
        </button>

        {/* KPI 4: Total Hutang Supplier -> Cashflow Tab Hutang */}
        <button
          type="button"
          onClick={() => onSwitchTab("keuangan", "/cashflow/hutang")}
          title="Buka Cashflow → Tab Hutang Supplier"
          className="group text-left rounded-[16px] border border-[#E5E7EB] hover:border-[#8E0E24] hover:ring-1 hover:ring-[#8E0E24]/20 bg-white p-4 shadow-[0_1px_3px_rgba(17,24,39,0.04)] flex h-full flex-col justify-between transition-all cursor-pointer"
        >
          <div className="flex items-center justify-between gap-2">
            <span className="text-xs text-[#6B7280] group-hover:text-[#111827] whitespace-nowrap">Total Hutang Supplier</span>
            <ArrowUpRight size={14} className="text-[#9CA3AF] transition-transform group-hover:translate-x-0.5 group-hover:-translate-y-0.5 group-hover:text-[#8E0E24]" aria-hidden="true" />
          </div>
          <div className="mt-2.5 flex flex-col items-start gap-2">
            <span className="text-[20px] leading-7 tracking-[-0.3px] font-bold tabular-nums text-[#111827] whitespace-nowrap">
              {loading ? "..." : fmtRp(totalHutangAll)}
            </span>
            <span className="text-xs text-[#4B5563] tabular-nums whitespace-nowrap">
              {allActiveHutang.length} tagihan berjalan
            </span>
          </div>
        </button>

        {/* KPI 5: Nilai Stok (FIFO) -> Stok Gudang & Master SKU */}
        <button
          type="button"
          onClick={() => onSwitchTab("gudang", "/stok")}
          title="Buka Stok Gudang & Master SKU"
          className="group text-left rounded-[16px] border border-[#E5E7EB] hover:border-[#8E0E24] hover:ring-1 hover:ring-[#8E0E24]/20 bg-white p-4 shadow-[0_1px_3px_rgba(17,24,39,0.04)] flex h-full flex-col justify-between transition-all cursor-pointer"
        >
          <div className="flex items-center justify-between gap-2">
            <span className="text-xs text-[#6B7280] group-hover:text-[#111827] whitespace-nowrap">Nilai Stok (FIFO)</span>
            <ArrowUpRight size={14} className="text-[#9CA3AF] transition-transform group-hover:translate-x-0.5 group-hover:-translate-y-0.5 group-hover:text-[#8E0E24]" aria-hidden="true" />
          </div>
          <div className="mt-2.5 flex flex-col items-start gap-2">
            <span className="text-[20px] leading-7 tracking-[-0.3px] font-bold tabular-nums text-[#0C844B] whitespace-nowrap">
              {loading ? "..." : fmtRp(nilaiStokCupBeli)}
            </span>
            <span className="text-xs text-[#4B5563] tabular-nums whitespace-nowrap">
              {totalStok.toLocaleString("id-ID")} pcs · {products.length} SKU
            </span>
          </div>
        </button>
      </div>

      {/* Row 2: Grafik Analitik + 2 Kartu Bawah (8 cols) + Perlu Tindakan, Rekening & Komposisi (4 cols) */}
      <div className="grid grid-cols-1 xl:grid-cols-12 gap-5">
        <div className="xl:col-span-8 flex flex-col gap-5">
          <div className="bento-card p-5 space-y-4">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <div className="flex items-center gap-4 flex-wrap">
                <h2 className="text-[15px] leading-[22px] tracking-[-0.2px] font-bold text-[#111827] whitespace-nowrap">
                  {chartMode === "BAR" ? "Arus Kas & Proyeksi" : currentMeta.title}
                </h2>
                {chartMode === "BAR" ? (
                  <div className="flex items-center gap-3 flex-wrap text-xs text-[#4B5563]">
                    <span className="inline-flex items-center gap-1.5 whitespace-nowrap">
                      <span className="h-2.5 w-2.5 rounded-full bg-[#0D8A4E]" aria-hidden="true" />
                      Kas Masuk
                    </span>
                    <span className="inline-flex items-center gap-1.5 whitespace-nowrap">
                      <span className="h-2.5 w-2.5 rounded-full bg-[#8E0E24]" aria-hidden="true" />
                      Kas Keluar
                    </span>
                    <span className="inline-flex items-center gap-1.5 whitespace-nowrap">
                      <span className="h-2.5 w-2.5 rounded-sm border border-dashed border-[#6B7280] bg-[#F2F4F7]" aria-hidden="true" />
                      Proyeksi / Jadwal
                    </span>
                  </div>
                ) : (
                  <span
                    className="inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full text-[11px] font-semibold tabular-nums"
                    style={{ backgroundColor: `${currentMeta.color}14`, color: currentMeta.color }}
                  >
                    {currentSeries.growthPct >= 0 ? <ArrowUpRight size={12} /> : <ArrowDownRight size={12} />}
                    {currentSeries.growthPct >= 0 ? "+" : ""}
                    {currentSeries.growthPct}% tren
                  </span>
                )}
              </div>
              <div className="flex items-center gap-2.5">
                <div className="inline-flex items-center rounded-full border border-[#E5E7EB] bg-[#F2F4F7] p-0.5 text-[11px] font-semibold">
                  <button
                    type="button"
                    onClick={() => setChartMode("BAR")}
                    className={`px-2.5 py-1 rounded-full cursor-pointer transition-colors ${
                      chartMode === "BAR" ? "bg-white text-[#111827] shadow-xs" : "text-[#6B7280]"
                    }`}
                  >
                    Batang
                  </button>
                  <button
                    type="button"
                    onClick={() => setChartMode("LINE")}
                    className={`px-2.5 py-1 rounded-full cursor-pointer transition-colors ${
                      chartMode === "LINE" ? "bg-white text-[#111827] shadow-xs" : "text-[#6B7280]"
                    }`}
                  >
                    Tren
                  </button>
                </div>
                <button
                  type="button"
                  onClick={() => onSwitchTab(currentMeta.targetTab)}
                  className="whitespace-nowrap text-[12.5px] font-semibold text-[#8E0E24] hover:text-[#760B1E] cursor-pointer"
                >
                  Analitik Lengkap &rsaquo;
                </button>
              </div>
            </div>

            {chartMode === "BAR" ? (() => {
              const txByYm = new Map();
              for (const t of transactions) {
                const ym = String(t.tanggal || t.date || t.createdAt || "").slice(0, 7);
                if (!/^\d{4}-\d{2}$/.test(ym)) continue;
                const row = txByYm.get(ym) || { masuk: 0, keluar: 0 };
                const nom = Number(t.nominal ?? t.amount ?? 0);
                const tp = String(t.type || t.tipe || "").toLowerCase();
                if (tp === "in" || tp === "income" || tp === "masuk") row.masuk += nom;
                else row.keluar += nom;
                txByYm.set(ym, row);
              }
              const anchor = new Date();
              const actualMonths = Array.from({ length: 6 }, (_, i) => {
                const d = new Date(anchor.getFullYear(), anchor.getMonth() - (5 - i), 1);
                const ym = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}`;
                const v = txByYm.get(ym) || { masuk: 0, keluar: 0 };
                return {
                  ym,
                  shortLabel: MONTH_SHORT_ID[d.getMonth()],
                  fullLabel: `${MONTH_SHORT_ID[d.getMonth()]} ${d.getFullYear()} · Aktual`,
                  masuk: v.masuk,
                  keluar: v.keluar,
                  isCurrent: i === 5,
                  isForecast: false
                };
              });
              const populated = actualMonths.filter((m) => m.masuk > 0 || m.keluar > 0);
              const avgIn = populated.length
                ? Math.round(populated.reduce((s, m) => s + m.masuk, 0) / populated.length)
                : 0;
              const avgOut = populated.length
                ? Math.round(populated.reduce((s, m) => s + m.keluar, 0) / populated.length)
                : 0;
              const forecastMonths = [1, 2, 3].map((step) => {
                const d = new Date(anchor.getFullYear(), anchor.getMonth() + step, 1);
                const ym = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}`;
                return {
                  ym,
                  shortLabel: MONTH_SHORT_ID[d.getMonth()],
                  fullLabel: `${MONTH_SHORT_ID[d.getMonth()]} ${d.getFullYear()} · Proyeksi`,
                  masuk: Math.round(avgIn * (1 + step * 0.04)),
                  keluar: Math.round(avgOut * (1 + step * 0.02)),
                  isCurrent: false,
                  isForecast: true
                };
              });
              const bars = [...actualMonths, ...forecastMonths];
              const rawMax = Math.max(0, ...bars.map((b) => Math.max(b.masuk, b.keluar)));
              const yMax = rawMax > 0 ? rawMax : 3_000_000;
              const yTicks = [yMax, Math.round((yMax * 2) / 3), Math.round(yMax / 3), 0];
              const hoveredBar = selectedBarYm ? bars.find((b) => b.ym === selectedBarYm) : null;
              const activeBar = hoveredBar || actualMonths[actualMonths.length - 1];
              const netActive = activeBar.masuk - activeBar.keluar;

              return (
                <div className="space-y-3">
                  <div className="relative mt-1 pt-3">
                    <div className="flex">
                      {/* Y-Axis Labels */}
                      <div className="flex w-16 shrink-0 flex-col justify-between pb-7 pr-3 text-right text-[11px] font-semibold tabular-nums text-[#6B7280]">
                        {yTicks.map((val, i) => (
                          <span key={i}>{fmtShortRp(val)}</span>
                        ))}
                      </div>

                      {/* Plot Area */}
                      <div className="relative flex-1">
                        {/* 4 Horizontal Gridlines */}
                        <div className="pointer-events-none absolute inset-0 bottom-7 flex flex-col justify-between">
                          <div className="border-b border-[#E5E7EB]" />
                          <div className="border-b border-dashed border-[#E5E7EB]" />
                          <div className="border-b border-dashed border-[#E5E7EB]" />
                          <div className="border-b border-[#E5E7EB]" />
                        </div>

                        {/* Vertical Dashed Divider "Hari Ini" between 6th actual and 1st forecast column */}
                        <div
                          className="pointer-events-none absolute bottom-7 top-0 z-10 flex flex-col items-center"
                          style={{ left: "66.66%" }}
                        >
                          <span className="-mt-3 whitespace-nowrap rounded-full border border-[#F5C2C7] bg-[#FDF2F4] px-2 py-0.5 text-[10.5px] font-semibold text-[#8E0E24]">
                            Hari Ini
                          </span>
                          <div className="h-full w-px border-l border-dashed border-[#8E0E24]/70" />
                        </div>

                        {/* Interactive Stitch Floating Card (when bar hovered/clicked, or clean idle pill if Rp 0) */}
                        {hoveredBar ? (
                          <div className="pointer-events-none absolute right-2 top-2 z-20 w-56 rounded-[12px] border border-[#E5E7EB] bg-white p-3 shadow-[0_8px_24px_rgba(17,24,39,0.08)]">
                            <div className="mb-2 border-b border-[#E5E7EB] pb-1.5 text-[12.5px] font-bold text-[#111827] whitespace-nowrap">
                              {hoveredBar.fullLabel}
                            </div>
                            <div className="space-y-1 text-[11px]">
                              <div className="flex items-center justify-between gap-2">
                                <span className="inline-flex items-center gap-1.5 text-[#4B5563]">
                                  <span className="h-2 w-2 rounded-full bg-[#0D8A4E]" />
                                  Kas Masuk
                                </span>
                                <span className="font-semibold tabular-nums text-[#111827]">{fmtRp(hoveredBar.masuk)}</span>
                              </div>
                              <div className="flex items-center justify-between gap-2">
                                <span className="inline-flex items-center gap-1.5 text-[#4B5563]">
                                  <span className="h-2 w-2 rounded-full bg-[#8E0E24]" />
                                  Kas Keluar
                                </span>
                                <span className="font-semibold tabular-nums text-[#111827]">{fmtRp(hoveredBar.keluar)}</span>
                              </div>
                              <div className="mt-1 flex items-center justify-between gap-2 border-t border-[#E5E7EB] pt-1">
                                <span className="font-semibold text-[#111827]">Selisih Bersih</span>
                                <span
                                  className={`font-bold tabular-nums ${
                                    netActive >= 0 ? "text-[#0C844B]" : "text-[#8E0E24]"
                                  }`}
                                >
                                  {netActive >= 0 ? "+" : ""}
                                  {fmtRp(netActive)}
                                </span>
                              </div>
                            </div>
                          </div>
                        ) : (
                          rawMax === 0 && (
                            <div className="pointer-events-none absolute inset-x-0 top-12 z-20 flex justify-center">
                              <span className="rounded-full border border-[#E5E7EB] bg-white px-3 py-1 text-xs font-medium text-[#6B7280] shadow-xs">
                                Belum ada transaksi arus kas tercatat — impor mutasi atau catat transaksi di Keuangan
                              </span>
                            </div>
                          )
                        )}

                        {/* 9 Monthly Bar Columns (scroll horizontal halus di HP kecil agar label tidak bertumpuk) */}
                        <div className="overflow-x-auto pb-1">
                        <div className="min-w-[440px]">
                        <div className="relative z-0 grid h-[220px] grid-cols-9 items-end gap-2 pb-7 pt-2">
                          {bars.map((b) => {
                            const hInPct = b.masuk > 0 ? Math.max(5, Math.round((b.masuk / yMax) * 100)) : 0;
                            const hOutPct = b.keluar > 0 ? Math.max(5, Math.round((b.keluar / yMax) * 100)) : 0;
                            const isSelected = selectedBarYm === b.ym || (!selectedBarYm && b.isCurrent);
                            return (
                              <button
                                key={b.ym}
                                type="button"
                                onMouseEnter={() => setSelectedBarYm(b.ym)}
                                onMouseLeave={() => setSelectedBarYm(null)}
                                onClick={() => setSelectedBarYm((prev) => (prev === b.ym ? null : b.ym))}
                                className={`flex h-full flex-col items-center justify-end rounded-[8px] px-1 transition-colors cursor-pointer ${
                                  isSelected ? "bg-[#F2F4F7]/85" : "hover:bg-[#F2F4F7]/50"
                                }`}
                              >
                                <div className="flex h-full items-end gap-1.5">
                                  <div
                                    title={`${b.shortLabel} Masuk: ${fmtRp(b.masuk)}`}
                                    style={{ height: hInPct > 0 ? `${hInPct}%` : "2px" }}
                                    className={`w-3.5 rounded-t ${
                                      b.isForecast
                                        ? "border border-dashed border-[#0D8A4E] bg-[#ECFDF3]"
                                        : hInPct > 0
                                        ? "bg-[#0D8A4E]"
                                        : "bg-[#0D8A4E]/25"
                                    }`}
                                  />
                                  <div
                                    title={`${b.shortLabel} Keluar: ${fmtRp(b.keluar)}`}
                                    style={{ height: hOutPct > 0 ? `${hOutPct}%` : "2px" }}
                                    className={`w-3.5 rounded-t ${
                                      b.isForecast
                                        ? "border border-dashed border-[#8E0E24] bg-[#FDF2F4]"
                                        : hOutPct > 0
                                        ? "bg-[#8E0E24]"
                                        : "bg-[#8E0E24]/25"
                                    }`}
                                  />
                                </div>
                              </button>
                            );
                          })}
                        </div>

                        {/* X-Axis Labels */}
                        <div className="-mt-5 grid grid-cols-9 gap-2 text-center text-[11px] font-semibold">
                          {bars.map((b) => (
                            <span
                              key={`lbl-${b.ym}`}
                              className={b.isCurrent ? "font-bold text-[#111827]" : "text-[#6B7280]"}
                            >
                              {b.shortLabel}
                              {b.isCurrent && <span className="hidden sm:inline text-[#8E0E24]"> (Aktual)</span>}
                              {b.isForecast && <span className="hidden sm:inline font-normal"> (Proy.)</span>}
                            </span>
                          ))}
                        </div>
                        </div>
                        </div>
                      </div>
                    </div>
                  </div>

                  {/* Interactive Summary Strip below X-Axis (clean #F8F9FA neutral Stitch row) */}
                  <div className="flex flex-wrap items-center justify-between gap-2 rounded-[10px] border border-[#E5E7EB] bg-[#F8F9FA] px-3 py-2 text-xs">
                    <span className="font-bold text-[#111827] whitespace-nowrap">{activeBar.fullLabel}</span>
                    <div className="flex flex-wrap items-center gap-4 tabular-nums">
                      <span className="text-[#4B5563]">
                        Masuk: <strong className="text-[#0C844B]">{fmtRp(activeBar.masuk)}</strong>
                      </span>
                      <span className="text-[#4B5563]">
                        Keluar: <strong className="text-[#8E0E24]">{fmtRp(activeBar.keluar)}</strong>
                      </span>
                      <span className="text-[#4B5563]">
                        Selisih Bersih:{" "}
                        <strong className={netActive >= 0 ? "text-[#0C844B]" : "text-[#8E0E24]"}>
                          {netActive >= 0 ? "+" : ""}
                          {fmtRp(netActive)}
                        </strong>
                      </span>
                    </div>
                  </div>
                </div>
              );
            })() : (
              <>
                <div className="flex items-center gap-1.5 flex-wrap">
                  {METRIC_TABS.map((m) => (
                    <button
                      key={m.id}
                      type="button"
                      onClick={() => setActiveMetric(m.id)}
                      className={`px-3 py-1 rounded-full text-xs font-semibold transition-colors cursor-pointer whitespace-nowrap ${
                        activeMetric === m.id
                          ? "bg-[#111827] text-white"
                          : "bg-[#F3F4F6] text-[#6B7280] hover:text-[#111827]"
                      }`}
                    >
                      {m.label}
                    </button>
                  ))}
                </div>

                <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
                  <div className="rounded-xl bg-[#F8F9FA] border border-[#E5E7EB] p-3">
                    <div className="text-[11px] font-semibold text-[#6B7280]">Total Periode</div>
                    <div className="text-base font-extrabold tabular-nums text-[#111827] mt-0.5">{fmtRp(currentMeta.total)}</div>
                    <div className="text-[11px] text-[#6B7280] mt-0.5">{currentMeta.countLabel}</div>
                  </div>
                  <div className="rounded-xl bg-[#F8F9FA] border border-[#E5E7EB] p-3">
                    <div className="text-[11px] font-semibold text-[#6B7280]">Rata-rata per Titik</div>
                    <div className="text-base font-extrabold tabular-nums text-[#111827] mt-0.5">{fmtRp(currentSeries.avg)}</div>
                    <div className="text-[11px] text-[#6B7280] mt-0.5">Berdasarkan data aktual</div>
                  </div>
                  <div className="rounded-xl bg-[#FDF2F4] border border-[#F5C2C7] p-3">
                    <div className="text-[11px] font-semibold text-[#8E0E24]">Proyeksi 3 Periode</div>
                    <div className="text-base font-extrabold tabular-nums text-[#8E0E24] mt-0.5">{fmtRp(currentSeries.projected30d)}</div>
                    <div className="text-[11px] text-[#6B7280] mt-0.5">Estimasi garis putus-putus</div>
                  </div>
                </div>

                <ProjectionChart
                  actualSeries={currentSeries.actual}
                  projectionSeries={currentSeries.projection}
                  color={currentMeta.color}
                  fillTint={currentMeta.fillTint}
                />
              </>
            )}

            <div className="flex items-center justify-between text-[11px] text-[#6B7280] pt-1 border-t border-[#F3F4F6]">
              <div className="flex items-center gap-4">
                <span className="inline-flex items-center gap-1.5">
                  <span className="w-2.5 h-2.5 rounded-full bg-[#0D8A4E]" />
                  Kas Masuk
                </span>
                <span className="inline-flex items-center gap-1.5">
                  <span className="w-2.5 h-2.5 rounded-full bg-[#8E0E24]" />
                  Kas Keluar
                </span>
                <span className="inline-flex items-center gap-1.5">
                  <span className="w-2.5 h-2.5 rounded-sm border border-dashed border-[#6B7280]" />
                  Proyeksi
                </span>
              </div>
              <span className="tabular-nums">
                {dateFrom || "Awal"} — {dateTo || "Hari ini"}
              </span>
            </div>
          </div>

          {/* Bottom Split Row (Stitch #01: Jadwal Produksi Hari Ini + Pengiriman & Surat Jalan Aktif) */}
          <div className="grid grid-cols-1 md:grid-cols-2 gap-5">
            <section className="bento-card p-5 flex flex-col justify-between space-y-3">
              <div className="flex items-center justify-between gap-2">
                <h3 className="text-sm font-bold text-[#111827] inline-flex items-center gap-1.5">
                  <Factory size={15} className="text-[#8E0E24]" /> Jadwal Produksi Hari Ini
                </h3>
                <button type="button" onClick={() => onSwitchTab("produksi")} className="text-xs font-semibold text-[#8E0E24] hover:underline cursor-pointer whitespace-nowrap">
                  Buka Produksi &rsaquo;
                </button>
              </div>
              {(() => {
                const activeWos = workOrders.filter((w) => w.status !== "SELESAI");
                const plannedPcs = activeWos.reduce((s, w) => s + Number(w.qtyRencana || 0), 0);
                const { activeMachines, totalJamHarian, totalPcsHarian } = summarizeMachines(machines);
                const capTarget = Math.max(1, totalPcsHarian || 6000);
                const capPct = Math.min(100, Math.round((plannedPcs / capTarget) * 100));
                return (
                  <div className="space-y-3">
                    <div className="p-2.5 rounded-xl bg-[#F5F6F8] border border-[#E5E7EB]">
                      <div className="flex justify-between text-[11px] font-semibold mb-1 gap-2">
                        <span className="text-[#111827]">
                          Kapasitas {activeMachines.length} Mesin ({totalJamHarian} jam/hari): {plannedPcs.toLocaleString("id-ID")} / {capTarget.toLocaleString("id-ID")} pcs
                        </span>
                        <span className="tabular-nums text-[#8E0E24] shrink-0">{capPct}%</span>
                      </div>
                      <div className="h-1.5 w-full rounded-full bg-[#E5E7EB] overflow-hidden">
                        <div className="h-full rounded-full bg-[#8E0E24]" style={{ width: `${capPct}%` }} />
                      </div>
                    </div>
                    <div className="divide-y divide-[#E5E7EB]">
                      {(activeWos.length > 0 ? activeWos : workOrders).slice(0, 3).length === 0 ? (
                        <p className="text-xs text-[#6B7280] py-2">Belum ada Work Order produksi tercatat.</p>
                      ) : (
                        (activeWos.length > 0 ? activeWos : workOrders).slice(0, 3).map((w) => (
                          <div key={w.id} className="py-2 flex items-center justify-between gap-2 text-xs">
                            <span className="truncate font-medium text-[#111827]">{w.mesin || "Rotary #1"} · {w.namaHasil || w.id} ({Number(w.qtyRencana || 0).toLocaleString("id-ID")} pcs)</span>
                            <span className={`px-2 py-0.5 rounded-full text-[10.5px] font-semibold whitespace-nowrap ${w.status === "SELESAI" ? "bg-[#ECFDF3] text-[#0D8A4E]" : "bg-[#EFF6FF] text-[#1D4ED8]"}`}>
                              {w.status === "SELESAI" ? "Selesai" : "Proses"}
                            </span>
                          </div>
                        ))
                      )}
                    </div>
                  </div>
                );
              })()}
            </section>

            <section className="bento-card p-5 flex flex-col justify-between space-y-3">
              <div className="flex items-center justify-between gap-2">
                <h3 className="text-sm font-bold text-[#111827] inline-flex items-center gap-1.5">
                  <Truck size={15} className="text-[#8E0E24]" /> Pengiriman &amp; Surat Jalan Aktif
                </h3>
                <button type="button" onClick={() => onSwitchTab("surat_jalan")} className="text-xs font-semibold text-[#8E0E24] hover:underline cursor-pointer whitespace-nowrap">
                  Lihat Semua &rsaquo;
                </button>
              </div>
              <div className="divide-y divide-[#E5E7EB]">
                {suratJalan.slice(0, 3).length === 0 ? (
                  <p className="text-xs text-[#6B7280] py-2">Belum ada pengiriman surat jalan tercatat.</p>
                ) : (
                  suratJalan.slice(0, 3).map((sj) => (
                    <div key={sj.id} className="py-2.5 first:pt-1 last:pb-0 flex items-center justify-between gap-2">
                      <div className="flex items-center gap-2.5 min-w-0">
                        <EkspedisiLogoBadge ekspedisi={sj.driverName || sj.ekspedisi || "Internal"} size={30} />
                        <div className="min-w-0">
                          <div className="text-xs font-bold text-[#111827] tabular-nums truncate">{sj.nomorSuratJalan || sj.id}</div>
                          <div className="text-[11px] text-[#6B7280] truncate">{sj.customerName || sj.customer?.name || "-"}</div>
                        </div>
                      </div>
                      <span className={`px-2 py-0.5 rounded-full text-[10.5px] font-semibold whitespace-nowrap ${String(sj.status || "").toUpperCase() === "DITERIMA" ? "bg-[#ECFDF3] text-[#0D8A4E]" : "bg-[#EFF6FF] text-[#1D4ED8]"}`}>
                        {String(sj.status || "TERKIRIM")}
                      </span>
                    </div>
                  ))
                )}
              </div>
            </section>
          </div>
        </div>

        {/* Right 4 cols: Perlu Tindakan & Review (Stitch #01) + Rekening & Komposisi */}
        <div className="xl:col-span-4 space-y-5">
          <section className="bento-card p-5 space-y-3">
            <div className="flex items-center justify-between gap-2">
              <h2 className="text-[15px] leading-[22px] tracking-[-0.2px] font-bold text-[#111827] whitespace-nowrap">
                Perlu Tindakan &amp; Review
              </h2>
              <span className="inline-flex items-center whitespace-nowrap rounded-full bg-[#FDF2F4] px-2 py-0.5 text-[11px] font-semibold tabular-nums text-[#8E0E24]">
                {totalActionItems} item
              </span>
            </div>

            {/* Highlight Priority Decision Box (#FDF2F4, 1px #F5C2C7, 12px radius) */}
            <article className="rounded-[12px] border border-[#F5C2C7] bg-[#FDF2F4] p-4">
              <span className="block whitespace-nowrap text-[10.5px] font-bold uppercase tracking-[0.4px] text-[#8E0E24]">
                {priorityAlert.tag}
              </span>
              <h3 className="mt-1 truncate text-[13px] font-bold tabular-nums text-[#111827]">
                {priorityAlert.title}
              </h3>
              <p className="mt-1 text-xs leading-[17px] tabular-nums text-[#4B5563]">
                {priorityAlert.desc}
              </p>
              <div className="mt-3 flex items-center gap-2">
                <button
                  type="button"
                  onClick={() => onSwitchTab(priorityAlert.tab, priorityAlert.path)}
                  className="inline-flex items-center justify-center whitespace-nowrap rounded-[8px] bg-[#8E0E24] px-3 py-1.5 text-[12.5px] font-semibold text-white transition-colors hover:bg-[#760B1E] cursor-pointer"
                >
                  Tinjau Sekarang
                </button>
              </div>
            </article>

            {/* 4 Clean Clickable Review Rows on White Surface */}
            <div className="flex flex-col divide-y divide-[#E5E7EB]">
              {actionRows.map((item) => {
                const Icon = item.icon;
                return (
                  <button
                    key={item.id}
                    type="button"
                    onClick={() => onSwitchTab(item.tab, item.path)}
                    className="group w-full flex items-center justify-between gap-2 py-2.5 first:pt-1 last:pb-0 text-left transition-colors hover:bg-[#F5F6F8]/50 cursor-pointer"
                  >
                    <div className="flex items-center gap-2.5 min-w-0">
                      <span className={`inline-flex h-7 w-7 shrink-0 items-center justify-center rounded-[8px] ${item.tone}`}>
                        <Icon size={14} />
                      </span>
                      <span className="truncate text-xs text-[#111827]">{item.label}</span>
                    </div>
                    <div className="flex shrink-0 items-center gap-1.5">
                      <span className={`inline-flex items-center whitespace-nowrap rounded-full px-2 py-0.5 text-[11px] font-semibold ${item.tone}`}>
                        {item.pill}
                      </span>
                      <span className="text-[12.5px] font-semibold text-[#6B7280] transition-colors group-hover:text-[#8E0E24]" aria-hidden="true">
                        &rsaquo;
                      </span>
                    </div>
                  </button>
                );
              })}
            </div>
          </section>

          <div className="bento-card p-5 space-y-3">
            <div className="flex items-center justify-between gap-2">
              <h3 className="text-sm font-bold text-[#111827] whitespace-nowrap">Rekening &amp; Kas Bank</h3>
              <button
                type="button"
                onClick={() => onSwitchTab("keuangan")}
                className="text-xs font-semibold text-[#8E0E24] hover:underline cursor-pointer whitespace-nowrap"
              >
                Rekonsiliasi &rsaquo;
              </button>
            </div>
            <div className="divide-y divide-[#E5E7EB]">
              {(() => {
                const list = accountBalances.accounts;
                if (list.length === 0) {
                  return (
                    <div className="py-6 text-center text-xs text-[#6B7280]">
                      Belum ada rekening bank yang didaftarkan.
                      <button
                        type="button"
                        onClick={() => onSwitchTab("pengaturan")}
                        className="block mx-auto mt-2 text-xs font-semibold text-[#8E0E24] hover:underline cursor-pointer"
                      >
                        + Tambah Rekening di Pengaturan
                      </button>
                    </div>
                  );
                }
                return list.slice(0, 6).map((b) => {
                  const nom = Number(b.saldoAktual || 0);
                  return (
                    <div key={b.id || b.nomorRekening || b.label} className="flex items-center justify-between gap-2 py-2.5 first:pt-1 last:pb-0">
                      <div className="flex items-center gap-2.5 min-w-0">
                        <BankLogoBadge bank={b.bank || "Bank"} size={32} />
                        <div className="min-w-0">
                          <div className="flex items-center gap-1.5">
                            <span className="text-xs font-bold text-[#111827] truncate">{b.nama || b.bank}</span>
                            {Boolean(b.utama || b.isPrimary) && (
                              <span className="px-1.5 py-0.5 rounded-full bg-[#FDF2F4] text-[#8E0E24] text-[10px] font-semibold whitespace-nowrap">
                                Utama
                              </span>
                            )}
                          </div>
                          <div className="text-[11px] text-[#6B7280] tabular-nums truncate">
                            {b.nomorRekening || "Saldo Aktual Saat Ini"}
                          </div>
                        </div>
                      </div>
                      <span className="text-xs font-bold tabular-nums text-[#111827] whitespace-nowrap">{fmtRp(nom)}</span>
                    </div>
                  );
                });
              })()}
            </div>
          </div>

          <div className="bento-card p-5 space-y-3">
            <h3 className="text-sm font-bold text-[#111827]">Komposisi Terbesar</h3>
            {activeBreakdown.length === 0 ? (
              <p className="text-xs text-[#6B7280] py-2">Belum ada data pada periode terpilih.</p>
            ) : (
              <CategoryDonutChart
                data={activeBreakdown.map((item, idx) => ({
                  label: item.label,
                  value: Number(item.value || 0),
                  color: ["#8E0E24", "#0D8A4E", "#1D4ED8", "#B45309", "#6B7280"][idx % 5],
                }))}
                centerLabel={currentMeta.title}
                centerValue={fmtShortRp(activeBreakdown.reduce((s, x) => s + Number(x.value || 0), 0))}
                size={164}
                strokeWidth={22}
                formatValue={fmtShortRp}
              />
            )}
          </div>
        </div>
      </div>

      {/* Row 3: Tabel Ringkasan Operasional */}
      <div className="bento-card p-5 space-y-3">
        <div className="flex items-center justify-between gap-2">
          <div>
            <h3 className="text-sm font-bold text-[#111827]">Ringkasan Aktivitas Operasional</h3>
            <p className="text-xs text-[#6B7280]">Faktur penjualan dan mutasi kas terbaru pada periode terpilih</p>
          </div>
          <button
            type="button"
            onClick={() => onSwitchTab("penjualan")}
            className="text-xs font-semibold text-[#8E0E24] hover:underline cursor-pointer whitespace-nowrap"
          >
            Lihat Semua →
          </button>
        </div>

        <div className="overflow-x-auto">
          <table className="w-full text-left text-xs">
            <thead>
              <tr className="border-b border-[#E5E7EB] text-[#6B7280] uppercase text-[11px] font-semibold">
                <th className="py-2.5 px-3">Tanggal</th>
                <th className="py-2.5 px-3">Referensi</th>
                <th className="py-2.5 px-3">Pelanggan / Keterangan</th>
                <th className="py-2.5 px-3">Jenis</th>
                <th className="py-2.5 px-3">Status</th>
                <th className="py-2.5 px-3 text-right">Nominal</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-[#F3F4F6]">
              {operationalRows.length === 0 ? (
                <tr>
                  <td colSpan={6} className="py-8 text-center text-[#6B7280]">
                    Belum ada faktur atau mutasi kas pada rentang tanggal ini.
                  </td>
                </tr>
              ) : (
                operationalRows.map((row) => (
                  <tr
                    key={row.id}
                    onClick={() => onSwitchTab(row.tab)}
                    className="hover:bg-[#F8F9FA] cursor-pointer transition-colors"
                  >
                    <td className="py-3 px-3 tabular-nums text-[#6B7280] whitespace-nowrap">{row.tanggal}</td>
                    <td className="py-3 px-3 font-semibold text-[#111827] tabular-nums whitespace-nowrap">{row.ref}</td>
                    <td className="py-3 px-3 text-[#111827] font-medium max-w-[280px] truncate">{row.pihak}</td>
                    <td className="py-3 px-3 text-[#6B7280] whitespace-nowrap">{row.jenis}</td>
                    <td className="py-3 px-3 whitespace-nowrap">
                      <span
                        className={`inline-flex px-2.5 py-0.5 rounded-full text-[11px] font-semibold ${
                          row.statusTone === "ok"
                            ? "bg-emerald-50 text-emerald-700"
                            : row.statusTone === "danger"
                            ? "bg-[#FDF2F4] text-[#8E0E24]"
                            : "bg-amber-50 text-amber-700"
                        }`}
                      >
                        {row.status}
                      </span>
                    </td>
                    <td className="py-3 px-3 text-right font-bold tabular-nums text-[#111827] whitespace-nowrap">
                      {fmtRp(row.nominal)}
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>
      </div>
    </div>
  );
}
