const API_URL = (import.meta.env.VITE_BACKEND_URL ?? "").replace(/\/$/, "");

/**
 * Resolve a stored avatar URL. Local uploads are stored as relative paths
 * (for example `/uploads/avatars/...`); external avatars such as Google
 * profile pictures are already absolute URLs.
 */
export function assetUrl(value?: string | null): string | null {
  if (!value) {
    return null;
  }

  if (/^(https?:)?\/\//i.test(value) || value.startsWith("data:")) {
    return value;
  }

  return `${API_URL}${value.startsWith("/") ? value : `/${value}`}`;
}
