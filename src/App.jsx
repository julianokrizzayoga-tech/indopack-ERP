import { Routes, Route } from "react-router-dom";
import IndopackCupPrintingUI from "./components/IndopackCupPrintingUI";
import CatalogPage from "./components/CatalogPage";
import OrderPage from "./components/OrderPage";
import KontakUI from "./components/KontakUI";
import AdminDashboard from "./components/AdminDashboard";
import ErrorBoundary from "./components/ErrorBoundary";

export default function App() {
  return (
    <ErrorBoundary>
      <Routes>
        <Route path="/" element={<IndopackCupPrintingUI />} />
        <Route path="/katalog" element={<CatalogPage />} />
        <Route path="/pesan" element={<OrderPage />} />
        <Route path="/kontak" element={<KontakUI />} />
        <Route path="/admin" element={<AdminDashboard />} />
        <Route path="/admin/*" element={<AdminDashboard />} />
        <Route path="/login" element={<AdminDashboard />} />
        <Route path="/cashflow" element={<AdminDashboard />} />
        <Route path="/cashflow/*" element={<AdminDashboard />} />
        <Route path="/penjualan" element={<AdminDashboard />} />
        <Route path="/produksi" element={<AdminDashboard />} />
        <Route path="/stok" element={<AdminDashboard />} />
        <Route path="/gudang" element={<AdminDashboard />} />
        <Route path="/customer" element={<AdminDashboard />} />
        <Route path="/supplier" element={<AdminDashboard />} />
        <Route path="/prospek" element={<AdminDashboard />} />
        <Route path="/bom-hpp" element={<AdminDashboard />} />
        <Route path="/surat-jalan" element={<AdminDashboard />} />
        <Route path="/impor-pembukaan" element={<AdminDashboard />} />
        <Route path="/piutang" element={<AdminDashboard />} />
        <Route path="/gaji" element={<AdminDashboard />} />
        <Route path="/opname" element={<AdminDashboard />} />
        <Route path="/etalase-mitra" element={<AdminDashboard />} />
        <Route path="/rekening" element={<AdminDashboard />} />
        <Route path="/tutup-buku" element={<AdminDashboard />} />
        <Route path="/log-aktivitas" element={<AdminDashboard />} />
        <Route path="/staf-rbac" element={<AdminDashboard />} />
        <Route path="/profil-wa" element={<AdminDashboard />} />
        <Route path="/laporan" element={<AdminDashboard />} />
        <Route path="/persetujuan" element={<AdminDashboard />} />
        <Route path="/tindak-lanjut" element={<AdminDashboard />} />
        <Route path="/sisa-sablon" element={<AdminDashboard />} />
        <Route path="*" element={<IndopackCupPrintingUI />} />
      </Routes>
    </ErrorBoundary>
  );
}
