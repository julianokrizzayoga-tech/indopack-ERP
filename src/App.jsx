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
        <Route path="/login" element={<AdminDashboard />} />
        <Route path="*" element={<IndopackCupPrintingUI />} />
      </Routes>
    </ErrorBoundary>
  );
}
