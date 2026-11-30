import QRCode from "qrcode";

function escHtml(s) {
  return String(s ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

export function buildQrLabelData(product, customBatch = "", defaultBatchFallback = "") {
  const skuVal = String(product?.sku || product?.kodeBarang || product?.id || "SKU").trim();
  const namaVal = String(product?.name || product?.nama || "Produk IndoPack").trim();
  const isiVal = Number(product?.isiPerDus || 1000);
  const tglVal = new Date().toISOString().slice(0, 10);
  const defaultBatch = defaultBatchFallback || `BATCH-${tglVal}`;
  const batchVal = String(customBatch || "").trim() || defaultBatch;
  const qrPayload = JSON.stringify({
    sku: skuVal,
    nama: namaVal,
    isi: isiVal,
    batch: batchVal,
    tgl: tglVal,
  });
  return { skuVal, namaVal, isiVal, tglVal, batchVal, qrPayload };
}

export async function generateQrDataUrl(payload, size = 240) {
  return QRCode.toDataURL(String(payload || ""), {
    width: size,
    margin: 2,
    errorCorrectionLevel: "M",
    color: {
      dark: "#111827",
      light: "#FFFFFF",
    },
  });
}

export async function downloadSingleQrPng(product, customBatch = "", defaultBatchFallback = "") {
  const { skuVal, namaVal, isiVal, tglVal, batchVal, qrPayload } = buildQrLabelData(
    product,
    customBatch,
    defaultBatchFallback
  );
  const qrDataUrl = await generateQrDataUrl(qrPayload, 320);

  const canvas = document.createElement("canvas");
  canvas.width = 440;
  canvas.height = 540;
  const ctx = canvas.getContext("2d");
  if (!ctx) return;

  // White sticker card background
  ctx.fillStyle = "#FFFFFF";
  ctx.fillRect(0, 0, canvas.width, canvas.height);
  ctx.strokeStyle = "#E5E7EB";
  ctx.lineWidth = 2;
  ctx.strokeRect(8, 8, canvas.width - 16, canvas.height - 16);

  // Header
  ctx.fillStyle = "#8E0E24";
  ctx.font = "bold 14px system-ui, sans-serif";
  ctx.textAlign = "center";
  ctx.fillText("PT INDOPACK LESTARI • LABEL QR DUS", canvas.width / 2, 36);

  // Draw QR image
  const img = new Image();
  await new Promise((resolve, reject) => {
    img.onload = resolve;
    img.onerror = reject;
    img.src = qrDataUrl;
  });
  ctx.drawImage(img, (canvas.width - 300) / 2, 52, 300, 300);

  // Footer text
  ctx.fillStyle = "#111827";
  ctx.font = "bold 18px system-ui, sans-serif";
  ctx.fillText(namaVal.slice(0, 36), canvas.width / 2, 386);

  ctx.fillStyle = "#8E0E24";
  ctx.font = "bold 15px system-ui, sans-serif";
  ctx.fillText(`${skuVal} • Isi ${isiVal.toLocaleString("id-ID")} Pcs / Dus`, canvas.width / 2, 416);

  ctx.fillStyle = "#4B5563";
  ctx.font = "600 13px system-ui, sans-serif";
  ctx.fillText(`Batch/WO: ${batchVal} • Tgl: ${tglVal}`, canvas.width / 2, 444);

  ctx.fillStyle = "#9CA3AF";
  ctx.font = "11px monospace";
  ctx.fillText(skuVal, canvas.width / 2, 474);

  const pngUrl = canvas.toDataURL("image/png");
  const a = document.createElement("a");
  a.href = pngUrl;
  a.download = `QR_${skuVal.replace(/[^A-Za-z0-9_-]+/g, "_")}.png`;
  document.body.appendChild(a);
  a.click();
  a.remove();
}

export async function buildBulkQrPrintableHtml(
  productsList = [],
  { customBatch = "", defaultBatchFallback = "", title = "Label QR Dus Gudang PT IndoPack Lestari" } = {}
) {
  const items = await Promise.all(
    (productsList || []).map(async (p) => {
      const meta = buildQrLabelData(p, customBatch, defaultBatchFallback);
      const dataUrl = await generateQrDataUrl(meta.qrPayload, 220);
      return { ...meta, dataUrl };
    })
  );

  const cardsHtml = items
    .map(
      (it) => `
      <div class="qr-card">
        <div class="brand">PT INDOPACK LESTARI</div>
        <img src="${it.dataUrl}" alt="QR ${escHtml(it.skuVal)}" class="qr-img" />
        <div class="nama">${escHtml(it.namaVal)}</div>
        <div class="sku">${escHtml(it.skuVal)} • Isi ${it.isiVal.toLocaleString("id-ID")} Pcs/Dus</div>
        <div class="batch">Batch/WO: ${escHtml(it.batchVal)} • ${escHtml(it.tglVal)}</div>
      </div>`
    )
    .join("\n");

  return `<!doctype html>
<html lang="id">
<head>
  <meta charset="utf-8" />
  <title>${escHtml(title)} (${items.length} SKU)</title>
  <style>
    * { box-sizing: border-box; }
    body { margin: 0; padding: 16px; font-family: system-ui, -apple-system, sans-serif; background: #F5F6F8; color: #111827; }
    .toolbar { position: sticky; top: 0; z-index: 10; background: #fff; border: 1px solid #E5E7EB; border-radius: 12px; padding: 12px 16px; margin-bottom: 16px; display: flex; justify-content: space-between; align-items: center; gap: 12px; }
    .toolbar h1 { margin: 0; font-size: 15px; }
    .toolbar p { margin: 2px 0 0; font-size: 12px; color: #6B7280; }
    .btn { border: 0; border-radius: 8px; padding: 9px 14px; font-size: 12px; font-weight: 700; cursor: pointer; background: #8E0E24; color: #fff; }
    .grid { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 12px; }
    .qr-card { background: #FFFFFF; border: 1px dashed #CBD5E1; border-radius: 10px; padding: 12px; text-align: center; page-break-inside: avoid; break-inside: avoid; }
    .brand { font-size: 10px; font-weight: 800; letter-spacing: 0.5px; color: #8E0E24; margin-bottom: 6px; }
    .qr-img { width: 150px; height: 150px; display: block; margin: 0 auto 8px; }
    .nama { font-size: 12px; font-weight: 700; line-height: 1.25; margin-bottom: 4px; color: #111827; }
    .sku { font-size: 11px; font-weight: 700; color: #8E0E24; margin-bottom: 3px; }
    .batch { font-size: 10px; color: #4B5563; }
    @media print {
      body { background: #fff; padding: 0; }
      .toolbar { display: none !important; }
      .grid { gap: 8px; }
      .qr-card { border: 1px dashed #94A3B8; padding: 8px; }
    }
  </style>
</head>
<body>
  <div class="toolbar">
    <div>
      <h1>${escHtml(title)} (${items.length} Label SKU)</h1>
      <p>Siap cetak ke printer stiker / A4 atau pilih "Save as PDF" pada dialog cetak.</p>
    </div>
    <button class="btn" onclick="window.print()">Cetak / Simpan PDF</button>
  </div>
  <div class="grid">
    ${cardsHtml}
  </div>
</body>
</html>`;
}

export async function openBulkQrPrintWindow(productsList = [], options = {}) {
  const html = await buildBulkQrPrintableHtml(productsList, options);
  const w = window.open("", "_blank");
  if (w) {
    w.document.open();
    w.document.write(html);
    w.document.close();
    setTimeout(() => {
      try {
        w.focus();
        w.print();
      } catch {}
    }, 350);
    return { mode: "window", count: productsList.length };
  }
  // Fallback if popup blocked: download standalone printable HTML file
  const blob = new Blob([html], { type: "text/html;charset=utf-8" });
  const url = URL.createObjectURL(blob);
  const a = document.createElement("a");
  a.href = url;
  a.download = `Label_QR_Masal_IndoPack_${new Date().toISOString().slice(0, 10)}.html`;
  document.body.appendChild(a);
  a.click();
  a.remove();
  URL.revokeObjectURL(url);
  return { mode: "download", count: productsList.length };
}
