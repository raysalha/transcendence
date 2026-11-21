const REFRESH_MARGIN_MS = 60_000;

export function getAccessTokenExpiryMs(token: string): number | null {
  try {
    const payload = token.split(".")[1];
    if (!payload) return null;

    const normalized = payload.replace(/-/g, "+").replace(/_/g, "/");
    const padded = normalized + "=".repeat((4 - (normalized.length % 4)) % 4);
    const decoded = JSON.parse(atob(padded)) as { exp?: unknown };

    return typeof decoded.exp === "number" ? decoded.exp * 1000 : null;
  } catch {
    return null;
  }
}

export function getRefreshDelayMs(token: string, now = Date.now()): number | null {
  const expiry = getAccessTokenExpiryMs(token);
  if (expiry === null) return null;
  return Math.max(0, expiry - now - REFRESH_MARGIN_MS);
}

export function shouldRefreshToken(token: string, now = Date.now()): boolean {
  const expiry = getAccessTokenExpiryMs(token);
  if (expiry === null) return true;
  return expiry - now <= REFRESH_MARGIN_MS;
}
