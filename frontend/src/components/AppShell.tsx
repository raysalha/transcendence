import { useEffect, useState, type ReactNode } from "react";
import { NavLink, useLocation, useNavigate } from "react-router-dom";
import { useAuth } from "../auth/AuthContext";
import { logout as apiLogout } from "../api/auth";
import { useRealtime } from "../realtime/RealtimeProvider";
import { cn } from "../lib/cn";
import { AUTH_ROUTES } from "../lib/routes";
import CookieNotice from "./CookieNotice";
import RealtimeToasts from "./RealtimeToasts";
import SiteFooter from "./SiteFooter";
import Avatar from "./ui/Avatar";
import Brand from "./ui/Brand";
import Button, { ButtonLink } from "./ui/Button";

const NAV_ITEMS = [
  { to: "/", label: "Home", end: true, requiresAuth: false },
  { to: "/game", label: "Play", requiresAuth: false },
  { to: "/leaderboards", label: "Leaderboards", requiresAuth: true },
  { to: "/friends", label: "Friends", requiresAuth: true },
  { to: "/chat", label: "Messages", requiresAuth: true },
  { to: "/settings", label: "Settings", requiresAuth: true },
  { to: "/profile", label: "Profile", requiresAuth: true },
];

function NavItems({
  onNavigate,
  hasAccount,
  className,
  unreadMessages,
  pendingFriendRequests,
}: {
  onNavigate?: () => void;
  hasAccount: boolean;
  className?: string;
  unreadMessages: number;
  pendingFriendRequests: number;
}) {
  return (
    <nav className={cn("items-center gap-1", className)}>
      {NAV_ITEMS.filter((item) => !item.requiresAuth || hasAccount).map((item) => {
        const badge = item.to === "/chat" ? unreadMessages : item.to === "/friends" ? pendingFriendRequests : 0;

        return (
          <NavLink
            key={item.to}
            to={item.to}
            end={item.end}
            onClick={onNavigate}
            className={({ isActive }) =>
              cn(
                "rounded-full px-3.5 py-2 text-sm font-medium transition",
                isActive ? "bg-brand-500/15 text-brand-200" : "text-ink-muted hover:bg-white/5 hover:text-ink",
              )
            }
          >
            <span className="flex items-center gap-1.5">
              {item.label}
              {badge > 0 && (
                <span
                  className={cn(
                    "rounded-full px-1.5 py-0.5 text-[10px] font-bold leading-none",
                    item.to === "/friends" ? "bg-gold/20 text-gold" : "bg-brand-500/25 text-brand-100",
                  )}
                >
                  {badge > 99 ? "99+" : badge}
                </span>
              )}
            </span>
          </NavLink>
        );
      })}
    </nav>
  );
}

export default function AppShell({ children }: { children: ReactNode }) {
  const { user, accessToken, logout } = useAuth();
  const { unreadMessages, pendingFriendRequests } = useRealtime();
  const [menuOpen, setMenuOpen] = useState(false);
  const [headerHidden, setHeaderHidden] = useState(false);
  const location = useLocation();
  const navigate = useNavigate();

  const isAuthRoute = AUTH_ROUTES.includes(location.pathname);
  const isGameRoute = location.pathname === "/game";
  const desktopNav = isGameRoute ? "xl:flex" : "md:flex";
  const mobileNav = isGameRoute ? "xl:hidden" : "md:hidden";
  const isGuest = user?.isGuest === true;
  const hasAccount = Boolean(user) && !isGuest;
  const userLabel = user ? user.displayName || user.username || user.email : "";

  useEffect(() => {
    setMenuOpen(false);
    setHeaderHidden(false);
  }, [location.pathname]);

  async function handleLogout() {
    try {
      await apiLogout(accessToken);
    } catch {
      // The local session is cleared even if the server call fails.
    }

    logout();
    navigate("/");
  }

  return (
    <div className={cn("flex flex-col", isGameRoute ? "h-dvh" : "min-h-screen")}>
      {isAuthRoute ? (
        <main className="relative z-10 flex flex-1 flex-col">{children}</main>
      ) : (
        <>
          <header
            id="site-header"
            hidden={isGameRoute && headerHidden}
            className="sticky top-0 z-40 shrink-0 border-b border-line/70 bg-canvas/80 backdrop-blur-xl"
          >
            <div
              className={cn(
                "mx-auto flex h-16 w-full max-w-6xl items-center justify-between gap-3 px-4 sm:px-6",
                isGameRoute && "pr-16 sm:pr-20",
              )}
            >
              <Brand />

              <NavItems
                hasAccount={hasAccount}
                unreadMessages={unreadMessages}
                pendingFriendRequests={pendingFriendRequests}
                className={cn("hidden", desktopNav)}
              />

              <div className={cn("hidden items-center gap-2", desktopNav)}>
                {user ? (
                  <>
                    <NavLink
                      to={isGuest ? "/game" : "/profile"}
                      className="flex items-center gap-2 rounded-full border border-line bg-surface/70 py-1.5 pl-1.5 pr-3 transition hover:border-brand-500/40 hover:bg-surface-raised"
                    >
                      <Avatar name={userLabel} src={user.avatarUrl} size="sm" />
                      <span className="max-w-[10rem] truncate text-sm text-ink-soft">{userLabel}</span>
                      {isGuest && (
                        <span className="rounded-full bg-white/10 px-2 py-0.5 text-[10px] font-bold uppercase tracking-wide text-ink-muted">
                          Guest
                        </span>
                      )}
                    </NavLink>

                    <Button variant="ghost" size="sm" onClick={handleLogout}>
                      Log out
                    </Button>
                  </>
                ) : (
                  <>
                    <ButtonLink to="/login" variant="ghost" size="sm">
                      Log in
                    </ButtonLink>
                    <ButtonLink to="/register" variant="primary" size="sm">
                      Play now
                    </ButtonLink>
                  </>
                )}
              </div>

              <button
                type="button"
                aria-label="Toggle navigation"
                aria-expanded={menuOpen}
                onClick={() => setMenuOpen((open) => !open)}
                className={cn(
                  "inline-flex size-11 items-center justify-center rounded-xl border border-line bg-surface text-ink-soft transition hover:bg-surface-raised",
                  mobileNav,
                )}
              >
                <svg viewBox="0 0 20 20" fill="none" className="h-5 w-5" aria-hidden="true">
                  {menuOpen ? (
                    <path d="m5 5 10 10M15 5 5 15" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" />
                  ) : (
                    <path d="M3 6h14M3 10h14M3 14h14" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" />
                  )}
                </svg>
              </button>
            </div>

            {menuOpen && (
              <div
                className={cn(
                  "border-t border-line bg-canvas/95 px-4 py-4 backdrop-blur-xl",
                  mobileNav,
                  isGameRoute && "absolute inset-x-0 top-full max-h-[calc(100dvh-4rem)] overflow-y-auto",
                )}
              >
                <NavItems
                  hasAccount={hasAccount}
                  unreadMessages={unreadMessages}
                  pendingFriendRequests={pendingFriendRequests}
                  className="flex flex-col items-stretch"
                  onNavigate={() => setMenuOpen(false)}
                />

                <div className="mt-4 flex flex-col gap-2 border-t border-line pt-4">
                  {user ? (
                    <>
                      <ButtonLink to={isGuest ? "/game" : "/profile"} variant="secondary" size="md" fullWidth>
                        {isGuest ? `${userLabel} · Guest` : userLabel}
                      </ButtonLink>
                      <Button variant="ghost" size="md" fullWidth onClick={handleLogout}>
                        Log out
                      </Button>
                    </>
                  ) : (
                    <>
                      <ButtonLink to="/login" variant="secondary" size="md" fullWidth>
                        Log in
                      </ButtonLink>
                      <ButtonLink to="/register" variant="primary" size="md" fullWidth>
                        Play now
                      </ButtonLink>
                    </>
                  )}
                </div>
              </div>
            )}
          </header>

          {isGameRoute && (
            <button
              type="button"
              aria-label={headerHidden ? "Show website header" : "Hide website header"}
              title={headerHidden ? "Show website header" : "Hide website header"}
              aria-expanded={!headerHidden}
              aria-controls="site-header"
              onClick={() => {
                setMenuOpen(false);
                setHeaderHidden((hidden) => !hidden);
              }}
              className={cn(
                "fixed right-2 z-50 grid size-11 place-items-center rounded-xl border border-line text-ink-soft",
                headerHidden ? "top-1 bg-surface/80" : "top-2.5 bg-surface",
              )}
            >
              <svg viewBox="0 0 20 20" fill="none" className={cn("size-5", headerHidden && "rotate-180")} aria-hidden="true">
                <path d="m4 13 6-6 6 6" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" />
              </svg>
            </button>
          )}

          <main className="relative z-10 flex min-h-0 flex-1 flex-col">{children}</main>
        </>
      )}

      {!isGameRoute && <SiteFooter />}
      {!isGameRoute && <CookieNotice />}
      <RealtimeToasts />
    </div>
  );
}
