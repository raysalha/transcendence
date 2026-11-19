// Routes rendered without the app header and navigation.
export const AUTH_ROUTES = ["/login", "/login/2fa", "/register", "/oauth/success"];

export function profilePath(username?: string | null): string {
  return username ? `/profile/${encodeURIComponent(username)}` : "/profile";
}
