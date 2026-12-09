import Alert from "../components/ui/Alert";
import Avatar from "../components/ui/Avatar";
import Badge from "../components/ui/Badge";
import Button, { ButtonLink } from "../components/ui/Button";
import ConfirmDialog from "../components/ui/ConfirmDialog";
import Input from "../components/ui/Input";
import Modal from "../components/ui/Modal";
import SignInPrompt from "../components/SignInPrompt";
import { Card, CardHeader } from "../components/ui/Card";
import { EmptyState, LoadingState } from "../components/ui/States";
import { Link, useNavigate, useParams } from "react-router-dom";
import { PageContainer, PageHeader } from "../components/ui/Page";
import { cn } from "../lib/cn";
import { fetchPlayerHistory, fetchPlayerStats, type PlayerHistory, type PlayerStats } from "../api/stats";
import { formatDate, formatDuration, placementLabel } from "../lib/format";
import { logout as apiLogout } from "../api/auth";
import { useAuth } from "../auth/AuthContext";
import { useCallback, useEffect, useRef, useState } from "react";
import {
  validateDeleteAccountForm,
  validateDisplayName,
  validateProfileForm,
  validateUsername,
  type DeleteAccountFormErrors,
  type ProfileFormErrors,
} from "../lib/validation";
import {
  deleteAvatar, deleteMyAccount, getMyProfile, getUserProfile,
  sendFriendRequest, updateMyProfile, uploadAvatar,
  removeFriend as apiRemoveFriend, type ProfileData,
} from "../api/users";
import {
  formatMinigameScore, formatMinigameScoreWithUnit,
  minigameIcon, minigameName, minigameUnit,
} from "../lib/minigames";
import { useRealtime } from "../realtime/RealtimeProvider";
import { useSocketEvent, useSocketReconnect } from "../realtime/useSocketEvent";
import type {
  FriendRemovedEvent,
  FriendRequestEvent,
  ProfileUpdatedEvent,
  UserDeletedEvent,
} from "../realtime/types";

function StatTile({ label, value, hint }: { label: string; value: string | number; hint?: string }) {
  return (
    <div className="rounded-xl border border-line bg-canvas-soft p-4">
      <p className="text-xs font-medium uppercase tracking-wide text-ink-faint">{label}</p>
      <p className="mt-1 font-display text-2xl font-black text-ink">{value}</p>
      {hint && <p className="mt-0.5 text-xs text-ink-muted">{hint}</p>}
    </div>
  );
}

export default function Profile() {
  const { username } = useParams<{ username: string }>();
  const navigate = useNavigate();
  const { accessToken, getAccessToken, loading: authLoading, logout, updateUser } = useAuth();
  const { isOnline } = useRealtime();

  const [profile, setProfile] = useState<ProfileData | null>(null);
  const [loading, setLoading] = useState(true);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");

  const avatarInputRef = useRef<HTMLInputElement>(null);
  const [avatarBusy, setAvatarBusy] = useState(false);
  const [avatarError, setAvatarError] = useState("");
  const [avatarNotice, setAvatarNotice] = useState("");

  const [editingProfile, setEditingProfile] = useState(false);
  const [editUsername, setEditUsername] = useState("");
  const [editDisplayName, setEditDisplayName] = useState("");
  const [editErrors, setEditErrors] = useState<ProfileFormErrors>({});
  const [editSaving, setEditSaving] = useState(false);

  const [showDeleteModal, setShowDeleteModal] = useState(false);
  const [deleteUsername, setDeleteUsername] = useState("");
  const [deletePassword, setDeletePassword] = useState("");
  const [deleteErrors, setDeleteErrors] = useState<DeleteAccountFormErrors>({});
  const [deleteSaving, setDeleteSaving] = useState(false);

  const [confirmRemove, setConfirmRemove] = useState(false);
  const [removeBusy, setRemoveBusy] = useState(false);

  const [stats, setStats] = useState<PlayerStats | null>(null);
  const [history, setHistory] = useState<PlayerHistory | null>(null);
  const [statsLoading, setStatsLoading] = useState(true);
  const [statsError, setStatsError] = useState("");
  const profileRequestRef = useRef(0);
  const statsRequestRef = useRef(0);

  const loadProfile = useCallback(async (silent = false) => {
    const requestId = ++profileRequestRef.current;
    const token = getAccessToken();
    if (!token) return;

    if (!silent) setLoading(true);
    setError("");

    try {
      const data = username ? await getUserProfile(username, token) : await getMyProfile(token);
      if (requestId !== profileRequestRef.current) return;

      setProfile(data);

      if (data.relationship.isOwnProfile) {
        updateUser({
          username: data.username,
          displayName: data.displayName,
          avatarUrl: data.avatarUrl,
        });
      }
    } catch (err) {
      if (requestId !== profileRequestRef.current) return;

      if (!silent) {
        setProfile(null);
        setError(err instanceof Error ? err.message : "Failed to load profile");
      }
    } finally {
      if (requestId === profileRequestRef.current) setLoading(false);
    }
  }, [getAccessToken, username, updateUser]);

  const hasToken = Boolean(accessToken);

  useEffect(() => {
    if (authLoading) return;

    if (!hasToken) {
      setLoading(false);
      return;
    }

    void loadProfile();
  }, [authLoading, hasToken, loadProfile]);

  useEffect(() => {
    if (profile) {
      setEditUsername(profile.username);
      setEditDisplayName(profile.displayName ?? "");
    }
  }, [profile]);

  const profileUsername = profile?.username;

  const loadStats = useCallback(async (silent = false) => {
    const requestId = ++statsRequestRef.current;
    const token = getAccessToken();
    if (!token || !profileUsername) {
      setStats(null);
      setHistory(null);
      setStatsError("");
      setStatsLoading(false);
      return;
    }

    if (!silent) setStatsLoading(true);
    setStatsError("");

    try {
      const [statsResult, historyResult] = await Promise.all([
        fetchPlayerStats(profileUsername, token),
        fetchPlayerHistory(profileUsername, token),
      ]);
      if (requestId !== statsRequestRef.current) return;

      setStats(statsResult);
      setHistory(historyResult);
    } catch (err) {
      if (requestId !== statsRequestRef.current) return;

      if (!silent) {
        setStats(null);
        setHistory(null);
        setStatsError(err instanceof Error ? err.message : "Failed to load game stats");
      }
    } finally {
      if (requestId === statsRequestRef.current) setStatsLoading(false);
    }
  }, [getAccessToken, profileUsername]);

  useEffect(() => {
    void loadStats();
  }, [loadStats]);

  // Friend requests and removals change the relationship panel and friend count.
  useSocketEvent<FriendRequestEvent>("friend_request:new", () => {
    void loadProfile(true);
  });

  useSocketEvent<FriendRequestEvent>("friend_request:updated", () => {
    void loadProfile(true);
  });

  useSocketEvent<FriendRemovedEvent>("friend:removed", () => {
    void loadProfile(true);
  });

  // Names, avatars, and nested friend avatars update everywhere.
  useSocketEvent<ProfileUpdatedEvent>("profile:updated", ({ user: updated }) => {
    if (!profile) return;

    if (profile.id === updated.id && profile.username !== updated.username) {
      navigate(`/profile/${encodeURIComponent(updated.username)}`, { replace: true });
    }

    setProfile((current) => {
      if (!current) return current;

      const next = current.id === updated.id ? { ...current, ...updated } : current;

      return {
        ...next,
        friends: next.friends.map((friend) =>
          friend.id === updated.id ? { ...friend, ...updated } : friend,
        ),
      };
    });
  });

  useSocketEvent<UserDeletedEvent>("user:deleted", ({ userId }) => {
    if (profile?.id === userId) {
      if (!profile.relationship.isOwnProfile) {
        setProfile(null);
        setError("This player deleted their account.");
      }
      return;
    }

    setProfile((current) =>
      current
        ? { ...current, friends: current.friends.filter((friend) => friend.id !== userId) }
        : current,
    );
  });

  useSocketReconnect(() => {
    void loadProfile(true);
    void loadStats(true);
  });

  async function addFriend() {
    if (!accessToken || !profile) return;

    setBusy(true);
    setError("");
    setNotice("");

    try {
      await sendFriendRequest(profile.id, accessToken);

      setNotice("Friend request sent.");
      await loadProfile();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Failed to send friend request");
    } finally {
      setBusy(false);
    }
  }

  async function removeFriend() {
    if (!accessToken || !profile) return;

    setRemoveBusy(true);
    setError("");
    setNotice("");

    try {
      await apiRemoveFriend(profile.id, accessToken);

      setNotice(`${profile.displayName || profile.username} was removed from your friends.`);
      setConfirmRemove(false);
      await loadProfile();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Failed to remove friend");
      setConfirmRemove(false);
    } finally {
      setRemoveBusy(false);
    }
  }

  // Save the new profile and keep the URL in sync when the username changes.
  async function saveProfile() {
    if (!accessToken || !profile) return;

    setError("");
    setNotice("");

    const nextErrors = validateProfileForm({
      username: editUsername,
      displayName: editDisplayName,
    });

    setEditErrors(nextErrors);

    if (Object.keys(nextErrors).length > 0) return;

    setEditSaving(true);

    try {
      const { username: normalizedUsername } = validateUsername(editUsername);

      const updated = await updateMyProfile(
        {
          username: normalizedUsername,
          displayName: editDisplayName.trim() === "" ? null : editDisplayName.trim(),
        },
        accessToken
      );

      setNotice("Profile updated.");
      setEditingProfile(false);
      updateUser({
        username: updated.username,
        displayName: updated.displayName,
        avatarUrl: updated.avatarUrl,
      });

      if (updated.username !== profile.username) {
        navigate(`/profile/${encodeURIComponent(updated.username)}`);
        return;
      }

      await loadProfile();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Failed to update profile");
    } finally {
      setEditSaving(false);
    }
  }

  async function handleAvatarSelected(event: React.ChangeEvent<HTMLInputElement>) {
    const file = event.target.files?.[0];

    // Allow choosing the same file again later.
    event.target.value = "";

    if (!file || !accessToken) return;

    setAvatarError("");
    setAvatarNotice("");

    // Validate the file type and size before uploading.
    if (!["image/jpeg", "image/png", "image/webp"].includes(file.type)) {
      setAvatarError("Use a JPG, PNG, or WebP image.");
      return;
    }

    if (file.size > 5 * 1024 * 1024) {
      setAvatarError("Image must be 5 MB or smaller.");
      return;
    }

    setAvatarBusy(true);

    try {
      const result = await uploadAvatar(file, accessToken);

      setProfile((current) => (current ? { ...current, avatarUrl: result.avatarUrl } : current));
      updateUser({ avatarUrl: result.avatarUrl });
      setAvatarNotice("Profile picture updated.");
    } catch (err) {
      setAvatarError(err instanceof Error ? err.message : "Failed to upload profile picture");
    } finally {
      setAvatarBusy(false);
    }
  }

  async function handleAvatarRemove() {
    if (!accessToken) return;

    setAvatarBusy(true);
    setAvatarError("");
    setAvatarNotice("");

    try {
      const result = await deleteAvatar(accessToken);

      setProfile((current) => (current ? { ...current, avatarUrl: result.avatarUrl } : current));
      updateUser({ avatarUrl: null });
      setAvatarNotice("Profile picture removed.");
    } catch (err) {
      setAvatarError(err instanceof Error ? err.message : "Failed to remove profile picture");
    } finally {
      setAvatarBusy(false);
    }
  }

  async function deleteAccount() {
    if (!accessToken || !profile) return;

    // Require the exact username and password before deleting.
    const nextErrors = validateDeleteAccountForm({
      typedUsername: deleteUsername,
      username: profile.username,
      password: deletePassword,
      requiresPassword: profile.hasPassword === true,
    });

    setDeleteErrors(nextErrors);

    if (Object.keys(nextErrors).length > 0) return;

    setDeleteSaving(true);
    setError("");
    setNotice("");

    try {
      await deleteMyAccount(
        {
          username: deleteUsername.trim().toLowerCase(),
          password: profile.hasPassword ? deletePassword : undefined,
        },
        accessToken
      );

      try {
        await apiLogout(accessToken);
      } catch {
        // Clear the local session even if the server logout fails.
      }

      logout();
      navigate("/");
    } catch (err) {
      setError(err instanceof Error ? err.message : "Failed to delete account");
    } finally {
      setDeleteSaving(false);
    }
  }

  if (authLoading || loading) {
    return (
      <PageContainer>
        <LoadingState label="Loading profile..." />
      </PageContainer>
    );
  }

  if (!accessToken) {
    return (
      <SignInPrompt
        icon="🔒"
        title="Sign in to view profiles"
        description="You need an account to see player profiles, friends, and social actions."
      />
    );
  }

  if (!profile) {
    return (
      <PageContainer>
        <EmptyState
          icon="!"
          title="Profile not found"
          description={error || "This player may have changed their username or deleted their account."}
          action={
            <Button variant="secondary" onClick={() => navigate(-1)}>
              Go back
            </Button>
          }
        />
      </PageContainer>
    );
  }

  const isOwnProfile = profile.relationship.isOwnProfile;
  const displayName = profile.displayName || profile.username;
  const isProfileOnline = isOnline(profile.id, profile.isOnline);

  return (
    <PageContainer>
      <PageHeader
        onBack={() => navigate(-1)}
        eyebrow={isOwnProfile ? "Your profile" : "Player profile"}
        title={displayName}
        description={`@${profile.username}`}
        actions={
          isOwnProfile ? (
            <>
              <ButtonLink to="/friends" variant="secondary">
                Manage friends
              </ButtonLink>
              <Button
                onClick={() => {
                  setEditingProfile(true);
                  setEditErrors({});
                  setError("");
                  setNotice("");
                  setAvatarError("");
                  setAvatarNotice("");
                }}
              >
                Edit profile
              </Button>
            </>
          ) : profile.relationship.areFriends ? (
            <>
              <ButtonLink to={`/chat?username=${encodeURIComponent(profile.username)}`}>Message</ButtonLink>
              <Button variant="danger" onClick={() => setConfirmRemove(true)} disabled={busy}>
                Remove friend
              </Button>
            </>
          ) : profile.relationship.outgoingRequestPending ? (
            <Badge variant="warning" dot>
              Request sent
            </Badge>
          ) : profile.relationship.incomingRequestPending ? (
            <ButtonLink to="/friends" variant="success">
              Respond to request
            </ButtonLink>
          ) : (
            <Button onClick={() => void addFriend()} loading={busy}>
              {busy ? "Please wait..." : "Add friend"}
            </Button>
          )
        }
      />

      <div className="mb-5 space-y-3">
        {error && <Alert variant="danger">{error}</Alert>}
        {notice && <Alert variant="success">{notice}</Alert>}
      </div>

      <Card padding="lg">
        <div className="flex flex-col gap-5 sm:flex-row sm:items-center">
          <Avatar name={displayName} src={profile.avatarUrl} size="xl" />

          <div className="min-w-0 flex-1">
            <div className="flex flex-wrap items-center gap-2">
              <Badge variant={isProfileOnline ? "success" : "neutral"} dot>
                {isProfileOnline ? "Online" : "Offline"}
              </Badge>

              <Badge variant="neutral">
                {profile.friends.length} {profile.friends.length === 1 ? "friend" : "friends"}
              </Badge>

              {isOwnProfile && <Badge variant="brand">This is you</Badge>}
            </div>

            <p className="mt-3 max-w-xl text-sm text-ink-muted">
              {isOwnProfile
                ? "This is how other players see you. Keep your display name and username fresh before your next match."
                : `Say hello to ${displayName} and invite them to your next online party.`}
            </p>
          </div>
        </div>
      </Card>

      <Card className="mt-6">
        <CardHeader
          title="Game stats"
          description="Online play only — bots and offline practice are not recorded."
          action={
            <ButtonLink to="/leaderboards" variant="secondary" size="sm">
              Leaderboards
            </ButtonLink>
          }
        />

        {statsLoading ? (
          <LoadingState label="Loading game stats..." className="py-10" />
        ) : statsError ? (
          <Alert variant="danger" className="mt-5">
            {statsError}
          </Alert>
        ) : stats ? (
          <>
            <div className="mt-5 grid grid-cols-2 gap-3 sm:grid-cols-3 lg:grid-cols-5">
              <StatTile label="Matches" value={stats.overall.matchesPlayed} />
              <StatTile label="Wins" value={stats.overall.wins} />
              <StatTile label="Win rate" value={`${Math.round(stats.overall.winRate * 100)}%`} />
              <StatTile
                label="Best finish"
                value={stats.overall.bestPlacement === null ? "—" : placementLabel(stats.overall.bestPlacement)}
              />
              <StatTile
                label="Avg. finish"
                value={stats.overall.averagePlacement === null ? "—" : `#${stats.overall.averagePlacement}`}
              />
              <StatTile label="Stars earned" value={stats.overall.totalStars} />
              <StatTile label="Coins earned" value={stats.overall.totalCoins} />
              <StatTile label="Minigames" value={stats.overall.minigamesPlayed} />
              <StatTile label="Minigame wins" value={stats.overall.minigameWins} />
              <StatTile
                label="Achievements"
                value={`${stats.overall.achievementsUnlocked}/${stats.overall.achievementsTotal}`}
              />
            </div>

            <div className="mt-6">
              <div className="flex flex-wrap items-center justify-between gap-2">
                <h3 className="font-semibold text-ink">Minigames</h3>
                <p className="text-xs text-ink-muted">Tap a minigame to see its leaderboard.</p>
              </div>

              <div className="mt-3 grid gap-3 md:grid-cols-3">
                {stats.minigames.map((minigame) => (
                  <Link
                    key={minigame.id}
                    to={`/leaderboards?game=${encodeURIComponent(minigame.id)}`}
                    className="rounded-xl border border-line bg-canvas-soft p-4 transition hover:border-brand-500/40 hover:bg-surface-raised"
                  >
                    <div className="flex items-start justify-between gap-3">
                      <span className="text-2xl" aria-hidden="true">
                        {minigame.icon}
                      </span>
                      <Badge variant="neutral">
                        {minigame.played} {minigame.played === 1 ? "game" : "games"}
                      </Badge>
                    </div>

                    <p className="mt-3 font-semibold text-ink">{minigame.name}</p>
                    <p className="text-xs text-ink-muted">
                      {minigame.scoreLabel}:{" "}
                      <span className="font-semibold text-ink">
                        {formatMinigameScoreWithUnit(minigame.id, minigame.bestScore)}
                      </span>
                    </p>

                    <div className="mt-3 flex flex-wrap gap-2 text-xs text-ink-muted">
                      <span>{minigame.wins} wins</span>
                      <span aria-hidden="true">·</span>
                      <span>avg {formatMinigameScoreWithUnit(minigame.id, minigame.averageScore)}</span>
                      <span aria-hidden="true">·</span>
                      <span>{minigame.coinsEarned} coins</span>
                    </div>
                  </Link>
                ))}
              </div>
            </div>

            <div className="mt-6">
              <div className="flex flex-wrap items-center justify-between gap-2">
                <h3 className="font-semibold text-ink">Achievements</h3>
                <Badge variant="brand">
                  {stats.overall.achievementsUnlocked} of {stats.overall.achievementsTotal} unlocked
                </Badge>
              </div>

              <div className="mt-3 grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
                {stats.achievements.map((achievement) => (
                  <div
                    key={achievement.id}
                    className={cn(
                      "rounded-xl border p-4 transition",
                      achievement.unlocked ? "border-gold/30 bg-gold/5" : "border-line bg-canvas-soft opacity-60"
                    )}
                  >
                    <div className="flex items-start gap-3">
                      <span
                        aria-hidden="true"
                        className={cn(
                          "flex h-10 w-10 shrink-0 items-center justify-center rounded-xl border text-xl",
                          achievement.unlocked ? "border-gold/30 bg-gold/10" : "border-line bg-surface-raised grayscale"
                        )}
                      >
                        {achievement.icon}
                      </span>
                      <div className="min-w-0">
                        <p className="font-medium text-ink">{achievement.title}</p>
                        <p className="mt-0.5 text-xs text-ink-muted">{achievement.description}</p>
                        <p className="mt-1 text-[11px] uppercase tracking-wide text-ink-faint">
                          {achievement.unlocked ? `Unlocked ${formatDate(achievement.unlockedAt)}` : "Locked"}
                        </p>
                      </div>
                    </div>
                  </div>
                ))}
              </div>
            </div>
          </>
        ) : null}
      </Card>

      <Card className="mt-6">
        <CardHeader title="Recent matches" description="Your latest online board games." />

        {statsLoading ? (
          <LoadingState label="Loading matches..." className="py-10" />
        ) : !history || history.matches.length === 0 ? (
          <EmptyState
            className="mt-5 py-8"
            icon="🎲"
            title="No matches yet"
            description="Finish an online match and it will show up here."
            action={isOwnProfile ? <ButtonLink to="/game">Play a match</ButtonLink> : undefined}
          />
        ) : (
          <div className="mt-5 space-y-3">
            {history.matches.map((match) => (
              <div key={match.id} className="rounded-xl border border-line bg-canvas-soft p-4">
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <div className="flex flex-wrap items-center gap-2">
                    <Badge variant={match.isWinner ? "gold" : "neutral"}>{placementLabel(match.placement)}</Badge>
                    <span className="text-sm text-ink-muted">{formatDate(match.endedAt)}</span>
                  </div>

                  <div className="flex flex-wrap gap-2">
                    <Badge variant="neutral">⭐ {match.stars}</Badge>
                    <Badge variant="neutral">🪙 {match.coins}</Badge>
                    <Badge variant="neutral">{match.totalTurns} turns</Badge>
                    <Badge variant="neutral">{formatDuration(match.durationSeconds)}</Badge>
                  </div>
                </div>

                <div className="mt-3 flex flex-wrap gap-x-4 gap-y-1 text-xs text-ink-muted">
                  {match.players.map((player) => (
                    <span
                      key={`${match.id}-${player.userId}-${player.placement}`}
                      className={cn(player.userId === profile.id && "font-semibold text-ink")}
                    >
                      #{player.placement} {player.playerName} · ⭐{player.stars} 🪙{player.coins}
                    </span>
                  ))}
                </div>
              </div>
            ))}
          </div>
        )}
      </Card>

      <Card className="mt-6">
        <CardHeader
          title="Recent minigames"
          description="Individual online minigame results behind the leaderboards."
        />

        {statsLoading ? (
          <LoadingState label="Loading minigames..." className="py-10" />
        ) : !history || history.minigames.length === 0 ? (
          <EmptyState
            className="mt-5 py-8"
            icon="🎮"
            title="No minigame results yet"
            description="Minigame scores are recorded when you play them in an online match."
            action={isOwnProfile ? <ButtonLink to="/game">Play a match</ButtonLink> : undefined}
          />
        ) : (
          <div className="mt-5 space-y-2">
            {history.minigames.map((result) => (
              <div
                key={result.id}
                className="flex flex-wrap items-center gap-3 rounded-xl border border-line bg-canvas-soft p-3 sm:p-4"
              >
                <span className="text-2xl" aria-hidden="true">
                  {minigameIcon(result.minigameId)}
                </span>

                <div className="min-w-0 flex-1">
                  <p className="truncate font-medium text-ink">{minigameName(result.minigameId)}</p>
                  <p className="truncate text-xs text-ink-muted">
                    Minigame {result.roundNumber} · {formatDate(result.playedAt)}
                  </p>
                </div>

                <Badge variant={result.placement === 1 ? "gold" : "neutral"}>{placementLabel(result.placement)}</Badge>

                <div className="shrink-0 text-right">
                  <p className="font-display text-lg font-black text-ink">
                    {formatMinigameScore(result.minigameId, result.score)}{" "}
                    <span className="text-xs font-medium text-ink-muted">{minigameUnit(result.minigameId)}</span>
                  </p>
                  <p className="text-xs text-ink-muted">+{result.coinsEarned} coins</p>
                </div>
              </div>
            ))}
          </div>
        )}
      </Card>

      <Card className="mt-6">
        <CardHeader
          title={`Friends (${profile.friends.length})`}
          description={isOwnProfile ? "Players you have added to your party." : "Players in this person's party."}
        />

        {profile.friends.length === 0 ? (
          <EmptyState
            className="mt-5 py-8"
            icon="♥"
            title="No friends yet"
            description={
              isOwnProfile
                ? "Search for players on the Friends page to build your party."
                : "This player hasn't added any friends yet."
            }
            action={
              isOwnProfile ? (
                <ButtonLink to="/friends" variant="secondary">
                  Find friends
                </ButtonLink>
              ) : undefined
            }
          />
        ) : (
          <div className="mt-5 grid gap-3 sm:grid-cols-2">
            {profile.friends.map((friend) => (
              <Link
                key={friend.id}
                to={`/profile/${encodeURIComponent(friend.username)}`}
                className="flex items-center gap-3 rounded-xl border border-line bg-canvas-soft p-4 transition hover:border-brand-500/40 hover:bg-surface-raised"
              >
                <span className="relative shrink-0">
                  <Avatar name={friend.displayName || friend.username} src={friend.avatarUrl} size="md" />
                  <span
                    title={isOnline(friend.id, friend.isOnline) ? "Online" : "Offline"}
                    className={cn(
                      "absolute -bottom-0.5 -right-0.5 h-2.5 w-2.5 rounded-full border-2 border-surface-raised",
                      isOnline(friend.id, friend.isOnline) ? "bg-emerald-400" : "bg-ink-faint/60",
                    )}
                  />
                </span>
                <div className="min-w-0">
                  <p className="truncate font-medium text-ink">{friend.displayName || friend.username}</p>
                  <p className="truncate text-sm text-ink-muted">@{friend.username}</p>
                </div>
              </Link>
            ))}
          </div>
        )}
      </Card>

      {isOwnProfile && (
        <Card className="mt-6" padding="lg" tone="danger">
          <h2 className="text-lg font-semibold text-red-300">Danger zone</h2>
          <p className="mt-1 max-w-2xl text-sm text-ink-muted">
            Deleting your account is permanent. Your profile, friends, messages, and sessions will be removed.
          </p>

          <Button
            variant="danger"
            className="mt-5"
            onClick={() => {
              setShowDeleteModal(true);
              setDeleteUsername("");
              setDeletePassword("");
              setDeleteErrors({});
              setError("");
              setNotice("");
            }}
          >
            Delete account
          </Button>
        </Card>
      )}

      <Modal
        open={editingProfile}
        onClose={() => {
          if (!editSaving) {
            setEditingProfile(false);
            setAvatarError("");
            setAvatarNotice("");
          }
        }}
        title="Edit profile"
        description="Choose how other players see you around the party."
        footer={
          <>
            <Button
              variant="secondary"
              disabled={editSaving || avatarBusy}
              onClick={() => {
                setEditingProfile(false);
                setEditUsername(profile.username);
                setEditDisplayName(profile.displayName ?? "");
                setEditErrors({});
                setError("");
                setAvatarError("");
                setAvatarNotice("");
              }}
            >
              Cancel
            </Button>
            <Button onClick={() => void saveProfile()} loading={editSaving} disabled={avatarBusy}>
              {editSaving ? "Saving..." : "Save changes"}
            </Button>
          </>
        }
      >
        <div className="space-y-4">
          <div className="flex flex-col gap-4 rounded-xl border border-line bg-canvas-soft p-4 sm:flex-row sm:items-center">
            <Avatar name={displayName} src={profile.avatarUrl} size="lg" />

            <div className="min-w-0 flex-1 space-y-2">
              <div>
                <p className="text-sm font-medium text-ink">Profile picture</p>
                <p className="text-xs text-ink-muted">
                  JPG, PNG, or WebP up to 5 MB. Picture changes save immediately.
                </p>
              </div>

              <div className="flex flex-wrap gap-2">
                <Button
                  type="button"
                  variant="secondary"
                  size="sm"
                  loading={avatarBusy}
                  onClick={() => avatarInputRef.current?.click()}
                >
                  {profile.avatarUrl ? "Change picture" : "Upload picture"}
                </Button>

                {profile.avatarUrl && (
                  <Button
                    type="button"
                    variant="danger"
                    size="sm"
                    disabled={avatarBusy}
                    onClick={() => void handleAvatarRemove()}
                  >
                    Remove
                  </Button>
                )}

                <input
                  ref={avatarInputRef}
                  type="file"
                  accept="image/png,image/jpeg,image/webp"
                  className="hidden"
                  onChange={(event) => void handleAvatarSelected(event)}
                />
              </div>

              {avatarError && <p className="text-xs text-red-400">{avatarError}</p>}
              {avatarNotice && <p className="text-xs text-emerald-300">{avatarNotice}</p>}
            </div>
          </div>

          <Input
            id="edit-username"
            label="Username"
            value={editUsername}
            error={editErrors.username}
            maxLength={32}
            onChange={(event) => {
              setEditUsername(event.target.value);
              setEditErrors((current) => ({ ...current, username: undefined }));
            }}
            onBlur={() =>
              setEditErrors((current) => ({
                ...current,
                username: validateUsername(editUsername).error ?? undefined,
              }))
            }
            hint="Lowercase letters, numbers, and underscores only."
          />
          <Input
            id="edit-display-name"
            label="Display name"
            value={editDisplayName}
            error={editErrors.displayName}
            maxLength={50}
            onChange={(event) => {
              setEditDisplayName(event.target.value);
              setEditErrors((current) => ({ ...current, displayName: undefined }));
            }}
            onBlur={() =>
              setEditErrors((current) => ({
                ...current,
                displayName: validateDisplayName(editDisplayName) ?? undefined,
              }))
            }
            placeholder="Optional"
          />
          {error && <Alert variant="danger">{error}</Alert>}
        </div>
      </Modal>

      <Modal
        open={showDeleteModal}
        onClose={() => {
          if (!deleteSaving) setShowDeleteModal(false);
        }}
        danger
        title="Delete account"
        description={
          <>
            This action cannot be undone. Type your username{" "}
            <span className="font-semibold text-ink">@{profile.username}</span> to confirm.
          </>
        }
        footer={
          <>
            <Button variant="secondary" disabled={deleteSaving} onClick={() => setShowDeleteModal(false)}>
              Cancel
            </Button>
            <Button variant="danger" onClick={() => void deleteAccount()} loading={deleteSaving}>
              {deleteSaving ? "Deleting..." : "Delete account"}
            </Button>
          </>
        }
      >
        <div className="space-y-4">
          <Input
            id="delete-username"
            label="Username"
            value={deleteUsername}
            error={deleteErrors.username}
            onChange={(event) => {
              setDeleteUsername(event.target.value);
              setDeleteErrors((current) => ({ ...current, username: undefined }));
            }}
            onBlur={() =>
              setDeleteErrors((current) => ({
                ...current,
                username:
                  deleteUsername.trim().toLowerCase() !== profile.username ? "Username does not match" : undefined,
              }))
            }
            placeholder="Enter your username"
          />

          {profile.hasPassword && (
            <Input
              id="delete-password"
              label="Password"
              type="password"
              value={deletePassword}
              error={deleteErrors.password}
              onChange={(event) => {
                setDeletePassword(event.target.value);
                setDeleteErrors((current) => ({ ...current, password: undefined }));
              }}
              onBlur={() =>
                setDeleteErrors((current) => ({
                  ...current,
                  password: !deletePassword ? "Password is required" : undefined,
                }))
              }
              placeholder="Enter your password"
              autoComplete="current-password"
            />
          )}

          {error && <Alert variant="danger">{error}</Alert>}
        </div>
      </Modal>

      <ConfirmDialog
        open={confirmRemove}
        title="Remove friend?"
        description={`Remove ${displayName} from your friends list? You can always send a new request later.`}
        confirmLabel="Remove friend"
        loading={removeBusy}
        onConfirm={() => void removeFriend()}
        onClose={() => {
          if (!removeBusy) setConfirmRemove(false);
        }}
      />
    </PageContainer>
  );
}
