import { fetchStoreApi } from "./api";

const HASH_LS_KEY = "indopack_imported_file_hashes";

/**
 * Cek apakah fileHash sudah pernah diimpor sebelumnya langsung ke Single Source of Truth VPS
 * (`/api/app-settings/import_hashes`) beserta cache lokal.
 */
export async function checkImportHashExists(fileHash) {
  if (!fileHash) return false;
  try {
    const raw = localStorage.getItem(HASH_LS_KEY);
    if (raw) {
      const parsed = JSON.parse(raw);
      if (parsed && typeof parsed === "object" && parsed[fileHash]) return true;
    }
  } catch {
    // ignore
  }
  const remote = await fetchStoreApi("/app-settings/import_hashes");
  const hashes = remote?.success && remote?.data && typeof remote.data === "object" ? remote.data : {};
  return Boolean(hashes[fileHash]);
}

/**
 * Catat fileHash setelah impor sukses langsung di backend VPS `/api/app-settings/import_hashes`.
 */
export async function recordImportHash(fileHash, meta = {}) {
  if (!fileHash) return false;
  const entry = {
    fileName: String(meta.fileName || ""),
    kind: String(meta.kind || ""),
    importedAt: new Date().toISOString(),
  };
  let merged = { [fileHash]: entry };
  const remote = await fetchStoreApi("/app-settings/import_hashes");
  if (remote?.success && remote?.data && typeof remote.data === "object" && !Array.isArray(remote.data)) {
    merged = { ...remote.data, [fileHash]: entry };
  }
  try {
    const raw = localStorage.getItem(HASH_LS_KEY);
    const prev = raw ? JSON.parse(raw) : {};
    if (prev && typeof prev === "object") {
      merged = { ...prev, ...merged, [fileHash]: entry };
    }
    localStorage.setItem(HASH_LS_KEY, JSON.stringify(merged));
  } catch {
    // ignore
  }
  const saveRes = await fetchStoreApi("/app-settings/import_hashes", {
    method: "PUT",
    body: JSON.stringify({ value: merged }),
  });
  return Boolean(saveRes?.success);
}
