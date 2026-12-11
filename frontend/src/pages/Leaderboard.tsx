import { useCallback, useEffect, useRef, useState } from "react";
import { Link, useSearchParams } from "react-router-dom";
import { useAuth } from "../auth/AuthContext";
import { fetchMinigameLeaderboard, type MinigameLeaderboard } from "../api/stats";
import Avatar from "../components/ui/Avatar";
import Badge from "../components/ui/Badge";
import Button, { ButtonLink } from "../components/ui/Button";
import { Card, CardHeader } from "../components/ui/Card";
import { PageContainer, PageHeader } from "../components/ui/Page";
import { EmptyState, LoadingState } from "../components/ui/States";
import SignInPrompt from "../components/SignInPrompt";
import { placementLabel } from "../lib/format";
import {
  MINIGAME_TABS, findMinigameTab, formatMinigameScore,
  formatMinigameScoreWithUnit, minigameUnit,
} from "../lib/minigames";

export default function Leaderboard() {
  const { accessToken, getAccessToken, loading: authLoading } = useAuth();
  const [searchParams, setSearchParams] = useSearchParams();
  const requestedGame = searchParams.get("game") ?? MINIGAME_TABS[0].id;
  const activeMinigame = findMinigameTab(requestedGame) ?? MINIGAME_TABS[0];

  const [data, setData] = useState<MinigameLeaderboard | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const leaderboardRequestRef = useRef(0);

  const loadLeaderboard = useCallback(async () => {
    const requestId = ++leaderboardRequestRef.current;
    const token = getAccessToken();
    if (!token) {
      setLoading(false);
      return;
    }

    setLoading(true);
    setError("");

    try {
      const result = await fetchMinigameLeaderboard(activeMinigame.id, token);
      if (requestId !== leaderboardRequestRef.current) return;
      setData(result);
    } catch (err) {
      if (requestId !== leaderboardRequestRef.current) return;
      setData(null);
      setError(err instanceof Error ? err.message : "Failed to load leaderboard");
    } finally {
      if (requestId === leaderboardRequestRef.current) setLoading(false);
    }
  }, [getAccessToken, activeMinigame.id]);

  useEffect(() => {
    void loadLeaderboard();
  }, [loadLeaderboard]);

  if (authLoading) {
    return (
      <PageContainer>
        <LoadingState label="Loading leaderboards..." />
      </PageContainer>
    );
  }

  if (!accessToken) {
    return (
      <SignInPrompt
        icon="🏆"
        title="Sign in to view leaderboards"
        description="Leaderboards track the best online minigame scores across all players."
      />
    );
  }

  return (
    <PageContainer>
      <PageHeader
        eyebrow="Hall of fame"
        title="Minigame leaderboards"
        description="Every player's single best online score per minigame, all-time."
        actions={<ButtonLink to="/game">Play a match</ButtonLink>}
      />

      <div className="mb-6 flex flex-wrap gap-2">
        {MINIGAME_TABS.map((minigame) => (
          <Button
            key={minigame.id}
            variant={minigame.id === activeMinigame.id ? "primary" : "secondary"}
            onClick={() => setSearchParams({ game: minigame.id })}
            leftIcon={<span aria-hidden="true">{minigame.icon}</span>}
          >
            {minigame.name}
          </Button>
        ))}
      </div>

      {error && (
        <Card tone="danger" className="mb-6">
          <p className="text-sm text-red-300">{error}</p>
        </Card>
      )}

      <Card>
        <CardHeader
          title={
            <span className="flex items-center gap-2">
              <span aria-hidden="true">{activeMinigame.icon}</span>
              {activeMinigame.name}
            </span>
          }
          description={
            activeMinigame.id === "button_mash"
              ? "Ranked by fastest time to reach 100."
              : `Ranked by best single score, measured in ${activeMinigame.scoreUnit}.`
          }
          action={
            data?.yourBest !== null && data?.yourBest !== undefined ? (
              <Badge variant="brand">Your best: {formatMinigameScoreWithUnit(activeMinigame.id, data.yourBest)}</Badge>
            ) : (
              <Badge variant="neutral">No score yet</Badge>
            )
          }
        />

        {loading ? (
          <LoadingState label="Loading scores..." className="py-10" />
        ) : !data || data.entries.length === 0 ? (
          <EmptyState
            className="mt-5 py-10"
            icon={activeMinigame.icon}
            title="No scores yet"
            description={`Be the first to set a ${activeMinigame.name} score in an online match.`}
            action={<ButtonLink to="/game">Play now</ButtonLink>}
          />
        ) : (
          <div className="mt-5 space-y-2">
            {data.entries.map((entry) => (
              <Link
                key={entry.user.id}
                to={`/profile/${encodeURIComponent(entry.user.username)}`}
                className="flex items-center gap-3 rounded-xl border border-line bg-canvas-soft p-3 transition hover:border-brand-500/40 hover:bg-surface-raised sm:p-4"
              >
                <span className="w-8 shrink-0 text-center text-sm font-bold text-ink-muted">
                  {placementLabel(entry.rank)}
                </span>
                <Avatar name={entry.user.displayName || entry.user.username} size="sm" />
                <div className="min-w-0 flex-1">
                  <p className="truncate font-medium text-ink">{entry.user.displayName || entry.user.username}</p>
                  <p className="truncate text-xs text-ink-muted">
                    @{entry.user.username} · {entry.gamesPlayed} {entry.gamesPlayed === 1 ? "game" : "games"}
                  </p>
                </div>
                <div className="shrink-0 text-right">
                  <p className="font-display text-lg font-black text-ink">
                    {formatMinigameScore(activeMinigame.id, entry.bestScore)}
                  </p>
                  <p className="text-xs text-ink-muted">{minigameUnit(activeMinigame.id)}</p>
                </div>
              </Link>
            ))}
          </div>
        )}
      </Card>
    </PageContainer>
  );
}
