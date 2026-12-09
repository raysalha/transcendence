import { useCallback, useEffect, useState, type ReactNode } from "react";
import { Link, useNavigate } from "react-router-dom";
import { useAuth } from "../auth/AuthContext";
import { createGuest } from "../api/auth";
import { getMyProfile, type ProfileData } from "../api/users";
import { useSocketEvent, useSocketReconnect } from "../realtime/useSocketEvent";
import type { ProfileUpdatedEvent } from "../realtime/types";
import Alert from "../components/ui/Alert";
import Button, { ButtonLink } from "../components/ui/Button";
import { PageContainer } from "../components/ui/Page";
import { LoadingState } from "../components/ui/States";

type MyProfile = Pick<ProfileData, "username" | "displayName">;

type IconKind = "play" | "friends" | "messages" | "profile";

const icons: Record<IconKind, ReactNode> = {
  play: (
    <svg viewBox="0 0 24 24" className="h-5 w-5" aria-hidden="true">
      <path d="M8 5.5v13l11-6.5z" fill="currentColor" />
    </svg>
  ),
  friends: (
    <svg viewBox="0 0 24 24" className="h-5 w-5" fill="none" aria-hidden="true">
      <circle cx="9" cy="8" r="3.25" stroke="currentColor" strokeWidth="1.7" />
      <path d="M3.5 19c.6-3 2.8-4.6 5.5-4.6s4.9 1.6 5.5 4.6" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" />
      <path d="M16 5.2a3 3 0 0 1 0 5.6M17.2 14.7c2 .5 3.2 2 3.6 4.3" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" />
    </svg>
  ),
  messages: (
    <svg viewBox="0 0 24 24" className="h-5 w-5" fill="none" aria-hidden="true">
      <path
        d="M4 6.5A2.5 2.5 0 0 1 6.5 4h11A2.5 2.5 0 0 1 20 6.5v8a2.5 2.5 0 0 1-2.5 2.5H9l-5 3z"
        stroke="currentColor"
        strokeWidth="1.7"
        strokeLinejoin="round"
      />
    </svg>
  ),
  profile: (
    <svg viewBox="0 0 24 24" className="h-5 w-5" fill="none" aria-hidden="true">
      <circle cx="12" cy="8" r="3.4" stroke="currentColor" strokeWidth="1.7" />
      <path d="M5 20c.7-3.6 3.5-5.4 7-5.4s6.3 1.8 7 5.4" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" />
    </svg>
  ),
};

const quickLinks: Array<{
  to: string;
  title: string;
  description: string;
  icon: IconKind;
  accent: string;
}> = [
  {
    to: "/game",
    title: "Play online",
    description: "Jump into a board with friends or bots.",
    icon: "play",
    accent: "bg-player-blue/15 text-player-blue",
  },
  {
    to: "/friends",
    title: "Friends",
    description: "Find players and manage requests.",
    icon: "friends",
    accent: "bg-player-green/15 text-player-green",
  },
  {
    to: "/chat",
    title: "Messages",
    description: "Plan your next match in real time.",
    icon: "messages",
    accent: "bg-gold/15 text-gold",
  },
  {
    to: "/profile",
    title: "Profile",
    description: "Your identity, friends, and account.",
    icon: "profile",
    accent: "bg-player-red/15 text-player-red",
  },
];

function QuickLink({
  to,
  title,
  description,
  icon,
  accent,
}: {
  to: string;
  title: string;
  description: string;
  icon: IconKind;
  accent: string;
}) {
  return (
    <Link
      to={to}
      className="group flex flex-col rounded-2xl border border-line bg-surface p-5 shadow-lg shadow-black/10 transition hover:-translate-y-0.5 hover:border-brand-500/40 hover:bg-surface-raised"
    >
      <span className={`mb-4 flex h-11 w-11 items-center justify-center rounded-xl ${accent}`}>
        {icons[icon]}
      </span>
      <span className="font-semibold text-ink">{title}</span>
      <span className="mt-1 text-sm text-ink-muted">{description}</span>
      <span className="mt-4 text-sm font-medium text-brand-300 opacity-0 transition group-hover:opacity-100">
        Open →
      </span>
    </Link>
  );
}

function PartyMark() {
  return (
    <div aria-hidden="true" className="relative hidden h-52 w-52 items-center justify-center lg:flex">
      <div className="absolute inset-0 rounded-full border border-line bg-surface/40" />
      <div className="absolute inset-6 rounded-full border border-line/70" />
      <img src="/assets/logo.svg" alt="" className="relative h-36 w-36 drop-shadow-2xl" />
    </div>
  );
}

export default function Home() {
  const auth = useAuth();
  const navigate = useNavigate();
  const { accessToken, getAccessToken, user, loading } = auth;
  const [profile, setProfile] = useState<MyProfile | null>(null);
  const [guestLoading, setGuestLoading] = useState(false);
  const [guestError, setGuestError] = useState("");

  const isGuest = user?.isGuest === true;

  const loadProfile = useCallback(async () => {
    const token = getAccessToken();
    if (!token || isGuest) {
      setProfile(null);
      return;
    }

    try {
      const data = await getMyProfile(token);
      setProfile(data);
    } catch {
      // The guest hero is still useful if the profile request fails.
    }
  }, [getAccessToken, isGuest]);

  useEffect(() => {
    void loadProfile();
  }, [loadProfile]);

  useSocketEvent<ProfileUpdatedEvent>("profile:updated", ({ user: updated }) => {
    if (user?.id !== updated.id) return;

    setProfile((current) =>
      current ? { ...current, username: updated.username, displayName: updated.displayName } : current,
    );
  });

  useSocketReconnect(() => {
    void loadProfile();
  });

  async function handleGuestPlay() {
    setGuestError("");
    setGuestLoading(true);

    try {
      const result = await createGuest();
      auth.login(result.accessToken, result.sessionId, result.user);
      navigate("/game");
    } catch (error) {
      setGuestError(error instanceof Error ? error.message : "Could not start a guest session");
    } finally {
      setGuestLoading(false);
    }
  }

  if (loading) {
    return (
      <PageContainer className="flex flex-1 items-center">
        <LoadingState label="Loading your party..." className="w-full" />
      </PageContainer>
    );
  }

  const isSignedIn = Boolean(accessToken);
  const playerName =
    profile?.displayName || profile?.username || user?.displayName || user?.username || user?.email?.split("@")[0] || "player";
  const visibleQuickLinks = isGuest
    ? [
        {
          to: "/game",
          title: "Play",
          description: "Local matches, join a room, or solo minigames.",
          icon: "play" as IconKind,
          accent: "bg-player-blue/15 text-player-blue",
        },
      ]
    : quickLinks;

  return (
    <PageContainer>
      <section className="rounded-3xl border border-line bg-surface p-6 shadow-2xl shadow-black/20 sm:p-10">
        <div className="flex items-center justify-between gap-8">
          <div className="max-w-2xl">
            <h1 className="font-display text-4xl font-black leading-tight tracking-tight text-ink sm:text-5xl">
              {isSignedIn ? (
                <>
                  Ready to roll, <span className="text-brand-300">{playerName}</span>?
                </>
              ) : (
                <>
                  Roll, race, and party <span className="text-gold">with friends.</span>
                </>
              )}
            </h1>

            <p className="mt-4 max-w-xl text-sm leading-relaxed text-ink-muted sm:text-base">
              {isGuest
                ? "Play a local match, join an existing online room, or jump into a solo minigame. Guest accounts keep things quick — no sign-up required."
                : isSignedIn
                  ? "Start a board, invite your friends, and battle through minigames for the most stars. Your next party is one click away."
                  : "42 Party is a board game you can play in your browser. Create an account, join a room, and compete in real time."}
            </p>

            <div className="mt-7 flex flex-wrap gap-3">
              {isSignedIn ? (
                <>
                  <ButtonLink to="/game" variant="gold" size="lg">
                    Play now →
                  </ButtonLink>
                  {isGuest ? (
                    <ButtonLink to="/register" variant="secondary" size="lg">
                      Create account
                    </ButtonLink>
                  ) : (
                    <>
                      <ButtonLink to="/friends" variant="secondary" size="lg">
                        Invite friends
                      </ButtonLink>
                      {user?.surveyCompleted === false && (
                        <ButtonLink to="/survey" variant="secondary" size="lg">
                          Take survey
                        </ButtonLink>
                      )}
                      {user?.isAdmin && (
                        <ButtonLink to="/admin/survey" variant="secondary" size="lg">
                          Survey results
                        </ButtonLink>
                      )}
                    </>
                  )}
                </>
              ) : (
                <>
                  <ButtonLink to="/register" variant="gold" size="lg">
                    Create account
                  </ButtonLink>
                  <Button variant="secondary" size="lg" loading={guestLoading} onClick={() => void handleGuestPlay()}>
                    Play as guest
                  </Button>
                  <ButtonLink to="/login" variant="ghost" size="lg">
                    Sign in
                  </ButtonLink>
                </>
              )}
            </div>

            {guestError && (
              <Alert variant="danger" className="mt-4">
                {guestError}
              </Alert>
            )}

            {isGuest && (
              <p className="mt-4 text-xs text-ink-faint">
                Guest accounts can join rooms but cannot host them. Social features require a full account.
              </p>
            )}
          </div>

          <PartyMark />
        </div>
      </section>

      <div className={isGuest ? "mt-6 grid gap-4" : "mt-6 grid gap-4 sm:grid-cols-2 lg:grid-cols-4"}>
        {visibleQuickLinks.map((link) => (
          <QuickLink key={link.to} {...link} />
        ))}
      </div>

      <section className="mt-6 grid gap-4 rounded-2xl border border-line bg-surface p-6 sm:p-8 lg:grid-cols-[1.2fr_1fr] lg:items-center">
        <div>
          <p className="text-xs font-semibold uppercase tracking-[0.18em] text-brand-300">How it works</p>
          <h2 className="mt-2 font-display text-2xl font-black tracking-tight text-ink">
            One board. Four players. All the chaos.
          </h2>
          <p className="mt-2 text-sm text-ink-muted">
            {isGuest
              ? "Roll the dice, buy items, collect stars, and survive the minigames. Pick a local match, ask a friend for a room code, or tackle a minigame solo."
              : "Roll the dice, buy items, collect stars, and survive the minigames. Play locally or host an online room and invite friends from your list."}
          </p>
        </div>

        <ol className="grid gap-3 text-sm text-ink-soft">
          {(isGuest
            ? [
                "Open the Play screen as a guest.",
                "Play locally, join a room by code, or pick a solo minigame.",
                "Roll, race, and win minigames to earn stars.",
                "Create an account later if you want to host or use social features.",
              ]
            : [
                "Create your account and pick a username.",
                "Host or join an online room from the Play screen.",
                "Roll, race, and win minigames to earn stars.",
                "Climb the board and finish with the most stars.",
              ]
          ).map((step, index) => (
            <li key={step} className="flex items-start gap-3">
              <span className="flex h-6 w-6 shrink-0 items-center justify-center rounded-full bg-brand-500/15 text-xs font-bold text-brand-200">
                {index + 1}
              </span>
              {step}
            </li>
          ))}
        </ol>
      </section>
    </PageContainer>
  );
}
