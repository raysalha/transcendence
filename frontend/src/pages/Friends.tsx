import { useCallback, useEffect, useState } from "react";
import { useAuth } from "../auth/AuthContext";
import { apiFetchAuth } from "../api/client";
import Alert from "../components/ui/Alert";
import Avatar from "../components/ui/Avatar";
import Badge from "../components/ui/Badge";
import Button, { ButtonLink } from "../components/ui/Button";
import { Card, CardHeader } from "../components/ui/Card";
import ConfirmDialog from "../components/ui/ConfirmDialog";
import Input from "../components/ui/Input";
import { PageContainer, PageHeader } from "../components/ui/Page";
import { EmptyState, LoadingState } from "../components/ui/States";

interface UserResult {
  id: string;
  username: string;
  displayName: string | null;
  avatarUrl: string | null;
}

interface FriendRequest {
  id: string;
  senderId: string;
  receiverId: string;
  status: "PENDING" | "ACCEPTED" | "DECLINED";
  sender?: UserResult;
  receiver?: UserResult;
}

export default function Friends() {
  const { accessToken } = useAuth();

  const [search, setSearch] = useState("");
  const [searchResults, setSearchResults] = useState<UserResult[]>([]);
  const [incoming, setIncoming] = useState<FriendRequest[]>([]);
  const [outgoing, setOutgoing] = useState<FriendRequest[]>([]);
  const [friends, setFriends] = useState<UserResult[]>([]);

  const [initialLoading, setInitialLoading] = useState(true);
  const [loading, setLoading] = useState(false);
  const [searching, setSearching] = useState(false);
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");

  const [removing, setRemoving] = useState<UserResult | null>(null);
  const [removingBusy, setRemovingBusy] = useState(false);

  const loadLists = useCallback(async () => {
    if (!accessToken) {
      setInitialLoading(false);
      return;
    }

    setLoading(true);
    setError("");

    try {
      const [incomingData, outgoingData, friendsData] = await Promise.all([
        apiFetchAuth<FriendRequest[]>("/friends/requests/incoming", accessToken),
        apiFetchAuth<FriendRequest[]>("/friends/requests/outgoing", accessToken),
        apiFetchAuth<UserResult[]>("/friends", accessToken),
      ]);

      setIncoming(incomingData);
      setOutgoing(outgoingData);
      setFriends(friendsData);
    } catch (err) {
      setError(err instanceof Error ? err.message : "Failed to load friends");
    } finally {
      setLoading(false);
      setInitialLoading(false);
    }
  }, [accessToken]);

  useEffect(() => {
    void loadLists();
  }, [loadLists]);

  async function searchUsers(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();

    if (!accessToken || search.trim().length < 2) {
      setError("Enter at least 2 characters to search.");
      return;
    }

    setSearching(true);
    setError("");
    setNotice("");
    setSearchResults([]);

    try {
      const results = await apiFetchAuth<UserResult[]>(
        `/users/search?username=${encodeURIComponent(search.trim())}`,
        accessToken,
      );

      setSearchResults(results);

      if (results.length === 0) {
        setNotice("No users found.");
      }
    } catch (err) {
      setError(err instanceof Error ? err.message : "Search failed");
    } finally {
      setSearching(false);
    }
  }

  async function sendRequest(userId: string) {
    if (!accessToken) return;

    setError("");
    setNotice("");

    try {
      await apiFetchAuth<FriendRequest>(`/friends/requests/${encodeURIComponent(userId)}`, accessToken, {
        method: "POST",
      });

      setNotice("Friend request sent.");
      await loadLists();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Failed to send friend request");
    }
  }

  async function respondToRequest(requestId: string, action: "accept" | "decline") {
    if (!accessToken) return;

    setError("");
    setNotice("");

    try {
      await apiFetchAuth<FriendRequest>(
        `/friends/requests/${encodeURIComponent(requestId)}/${action}`,
        accessToken,
        { method: "PATCH" },
      );

      setNotice(action === "accept" ? "Friend request accepted." : "Friend request declined.");

      await loadLists();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Failed to respond to request");
    }
  }

  async function confirmRemoveFriend() {
    if (!accessToken || !removing) return;

    setRemovingBusy(true);
    setError("");
    setNotice("");

    try {
      await apiFetchAuth<null>(`/friends/${encodeURIComponent(removing.id)}`, accessToken, {
        method: "DELETE",
      });

      setNotice(`${removing.displayName || removing.username} was removed from your friends.`);
      setRemoving(null);
      await loadLists();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Failed to remove friend");
      setRemoving(null);
    } finally {
      setRemovingBusy(false);
    }
  }

  function getRelationshipStatus(userId: string) {
    if (friends.some((friend) => friend.id === userId)) {
      return "Friends";
    }

    if (outgoing.some((request) => request.receiverId === userId)) {
      return "Request sent";
    }

    if (incoming.some((request) => request.senderId === userId)) {
      return "Request received";
    }

    return null;
  }

  if (!accessToken) {
    return (
      <PageContainer>
        <EmptyState
          icon="🔒"
          title="Sign in to manage your friends"
          description="Your friends list, requests, and search results live here once you are signed in."
          action={<ButtonLink to="/login">Sign in</ButtonLink>}
        />
      </PageContainer>
    );
  }

  return (
    <PageContainer>
      <PageHeader
        eyebrow="Social"
        title="Friends"
        description="Find people, manage requests, and keep your party list ready."
      />

      <div className="mb-5 space-y-3">
        {error && <Alert variant="danger">{error}</Alert>}
        {notice && <Alert variant="success">{notice}</Alert>}
      </div>

      {initialLoading ? (
        <Card>
          <LoadingState label="Loading your friends..." />
        </Card>
      ) : (
        <div className="grid gap-6 lg:grid-cols-[1.35fr_1fr] lg:items-start">
          <div className="space-y-6">
            <Card>
              <CardHeader
                title="Find players"
                description="Search by username and send a friend request."
              />

              <form onSubmit={searchUsers} className="mt-5 flex flex-col gap-3 sm:flex-row">
                <Input
                  id="friend-search"
                  value={search}
                  onChange={(event) => setSearch(event.target.value)}
                  placeholder="Search by username"
                  aria-label="Search by username"
                />

                <Button
                  type="submit"
                  loading={searching}
                  disabled={searching || search.trim().length < 2}
                  className="sm:self-stretch"
                >
                  {searching ? "Searching..." : "Search"}
                </Button>
              </form>

              {searchResults.length > 0 && (
                <div className="mt-5 space-y-3">
                  {searchResults.map((result) => {
                    const status = getRelationshipStatus(result.id);

                    return (
                      <div
                        key={result.id}
                        className="flex flex-col gap-3 rounded-xl border border-line bg-canvas-soft p-4 sm:flex-row sm:items-center sm:justify-between"
                      >
                        <div className="flex min-w-0 items-center gap-3">
                          <Avatar name={result.displayName || result.username} src={result.avatarUrl} size="md" />
                          <div className="min-w-0">
                            <p className="truncate font-medium text-ink">
                              {result.displayName || result.username}
                            </p>
                            <p className="truncate text-sm text-ink-muted">@{result.username}</p>
                          </div>
                        </div>

                        {status === "Friends" ? (
                          <Badge variant="success" dot>
                            Friends
                          </Badge>
                        ) : status === "Request sent" ? (
                          <Badge variant="warning" dot>
                            Request sent
                          </Badge>
                        ) : status === "Request received" ? (
                          <Button
                            variant="success"
                            size="sm"
                            onClick={() => {
                              const request = incoming.find((item) => item.senderId === result.id);

                              if (request) {
                                void respondToRequest(request.id, "accept");
                              }
                            }}
                          >
                            Accept request
                          </Button>
                        ) : (
                          <Button size="sm" onClick={() => void sendRequest(result.id)}>
                            Add friend
                          </Button>
                        )}
                      </div>
                    );
                  })}
                </div>
              )}
            </Card>

            <Card>
              <CardHeader
                title="Incoming requests"
                description="Players who want to join your party."
                action={<Badge variant={incoming.length > 0 ? "gold" : "neutral"}>{incoming.length}</Badge>}
              />

              {incoming.length === 0 ? (
                <EmptyState
                  className="mt-5 py-8"
                  icon="✦"
                  title="No pending requests"
                  description="Friend requests you receive will appear here."
                />
              ) : (
                <div className="mt-5 space-y-3">
                  {incoming.map((request) => (
                    <div
                      key={request.id}
                      className="flex flex-col gap-3 rounded-xl border border-line bg-canvas-soft p-4 sm:flex-row sm:items-center sm:justify-between"
                    >
                      <div className="flex min-w-0 items-center gap-3">
                        <Avatar
                          name={request.sender?.displayName || request.sender?.username || "?"}
                          src={request.sender?.avatarUrl}
                          size="md"
                        />
                        <div className="min-w-0">
                          <p className="truncate font-medium text-ink">
                            {request.sender?.displayName || request.sender?.username || request.senderId}
                          </p>
                          {request.sender?.username && (
                            <p className="truncate text-sm text-ink-muted">@{request.sender.username}</p>
                          )}
                        </div>
                      </div>

                      <div className="flex gap-2">
                        <Button variant="success" size="sm" onClick={() => void respondToRequest(request.id, "accept")}>
                          Accept
                        </Button>
                        <Button
                          variant="secondary"
                          size="sm"
                          onClick={() => void respondToRequest(request.id, "decline")}
                        >
                          Decline
                        </Button>
                      </div>
                    </div>
                  ))}
                </div>
              )}
            </Card>

            <Card>
              <CardHeader
                title="Sent requests"
                description="Requests waiting for a response."
                action={<Badge variant={outgoing.length > 0 ? "warning" : "neutral"}>{outgoing.length}</Badge>}
              />

              {outgoing.length === 0 ? (
                <p className="mt-5 text-sm text-ink-muted">No pending outgoing requests.</p>
              ) : (
                <div className="mt-5 space-y-3">
                  {outgoing.map((request) => (
                    <div
                      key={request.id}
                      className="flex items-center gap-3 rounded-xl border border-line bg-canvas-soft p-4"
                    >
                      <Avatar
                        name={request.receiver?.displayName || request.receiver?.username || "?"}
                        src={request.receiver?.avatarUrl}
                        size="md"
                      />
                      <div className="min-w-0 flex-1">
                        <p className="truncate font-medium text-ink">
                          {request.receiver?.displayName || request.receiver?.username || request.receiverId}
                        </p>
                        {request.receiver?.username && (
                          <p className="truncate text-sm text-ink-muted">@{request.receiver.username}</p>
                        )}
                      </div>
                      <Badge variant="warning">Pending</Badge>
                    </div>
                  ))}
                </div>
              )}
            </Card>
          </div>

          <div className="space-y-6">
            <Card>
              <CardHeader
                title="My friends"
                description="Your current party roster."
                action={
                  <Button variant="secondary" size="sm" onClick={() => void loadLists()} loading={loading}>
                    {loading ? "Refreshing..." : "Refresh"}
                  </Button>
                }
              />

              {friends.length === 0 ? (
                <EmptyState
                  className="mt-5 py-8"
                  icon="♥"
                  title="No friends yet"
                  description="Search for a player above and send your first request."
                />
              ) : (
                <div className="mt-5 space-y-3">
                  {friends.map((friend) => (
                    <div
                      key={friend.id}
                      className="rounded-xl border border-line bg-canvas-soft p-4"
                    >
                      <div className="flex items-center gap-3">
                        <Avatar name={friend.displayName || friend.username} src={friend.avatarUrl} size="md" />

                        <div className="min-w-0 flex-1">
                          <p className="truncate font-medium text-ink">
                            {friend.displayName || friend.username}
                          </p>
                          <p className="truncate text-sm text-ink-muted">@{friend.username}</p>
                        </div>
                      </div>

                      <div className="mt-3 flex flex-wrap gap-2">
                        <ButtonLink
                          to={`/chat?username=${encodeURIComponent(friend.username)}`}
                          variant="secondary"
                          size="sm"
                        >
                          Message
                        </ButtonLink>
                        <Button
                          variant="danger"
                          size="sm"
                          onClick={() => setRemoving(friend)}
                        >
                          Remove
                        </Button>
                      </div>
                    </div>
                  ))}
                </div>
              )}
            </Card>
          </div>
        </div>
      )}

      <ConfirmDialog
        open={Boolean(removing)}
        title="Remove friend?"
        description={`Remove ${removing?.displayName || removing?.username || "this player"} from your friends list? You can always send a new request later.`}
        confirmLabel="Remove friend"
        loading={removingBusy}
        onConfirm={() => void confirmRemoveFriend()}
        onClose={() => {
          if (!removingBusy) setRemoving(null);
        }}
      />
    </PageContainer>
  );
}
