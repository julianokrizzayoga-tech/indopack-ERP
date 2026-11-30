import { getAdminIdToken, getApiBaseUrl } from "./api";

export const VPS_SYNC_EVENT = "indopack:vps-sync";

/**
 * Subscribe real-time ke Server-Sent Events VPS (`/api/events`) dengan Bearer Firebase ID Token
 * dan auto-reconnect backoff, memancarkan CustomEvent `indopack:vps-sync`.
 */
export function startVpsRealtime() {
  if (typeof window === "undefined") return () => {};
  let stopped = false;
  let controller = null;
  let timerId = null;
  let backoffMs = 2000;

  const scheduleReconnect = () => {
    if (stopped) return;
    timerId = setTimeout(connect, backoffMs);
    backoffMs = Math.min(30000, backoffMs * 2);
  };

  async function connect() {
    if (stopped) return;
    const token = await getAdminIdToken();
    if (!token) {
      backoffMs = 3000;
      scheduleReconnect();
      return;
    }

    controller = new AbortController();
    try {
      const apiBase = getApiBaseUrl();
      const res = await fetch(`${apiBase}/events`, {
        method: "GET",
        headers: {
          Authorization: `Bearer ${token}`,
          Accept: "text/event-stream",
          "Cache-Control": "no-cache",
        },
        signal: controller.signal,
      });

      if (!res.ok || !res.body) {
        scheduleReconnect();
        return;
      }

      backoffMs = 2000;
      const reader = res.body.getReader();
      const decoder = new TextDecoder("utf-8");
      let buffer = "";

      while (!stopped) {
        const { done, value } = await reader.read();
        if (done) break;
        buffer += decoder.decode(value, { stream: true });
        let sepIdx;
        while ((sepIdx = buffer.indexOf("\n\n")) !== -1) {
          const frame = buffer.slice(0, sepIdx);
          buffer = buffer.slice(sepIdx + 2);
          const dataLine = frame
            .split("\n")
            .map((l) => l.trim())
            .find((l) => l.startsWith("data:"));
          if (!dataLine) continue;
          const jsonStr = dataLine.slice(5).trim();
          if (!jsonStr) continue;
          try {
            const payload = JSON.parse(jsonStr);
            if (payload && payload.collection) {
              window.dispatchEvent(new CustomEvent(VPS_SYNC_EVENT, { detail: payload }));
            }
          } catch {
            // Abaikan frame non-JSON
          }
        }
      }
      scheduleReconnect();
    } catch (err) {
      if (!stopped && err?.name !== "AbortError") {
        scheduleReconnect();
      }
    }
  }

  connect();

  return () => {
    stopped = true;
    if (timerId) clearTimeout(timerId);
    if (controller) {
      try {
        controller.abort();
      } catch {
        // ignore
      }
    }
  };
}

/**
 * Helper listener ter-debounce untuk merespons event SSE VPS pada setiap modul Admin.
 */
export function subscribeVpsSync(collections, onSync, debounceMs = 500) {
  if (typeof window === "undefined") return () => {};
  const wanted = collections ? new Set(collections.map((c) => String(c).toLowerCase())) : null;
  let debounceTimer = null;

  const handler = (ev) => {
    const col = String(ev?.detail?.collection || "").toLowerCase();
    if (wanted && col && !wanted.has(col)) return;
    if (debounceTimer) clearTimeout(debounceTimer);
    debounceTimer = setTimeout(() => {
      onSync?.(ev?.detail || {});
    }, debounceMs);
  };

  window.addEventListener(VPS_SYNC_EVENT, handler);
  return () => {
    if (debounceTimer) clearTimeout(debounceTimer);
    window.removeEventListener(VPS_SYNC_EVENT, handler);
  };
}
