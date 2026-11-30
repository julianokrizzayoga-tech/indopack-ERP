# IndoPack Cup Store & ERP Web — Agent Context

This repository (`indopack-cup-store`) is the unified Storefront B2B + Web ERP Admin frontend for **PT IndoPack Lestari** (`indopacklestari.com`, `admin.indopacklestari.com`).

## Core Architecture ("Standar Odoo")
- **Backend API**: Express ESM server on VPS `124.156.207.199` (`/var/www/indopack/admin/server/`, PM2 cluster `gudang-api`, port `3001`) backed by **PostgreSQL + Drizzle ORM** (primary) with SQLite fallback, **Redis rate limiter**, **Firebase Admin Auth + RBAC** (`owner`, `admin`, `operator`), **Cloudflare Turnstile**, and **Sentry** (`indopacklestari/indopack-erp-api` via `instrument.mjs`).
- **Reverse Proxy**: Nginx on VPS listens on ports `80`, `443` (Cloudflare Origin CA SSL `/etc/nginx/ssl/indopack.crt`, valid until Nov 2041, Full Strict ready), and `8080`.
- **Frontend**: React 18 + Vite 5 + Tailwind CSS + `xlsx` + `lucide-react`. Production bundle outputs to `dist/` (keeping `dist/admin/` Flutter Web intact).
- **100% VPS Notification & Sync**: Both Web and Flutter (`C:\src\gudangku_flutter`) pull operational notifications, stock/invoice alerts, health heartbeats, and sync writes directly from PostgreSQL VPS (`/api/notifications`, `/api/health`, `/api/*`), leaving Firebase strictly for authentication.

## Non-Negotiable Business Decisions
- **No Midtrans**: `/api/midtrans` intentionally returns HTTP `410`. B2B payments use manual bank transfer + CSV bank statement reconciliation (`AdminCashflowTab.jsx`).
- **No BPJS in Payroll**: `routes/gaji.js` and `AdminSettingsTab.jsx` calculate `Gaji Pokok + Tarik Borongan WO (@Rp 35/pcs) + Uang Makan (Rp 12.000/hari) - Kasbon - PPh 21 TER` with `bpjs: 0`.
- **Non-PKP Today, Coretax Ready**: `AdminReportsTab.jsx` exports DJP Coretax CSV (`NPWP_NIK,Nama_Pembeli,No_Faktur,Tanggal,DPP,PPN_11_Pct,PPh_1_5_Pct,Total`) defaulting PPN to `0` until PKP (`ppnPct > 0`) is enabled.
- **MRP Backflush & Scrap**: Finishing a Work Order (`POST /api/work-orders/:id/selesai`) automatically deducts raw materials (`qtyJadi + qtyScrap`), adds finished goods (`qtyJadi`), updates effective HPP, and posts double-entry scrap/production journals.
- **QR Dus Traceability**: `AdminStockTab.jsx` prints QR labels containing `{ sku, nama, isi, batch, tgl }` (linked to Work Orders) for Opname scanning (`+1 Dus`) and anti-wrong-delivery verification in `AdminSuratJalanTab.jsx`.

## Verification Commands
- Unit tests: `node --test "src/utils/*.test.js"`
- Build: `npm run build`
