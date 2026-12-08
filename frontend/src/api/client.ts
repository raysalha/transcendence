const { protocol, hostname, port } = window.location;
// The production tunnel exposes the API on a subdomain. Direct access uses paired ports.
export const API_URL = port
  ? `${protocol}//${hostname}:${port === "8081" ? "3001" : "3000"}`
  : `${protocol}//api.${hostname}`;

type UnauthorizedHandler = (failedToken: string) => Promise<string | null>;

// AuthContext registers a refresh callback so an expired token can be renewed
// once and a revoked session can clear the local login state.
let unauthorizedHandler: UnauthorizedHandler | null = null;

export function setUnauthorizedHandler(handler: UnauthorizedHandler | null) {
  unauthorizedHandler = handler;
}

function withAuthorization(token: string, options: RequestInit): RequestInit {
  const headers = new Headers(options.headers);
  headers.set("Authorization", `Bearer ${token}`);

  return {
    ...options,
    headers,
  };
}

// Send an authenticated request with a Bearer token. A 401 triggers one refresh
// attempt and a retry; if the session was revoked, the refresh fails and the
// original error is surfaced after AuthContext clears the session.
export async function apiFetchAuth<T = unknown>(
  path: string,
  token: string,
  options: RequestInit = {},
): Promise<T> {
  try {
    return (await apiFetch(path, withAuthorization(token, options))) as T;
  } catch (error) {
    const status = (error as { status?: number }).status;

    if (status !== 401 || !unauthorizedHandler) throw error;

    const refreshedToken = await unauthorizedHandler(token);
    if (!refreshedToken) throw error;

    return (await apiFetch(path, withAuthorization(refreshedToken, options))) as T;
  }
}

export async function apiFetch(path: string, options: RequestInit = {}) {
  const headers = new Headers(options.headers);

  // Let the browser set the multipart boundary for FormData uploads.
  if (!(options.body instanceof FormData) && !headers.has("Content-Type")) {
    headers.set("Content-Type", "application/json");
  }

  const response = await fetch(`${API_URL}${path}`, {
    ...options,
    credentials: "include",
    headers,
  });

  if (response.status === 204) return null;

  const contentType = response.headers.get("content-type") ?? "";
  const payload = contentType.includes("application/json") ? await response.json().catch(() => null) : null;

  // Expected failures come back as HTTP 200 with { error, status }; keep the
  // original status on the error so callers can still react to 401s.
  if (!response.ok || typeof payload?.error === "string") {
    // Prefer the first detailed Zod message, then the top-level error text.
    const detailMessage = Array.isArray(payload?.details)
      ? payload.details.find((detail: unknown) => {
          return typeof (detail as { message?: unknown })?.message === "string";
        })?.message
      : undefined;

    const errorMessage = typeof payload?.error === "string" ? payload.error : undefined;

    const message =
      (errorMessage && errorMessage !== "Invalid input" ? errorMessage : undefined) ??
      detailMessage ??
      errorMessage ??
      response.statusText ??
      "Unknown Error";

    const error = new Error(message) as Error & { status?: number; details?: unknown };
    error.status = typeof payload?.status === "number" ? payload.status : response.status;
    if (Array.isArray(payload?.details)) error.details = payload.details;
    throw error;
  }

  if (payload !== null) return payload;

  return response.json().catch(() => null);
}
