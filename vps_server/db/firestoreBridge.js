import { getApps } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';

function getFirestoreSafe() {
  try {
    if (getApps().length === 0) return null;
    return getFirestore();
  } catch {
    return null;
  }
}

function safeId(raw) {
  return String(raw || '').trim().replace(/[/\\#?]+/g, '_').slice(0, 140) || `DOC_${Date.now()}`;
}

/**
 * Menulis dokumen kompatibel APK ke Firestore secara non-blocking setelah mutasi PostgreSQL berhasil.
 */
export async function syncCollectionDocToFirestore(collection, item) {
  const fs = getFirestoreSafe();
  if (!fs || !item || typeof item !== 'object') return false;

  const colMap = {
    products: 'products',
    transactions: 'cashflow_transactions',
    invoices: 'invoices',
    customers: 'customers',
    purchaseOrders: 'purchase_orders',
    hutangPiutang: 'debts',
  };
  const targetCol = colMap[collection];
  if (!targetCol) return false;

  try {
    const docId = safeId(
      collection === 'products'
        ? item.sku || item.kodeBarang || item.id
        : item.id || item.nomorInvoice || item.nomorPO
    );
    await fs.collection(targetCol).doc(docId).set({ ...item, syncedFromVpsAt: Date.now() }, { merge: true });
    return true;
  } catch (err) {
    console.warn(`[FirestoreBridge] Gagal sync ${collection}:`, err.message);
    return false;
  }
}
