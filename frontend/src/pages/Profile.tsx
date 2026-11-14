import { useCallback, useEffect, useRef, useState } from "react";
import { Link, useNavigate, useParams } from "react-router-dom";
import { useAuth } from "../auth/AuthContext";
import { deleteAvatar, deleteMyAccount, updateMyProfile, uploadAvatar } from "../api/users";
import { logout as apiLogout } from "../api/auth";
import { apiFetchAuth } from "../api/client";
import Alert from "../components/ui/Alert";
import Avatar from "../components/ui/Avatar";
import Badge from "../components/ui/Badge";
import Button, { ButtonLink } from "../components/ui/Button";
import { Card, CardHeader } from "../components/ui/Card";
import ConfirmDialog from "../components/ui/ConfirmDialog";
import Input from "../components/ui/Input";
import Modal from "../components/ui/Modal";
import { PageContainer, PageHeader } from "../components/ui/Page";
import { EmptyState, LoadingState } from "../components/ui/States";

interface ProfileUser {
  id: string;
  username: string;
  displayName: string | null;
  avatarUrl: string | null;
  isOnline: boolean;
}

interface ProfileData extends ProfileUser {
  hasPassword?: boolean;
  friends: ProfileUser[];
  relationship: {
    isOwnProfile: boolean;
    areFriends: boolean;
    outgoingRequestPending: boolean;
    incomingRequestPending: boolean;
  };
}

export default function Profile() {
  const { username } = useParams<{ username: string }>();
  const navigate = useNavigate();
  const { accessToken, loading: authLoading, logout, updateUser } = useAuth();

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
  const [editSaving, setEditSaving] = useState(false);

  const [showDeleteModal, setShowDeleteModal] = useState(false);
  const [deleteUsername, setDeleteUsername] = useState("");
  const [deletePassword, setDeletePassword] = useState("");
  const [deleteSaving, setDeleteSaving] = useState(false);

  const [confirmRemove, setConfirmRemove] = useState(false);
  const [removeBusy, setRemoveBusy] = useState(false);

  const loadProfile = useCallback(async () => {
    if (!accessToken) return;

    setLoading(true);
    setError("");

    try {
      const path = username ? `/users/${encodeURIComponent(username)}/profile` : "/users/me/profile";

      const data = await apiFetchAuth<ProfileData>(path, accessToken);

      setProfile(data);

      if (data.relationship.isOwnProfile) {
        updateUser({
          username: data.username,
          displayName: data.displayName,
          avatarUrl: data.avatarUrl,
        });
      }
    } catch (err) {
      setProfile(null);
      setError(err instanceof Error ? err.message : "Failed to load profile");
    } finally {
      setLoading(false);
    }
  }, [accessToken, username, updateUser]);

  useEffect(() => {
    if (authLoading) return;

    if (!accessToken) {
      setLoading(false);
      return;
    }

    void loadProfile();
  }, [authLoading, accessToken, loadProfile]);

  useEffect(() => {
    if (profile) {
      setEditUsername(profile.username);
      setEditDisplayName(profile.displayName ?? "");
    }
  }, [profile]);

  async function addFriend() {
    if (!accessToken || !profile) return;

    setBusy(true);
    setError("");
    setNotice("");

    try {
      await apiFetchAuth(`/friends/requests/${encodeURIComponent(profile.id)}`, accessToken, {
        method: "POST",
      });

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
      await apiFetchAuth(`/friends/${encodeURIComponent(profile.id)}`, accessToken, { method: "DELETE" });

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

  async function saveProfile() {
    if (!accessToken || !profile) return;

    setEditSaving(true);
    setError("");
    setNotice("");

    try {
      const normalizedUsername = editUsername.trim().toLowerCase();
      if (!/^[a-z0-9_]+$/.test(normalizedUsername)) {
        throw new Error("Username can only contain lowercase letters, numbers, and underscores");
      }
      if (normalizedUsername.length < 3) {
        throw new Error("Username must be at least 3 characters");
      }

      const updated = await updateMyProfile(
        {
          username: normalizedUsername,
          displayName: editDisplayName.trim() === "" ? null : editDisplayName.trim(),
        },
        accessToken,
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

    if (deleteUsername.trim().toLowerCase() !== profile.username) {
      setError("Username does not match");
      return;
    }

    if (profile.hasPassword && !deletePassword) {
      setError("Password is required");
      return;
    }

    setDeleteSaving(true);
    setError("");
    setNotice("");

    try {
      await deleteMyAccount(
        {
          username: deleteUsername.trim().toLowerCase(),
          password: profile.hasPassword ? deletePassword : undefined,
        },
        accessToken,
      );

      try {
        await apiLogout();
      } catch {
        // ignore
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
      <PageContainer>
        <EmptyState
          icon="🔒"
          title="Sign in to view profiles"
          description="You need an account to see player profiles, friends, and social actions."
          action={<ButtonLink to="/login">Sign in</ButtonLink>}
        />
      </PageContainer>
    );
  }

  if (!profile) {
    return (
      <PageContainer>
        <EmptyState
          icon="!"
          title="Profile not found"
          description={error || "This player may have changed their username or deleted their account."}
          action={<Button variant="secondary" onClick={() => navigate(-1)}>Go back</Button>}
        />
      </PageContainer>
    );
  }

  const isOwnProfile = profile.relationship.isOwnProfile;
  const displayName = profile.displayName || profile.username;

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
              <Badge variant={profile.isOnline ? "success" : "neutral"} dot>
                {profile.isOnline ? "Online" : "Offline"}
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
          title={`Friends (${profile.friends.length})`}
          description={
            isOwnProfile ? "Players you have added to your party." : "Players in this person's party."
          }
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
            action={isOwnProfile ? <ButtonLink to="/friends" variant="secondary">Find friends</ButtonLink> : undefined}
          />
        ) : (
          <div className="mt-5 grid gap-3 sm:grid-cols-2">
            {profile.friends.map((friend) => (
              <Link
                key={friend.id}
                to={`/profile/${encodeURIComponent(friend.username)}`}
                className="flex items-center gap-3 rounded-xl border border-line bg-canvas-soft p-4 transition hover:border-brand-500/40 hover:bg-surface-raised"
              >
                <Avatar name={friend.displayName || friend.username} src={friend.avatarUrl} size="md" />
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
                <p className="text-xs text-ink-muted">JPG, PNG, or WebP up to 5 MB. Picture changes save immediately.</p>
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
            onChange={(event) => setEditUsername(event.target.value)}
            hint="Lowercase letters, numbers, and underscores only."
          />
          <Input
            id="edit-display-name"
            label="Display name"
            value={editDisplayName}
            onChange={(event) => setEditDisplayName(event.target.value)}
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
            onChange={(event) => setDeleteUsername(event.target.value)}
            placeholder="Enter your username"
          />

          {profile.hasPassword && (
            <Input
              id="delete-password"
              label="Password"
              type="password"
              value={deletePassword}
              onChange={(event) => setDeletePassword(event.target.value)}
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
