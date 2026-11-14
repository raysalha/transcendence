const API_URL = (import.meta.env.VITE_BACKEND_URL ?? "").replace(/\/$/, "");

export async function apiFetch(path: string, options: RequestInit = {}) {
  return request(path, options);
}

export function apiFetchAuth<T = unknown>(path: string, token: string, options: RequestInit = {}): Promise<T> {
  const headers = new Headers(options.headers);
  headers.set("Authorization", `Bearer ${token}`);

  return request(path, {
    ...options,
    headers,
  }) as Promise<T>;
}

async function request(path: string, options: RequestInit = {}) {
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

  if (!response.ok) {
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

    throw new Error(message);
  }

  if (payload !== null) return payload;

  return response.json().catch(() => null);
}
