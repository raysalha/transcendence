// Routes rendered without the app header and navigation.
export const AUTH_ROUTES = ["/login", "/login/2fa", "/register", "/accept-terms", "/oauth/success"];

// Public pages that must stay reachable even when an account still needs the survey.
export const PUBLIC_LEGAL_ROUTES = ["/terms", "/privacy"];

export function profilePath(username?: string | null): string {
  return username ? `/profile/${encodeURIComponent(username)}` : "/profile";
}
