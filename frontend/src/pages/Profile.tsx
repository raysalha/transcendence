import { useCallback, useEffect, useState } from "react";
import { Link, useNavigate, useParams } from "react-router-dom";
import { useAuth } from "../auth/AuthContext";
import { deleteMyAccount, updateMyProfile } from "../api/users";
import { logout as apiLogout } from "../api/auth";

const API_URL = import.meta.env.VITE_BACKEND_URL;

interface ProfileUser {
  id: string;
  username: string;
  displayName: string | null;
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

async function apiRequest<T>(path: string, token: string, options: RequestInit = {}): Promise<T> {
  const response = await fetch(`${API_URL}${path}`, {
    ...options,
    headers: {
      Authorization: `Bearer ${token}`,
      "Content-Type": "application/json",
      ...options.headers,
    },
  });

  if (response.status === 204) {
    return null as T;
  }

  const data = await response.json().catch(() => null);

  if (!response.ok) {
    throw new Error(data?.error ?? "Request failed");
  }

  return data as T;
}

function Avatar({ username, size = "large" }: { username: string; size?: "small" | "large" }) {
  const dimensions = size === "large" ? "h-24 w-24 text-4xl" : "h-12 w-12 text-xl";

  return (
    <div
      className={`${dimensions} flex shrink-0 items-center justify-center rounded-full bg-blue-600 font-bold text-white`}
    >
      {username.charAt(0).toUpperCase()}
    </div>
  );
}

export default function Profile() {
  const { username } = useParams<{ username: string }>();
  const navigate = useNavigate();
  const { accessToken, loading: authLoading, logout } = useAuth();

  const [profile, setProfile] = useState<ProfileData | null>(null);
  const [loading, setLoading] = useState(true);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");

  const [editingProfile, setEditingProfile] = useState(false);
  const [editUsername, setEditUsername] = useState("");
  const [editDisplayName, setEditDisplayName] = useState("");
  const [editSaving, setEditSaving] = useState(false);

  const [showDeleteModal, setShowDeleteModal] = useState(false);
  const [deleteUsername, setDeleteUsername] = useState("");
  const [deletePassword, setDeletePassword] = useState("");
  const [deleteSaving, setDeleteSaving] = useState(false);

  const loadProfile = useCallback(async () => {
    if (!accessToken) return;

    setLoading(true);
    setError("");

    try {
      const path = username ? `/users/${encodeURIComponent(username)}/profile` : "/users/me/profile";

      const data = await apiRequest<ProfileData>(path, accessToken);

      setProfile(data);
    } catch (err) {
      setProfile(null);
      setError(err instanceof Error ? err.message : "Failed to load profile");
    } finally {
      setLoading(false);
    }
  }, [accessToken, username]);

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
      await apiRequest(`/friends/requests/${encodeURIComponent(profile.id)}`, accessToken, { method: "POST" });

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

    const name = profile.displayName || profile.username;

    if (!window.confirm(`Remove ${name} from your friends?`)) {
      return;
    }

    setBusy(true);
    setError("");
    setNotice("");

    try {
      await apiRequest(`/friends/${encodeURIComponent(profile.id)}`, accessToken, { method: "DELETE" });

      setNotice(`${name} was removed from your friends.`);
      await loadProfile();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Failed to remove friend");
    } finally {
      setBusy(false);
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
    return <main className="min-h-screen bg-slate-950 p-8 text-white">Loading profile...</main>;
  }

  if (!accessToken) {
    return (
      <main className="min-h-screen bg-slate-950 p-8 text-white">
        Please{" "}
        <Link className="text-blue-400" to="/login">
          log in
        </Link>{" "}
        to view profiles.
      </main>
    );
  }

  if (!profile) {
    return (
      <main className="min-h-screen bg-slate-950 p-8 text-white">
        <p className="text-red-400">{error || "Profile not found."}</p>
        <button onClick={() => navigate(-1)} className="mt-4 rounded-lg bg-slate-800 px-4 py-2">
          Go back
        </button>
      </main>
    );
  }

  const isOwnProfile = profile.relationship.isOwnProfile;

  return (
    <main className="min-h-screen bg-slate-950 p-6 text-white sm:p-8">
      <div className="mx-auto max-w-4xl space-y-6">
        <button onClick={() => navigate(-1)} className="text-sm text-slate-400 hover:text-white">
          ← Go back
        </button>

        {error && <div className="rounded-lg border border-red-800 bg-red-950/40 p-3 text-red-300">{error}</div>}

        {notice && (
          <div className="rounded-lg border border-emerald-800 bg-emerald-950/40 p-3 text-emerald-300">{notice}</div>
        )}

        <section className="rounded-2xl border border-slate-800 bg-slate-900 p-6 sm:p-8">
          <div className="flex flex-col items-start gap-5 sm:flex-row sm:items-center">
            <Avatar username={profile.username} />

            <div className="min-w-0 flex-1">
              <h1 className="text-2xl font-bold">{profile.displayName || profile.username}</h1>
              <p className="mt-1 text-slate-400">@{profile.username}</p>

              <div className="mt-2 flex items-center gap-2">
                <span className={`h-2.5 w-2.5 rounded-full ${profile.isOnline ? "bg-green-500" : "bg-slate-500"}`} />
                <span className={`text-sm ${profile.isOnline ? "text-green-400" : "text-slate-400"}`}>
                  {profile.isOnline ? "Online" : "Offline"}
                </span>
              </div>

              {isOwnProfile && (
                <div className="mt-3 flex flex-wrap gap-2">
                  <p className="mb-2 w-full text-sm text-blue-400">Your profile</p>
                  <button
                    type="button"
                    onClick={() => navigate("/friends")}
                    className="rounded-lg bg-blue-600 px-4 py-2 font-medium hover:bg-blue-500"
                  >
                    Manage Friends
                  </button>
                  <button
                    type="button"
                    onClick={() => {
                      setEditingProfile(true);
                      setError("");
                      setNotice("");
                    }}
                    className="rounded-lg bg-slate-700 px-4 py-2 font-medium hover:bg-slate-600"
                  >
                    Edit Profile
                  </button>
                </div>
              )}
            </div>

            {!isOwnProfile && (
              <div className="flex flex-wrap gap-2">
                {profile.relationship.areFriends ? (
                  <>
                    <button
                      onClick={() => navigate(`/chat?username=${encodeURIComponent(profile.username)}`)}
                      className="rounded-lg bg-blue-600 px-4 py-2 font-medium hover:bg-blue-500"
                    >
                      Message
                    </button>
                    <button
                      disabled={busy}
                      onClick={() => void removeFriend()}
                      className="rounded-lg bg-red-900/60 px-4 py-2 font-medium text-red-300 hover:bg-red-800 disabled:opacity-50"
                    >
                      Remove friend
                    </button>
                  </>
                ) : profile.relationship.outgoingRequestPending ? (
                  <span className="rounded-lg bg-slate-800 px-4 py-2 text-slate-300">Request sent</span>
                ) : profile.relationship.incomingRequestPending ? (
                  <Link to="/friends" className="rounded-lg bg-emerald-600 px-4 py-2 font-medium hover:bg-emerald-500">
                    Respond to request
                  </Link>
                ) : (
                  <button
                    disabled={busy}
                    onClick={() => void addFriend()}
                    className="rounded-lg bg-blue-600 px-4 py-2 font-medium hover:bg-blue-500 disabled:opacity-50"
                  >
                    {busy ? "Please wait..." : "Add friend"}
                  </button>
                )}
              </div>
            )}
          </div>
        </section>

        <section className="rounded-2xl border border-slate-800 bg-slate-900 p-6">
          <h2 className="mb-4 text-xl font-semibold">Friends ({profile.friends.length})</h2>

          {profile.friends.length === 0 ? (
            <p className="text-slate-400">
              {isOwnProfile ? "You don't have any friends yet." : "This user doesn't have any friends yet."}
            </p>
          ) : (
            <div className="grid gap-3 sm:grid-cols-2">
              {profile.friends.map((friend) => (
                <Link
                  key={friend.id}
                  to={`/profile/${encodeURIComponent(friend.username)}`}
                  className="flex items-center gap-3 rounded-xl border border-slate-800 p-4 hover:bg-slate-800"
                >
                  <Avatar username={friend.username} size="small" />
                  <div className="min-w-0">
                    <p className="truncate font-medium">{friend.displayName || friend.username}</p>
                    <p className="truncate text-sm text-slate-400">@{friend.username}</p>

                    <div className="mt-1 flex items-center gap-2">
                      <span className={`h-2 w-2 rounded-full ${friend.isOnline ? "bg-green-500" : "bg-slate-500"}`} />
                      <span className={`text-xs ${friend.isOnline ? "text-green-400" : "text-slate-400"}`}>
                        {friend.isOnline ? "Online" : "Offline"}
                      </span>
                    </div>
                  </div>
                </Link>
              ))}
            </div>
          )}
        </section>

        {isOwnProfile && editingProfile && (
          <section className="rounded-2xl border border-slate-800 bg-slate-900 p-6">
            <h2 className="mb-4 text-xl font-semibold">Edit Profile</h2>
            <div className="space-y-4">
              <div>
                <label className="mb-1 block text-sm text-slate-400">Username</label>
                <input
                  value={editUsername}
                  onChange={(e) => setEditUsername(e.target.value)}
                  className="w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2 text-white"
                />
              </div>
              <div>
                <label className="mb-1 block text-sm text-slate-400">Display Name</label>
                <input
                  value={editDisplayName}
                  onChange={(e) => setEditDisplayName(e.target.value)}
                  className="w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2 text-white"
                  placeholder="Optional"
                />
              </div>
              <div className="flex flex-wrap gap-2">
                <button
                  disabled={editSaving}
                  onClick={() => void saveProfile()}
                  className="rounded-lg bg-blue-600 px-4 py-2 font-medium hover:bg-blue-500 disabled:opacity-50"
                >
                  {editSaving ? "Saving..." : "Save"}
                </button>
                <button
                  disabled={editSaving}
                  onClick={() => {
                    setEditingProfile(false);
                    setEditUsername(profile.username);
                    setEditDisplayName(profile.displayName ?? "");
                    setError("");
                  }}
                  className="rounded-lg bg-slate-700 px-4 py-2 font-medium hover:bg-slate-600 disabled:opacity-50"
                >
                  Cancel
                </button>
              </div>
            </div>
          </section>
        )}

        {isOwnProfile && (
          <section className="rounded-2xl border border-red-900/60 bg-red-950/20 p-6">
            <h2 className="mb-2 text-xl font-semibold text-red-400">Danger Zone</h2>
            <p className="mb-4 text-sm text-red-300/80">
              Deleting your account is permanent. Your profile, friends, messages, and sessions will be removed.
            </p>
            <button
              onClick={() => {
                setShowDeleteModal(true);
                setDeleteUsername("");
                setDeletePassword("");
                setError("");
                setNotice("");
              }}
              className="rounded-lg bg-red-900/70 px-4 py-2 font-medium text-red-200 hover:bg-red-800"
            >
              Delete Account
            </button>
          </section>
        )}
      </div>

      {showDeleteModal && profile && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4">
          <div className="w-full max-w-md rounded-2xl border border-red-900/70 bg-slate-950 p-6 shadow-2xl">
            <h3 className="mb-2 text-xl font-semibold text-red-400">Delete Account</h3>
            <p className="mb-4 text-sm text-slate-300">
              This action cannot be undone. Type your username{" "}
              <span className="font-semibold text-white">@{profile.username}</span> to confirm.
            </p>
            <div className="space-y-3">
              <input
                value={deleteUsername}
                onChange={(e) => setDeleteUsername(e.target.value)}
                placeholder="Enter your username"
                className="w-full rounded-lg border border-slate-700 bg-slate-900 px-3 py-2 text-white"
              />
              {profile.hasPassword && (
                <input
                  type="password"
                  value={deletePassword}
                  onChange={(e) => setDeletePassword(e.target.value)}
                  placeholder="Enter your password"
                  className="w-full rounded-lg border border-slate-700 bg-slate-900 px-3 py-2 text-white"
                />
              )}
              <div className="flex flex-wrap gap-2">
                <button
                  disabled={deleteSaving}
                  onClick={() => void deleteAccount()}
                  className="rounded-lg bg-red-700 px-4 py-2 font-medium text-white hover:bg-red-600 disabled:opacity-50"
                >
                  {deleteSaving ? "Deleting..." : "Confirm Delete"}
                </button>
                <button
                  disabled={deleteSaving}
                  onClick={() => setShowDeleteModal(false)}
                  className="rounded-lg bg-slate-700 px-4 py-2 font-medium hover:bg-slate-600 disabled:opacity-50"
                >
                  Cancel
                </button>
              </div>
            </div>
          </div>
        </div>
      )}
    </main>
  );
}

