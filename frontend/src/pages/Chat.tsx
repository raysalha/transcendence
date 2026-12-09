import { useCallback, useEffect, useRef, useState } from "react";
import { Link, useSearchParams } from "react-router-dom";
import { useAuth } from "../auth/AuthContext";
import { getMessages, type Message } from "../api/messages";
import { getFriends, getUserByUsername, type PublicUser } from "../api/users";
import { cn } from "../lib/cn";
import { profilePath } from "../lib/routes";
import { useRealtime } from "../realtime/RealtimeProvider";
import { useSocketEvent, useSocketReconnect } from "../realtime/useSocketEvent";
import type {
  FriendRemovedEvent,
  FriendRequestEvent,
  ProfileUpdatedEvent,
  UserDeletedEvent,
} from "../realtime/types";
import Alert from "../components/ui/Alert";
import Avatar from "../components/ui/Avatar";
import Button from "../components/ui/Button";
import Input from "../components/ui/Input";
import LinkifiedText from "../components/ui/LinkifiedText";
import { PageContainer, PageHeader } from "../components/ui/Page";
import { EmptyState, LoadingState } from "../components/ui/States";
import Spinner from "../components/ui/Spinner";
import SignInPrompt from "../components/SignInPrompt";

export default function Chat() {
  const { accessToken, getAccessToken, user, socket } = useAuth();
  const { isOnline, setActiveConversation, unreadByUser } = useRealtime();
  const [searchParams] = useSearchParams();
  const profileUsername = searchParams.get("username");

  const [friends, setFriends] = useState<PublicUser[]>([]);
  const [friendsLoading, setFriendsLoading] = useState(true);
  const [friendsError, setFriendsError] = useState("");

  const [otherUser, setOtherUser] = useState<PublicUser | null>(null);
  const [messages, setMessages] = useState<Message[]>([]);
  const [messageText, setMessageText] = useState("");
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");

  const otherUserIdRef = useRef<string | null>(null);
  const friendsRequestRef = useRef(0);
  const chatRequestRef = useRef(0);

  const loadFriends = useCallback(async () => {
    const requestId = ++friendsRequestRef.current;
    const token = getAccessToken();
    if (!token) {
      setFriendsLoading(false);
      return;
    }

    try {
      const data = await getFriends(token);
      if (requestId !== friendsRequestRef.current) return;
      setFriends(data);
      setFriendsError("");
    } catch (err) {
      if (requestId !== friendsRequestRef.current) return;
      setFriendsError(err instanceof Error ? err.message : "Failed to load friends");
    } finally {
      if (requestId === friendsRequestRef.current) setFriendsLoading(false);
    }
  }, [getAccessToken]);

  useEffect(() => {
    void loadFriends();
  }, [loadFriends]);

  // Listen for messages using the shared app-wide socket.
  useEffect(() => {
    if (!socket) return;

    function handleNewMessage(message: Message) {
      const conversationUserId = otherUserIdRef.current;

      // Only append messages that belong to the open conversation.
      if (
        conversationUserId &&
        (message.senderId === conversationUserId || message.receiverId === conversationUserId)
      ) {
        setMessages((previous) => {
          // Avoid adding the same message twice.
          if (previous.some((item) => item.id === message.id)) {
            return previous;
          }

          return [...previous, message];
        });
      }
    }

    socket.on("new_message", handleNewMessage);

    return () => {
      socket.off("new_message", handleNewMessage);
    };
  }, [socket]);

  // Load the conversation selected from a friend's profile.
  const loadChat = useCallback(async () => {
    const requestId = ++chatRequestRef.current;
    const token = getAccessToken();
    if (!token || !profileUsername) {
      setLoading(false);
      setActiveConversation(null);
      return;
    }

    setLoading(true);
    setError("");
    setMessages([]);
    setOtherUser(null);
    otherUserIdRef.current = null;
    setActiveConversation(null);

    try {
      const selectedUser = await getUserByUsername(profileUsername, token);
      if (requestId !== chatRequestRef.current) return;

      // Prevent accidentally opening a conversation with yourself.
      if (selectedUser.id === user?.id) {
        throw new Error("You cannot chat with yourself.");
      }

      otherUserIdRef.current = selectedUser.id;
      setOtherUser(selectedUser);
      setActiveConversation(selectedUser.id);

      const history = await getMessages(selectedUser.id, token);
      if (requestId !== chatRequestRef.current) return;

      // Keep any messages that arrived over the socket while history was
      // loading instead of letting the fetch overwrite them.
      setMessages((current) => {
        if (current.length === 0) return history;

        const merged = new Map(history.map((message) => [message.id, message]));
        for (const message of current) merged.set(message.id, message);

        return [...merged.values()].sort(
          (a, b) => new Date(a.createdAt).getTime() - new Date(b.createdAt).getTime(),
        );
      });
    } catch (err) {
      if (requestId !== chatRequestRef.current) return;

      otherUserIdRef.current = null;
      setOtherUser(null);
      setActiveConversation(null);
      setError(err instanceof Error ? err.message : "Failed to load conversation");
    } finally {
      if (requestId === chatRequestRef.current) setLoading(false);
    }
  }, [getAccessToken, profileUsername, user?.id, setActiveConversation]);

  useEffect(() => {
    void loadChat();
  }, [loadChat]);

  // Mark the conversation inactive when leaving the page.
  useEffect(() => {
    return () => {
      setActiveConversation(null);
    };
  }, [setActiveConversation]);

  // Friends and conversations stay current across tabs.
  useSocketEvent<FriendRequestEvent>("friend_request:updated", ({ request }) => {
    if (request.status === "ACCEPTED") {
      void loadFriends();
    }
  });

  useSocketEvent<FriendRemovedEvent>("friend:removed", ({ userId, otherUserId }) => {
    void loadFriends();

    const removedId = otherUserId === user?.id ? userId : otherUserId;

    if (removedId === otherUserIdRef.current) {
      otherUserIdRef.current = null;
      setOtherUser(null);
      setMessages([]);
      setActiveConversation(null);
      setError("You are no longer friends with this player.");
    }
  });

  useSocketEvent<ProfileUpdatedEvent>("profile:updated", ({ user: updated }) => {
    setFriends((current) =>
      current.map((friend) => (friend.id === updated.id ? { ...friend, ...updated } : friend)),
    );
    setOtherUser((current) => (current && current.id === updated.id ? { ...current, ...updated } : current));
  });

  useSocketEvent<UserDeletedEvent>("user:deleted", ({ userId }) => {
    setFriends((current) => current.filter((friend) => friend.id !== userId));

    if (userId === otherUserIdRef.current) {
      otherUserIdRef.current = null;
      setOtherUser(null);
      setMessages([]);
      setActiveConversation(null);
      setError("This player deleted their account.");
    }
  });

  useSocketReconnect(() => {
    void loadFriends();
    void loadChat();
  });

  // Send a message using the shared socket.
  function sendMessage() {
    if (!socket || !otherUser || !messageText.trim() || !socket.connected) {
      return;
    }

    socket.emit("send_message", {
      receiverId: otherUser.id,
      content: messageText.trim(),
    });

    setMessageText("");
  }

  if (!accessToken) {
    return (
      <SignInPrompt
        icon="✉"
        title="Sign in to use messages"
        description="Chat with your friends and plan your next match in real time."
      />
    );
  }

  return (
    <PageContainer>
      <PageHeader
        eyebrow="Social"
        title="Messages"
        description="Chat with friends in real time and set up your next party."
      />

      <div className="grid overflow-hidden rounded-2xl border border-line bg-surface shadow-2xl shadow-black/20 md:h-[68vh] md:min-h-[34rem] md:grid-cols-[19rem_1fr]">
        <aside className="flex max-h-72 flex-col border-b border-line md:max-h-none md:border-b-0 md:border-r">
          <div className="flex items-center justify-between gap-2 border-b border-line px-5 py-4">
            <div>
              <h2 className="font-semibold text-ink">Friends</h2>
              <p className="text-xs text-ink-muted">{friends.length} in your party</p>
            </div>
          </div>

          <div className="flex-1 space-y-1 overflow-y-auto p-3">
            {friendsLoading ? (
              <div className="flex items-center justify-center py-8 text-ink-muted">
                <Spinner className="text-brand-400" />
              </div>
            ) : friendsError ? (
              <p className="px-2 py-4 text-sm text-red-300">{friendsError}</p>
            ) : friends.length === 0 ? (
              <div className="px-2 py-5 text-sm text-ink-muted">
                <p>No friends yet.</p>
                <Link to="/friends" className="mt-2 inline-block font-medium text-brand-300 hover:text-brand-200">
                  Find players →
                </Link>
              </div>
            ) : (
              friends.map((friend) => {
                const selected = profileUsername === friend.username;
                const chatPath = `/chat?username=${encodeURIComponent(friend.username)}`;
                const unread = unreadByUser[friend.id] ?? 0;

                return (
                  <div
                    key={friend.id}
                    className={cn(
                      "flex items-center gap-2 rounded-xl px-3 py-2.5 transition",
                      selected ? "bg-brand-500/15 text-ink" : "text-ink-soft hover:bg-white/5 hover:text-ink",
                    )}
                  >
                    <Link
                      to={chatPath}
                      aria-label={`Message ${friend.displayName || friend.username}`}
                      className="flex min-w-0 flex-1 items-center gap-3"
                    >
                      <span className="relative shrink-0">
                        <Avatar name={friend.displayName || friend.username} src={friend.avatarUrl} size="sm" />
                        <span
                          title={isOnline(friend.id) ? "Online" : "Offline"}
                          className={cn(
                            "absolute -bottom-0.5 -right-0.5 h-2.5 w-2.5 rounded-full border-2 border-surface",
                            isOnline(friend.id) ? "bg-emerald-400" : "bg-ink-faint/60",
                          )}
                        />
                      </span>
                      <div className="flex min-w-0 flex-1 items-center justify-between gap-2">
                        <div className="min-w-0">
                          <p className="truncate text-sm font-medium">{friend.displayName || friend.username}</p>
                          <p className="truncate text-xs text-ink-faint">@{friend.username}</p>
                        </div>
                        {unread > 0 && (
                          <span className="shrink-0 rounded-full bg-brand-500/25 px-2 py-0.5 text-[10px] font-bold leading-none text-brand-100">
                            {unread > 99 ? "99+" : unread}
                          </span>
                        )}
                      </div>
                    </Link>
                  </div>
                );
              })
            )}
          </div>
        </aside>

        <section className="flex h-[55vh] min-h-[24rem] flex-col md:h-auto md:min-h-0">
          <header className="flex items-center gap-3 border-b border-line px-5 py-4">
            {otherUser ? (
              <Link
                to={profilePath(otherUser.username)}
                className="flex min-w-0 items-center gap-3 rounded-lg transition hover:opacity-80"
              >
                <span className="relative shrink-0">
                  <Avatar name={otherUser.displayName || otherUser.username} src={otherUser.avatarUrl} size="sm" />
                  <span
                    title={isOnline(otherUser.id) ? "Online" : "Offline"}
                    className={cn(
                      "absolute -bottom-0.5 -right-0.5 h-2.5 w-2.5 rounded-full border-2 border-surface",
                      isOnline(otherUser.id) ? "bg-emerald-400" : "bg-ink-faint/60",
                    )}
                  />
                </span>
                <div className="min-w-0">
                  <h2 className="truncate font-semibold text-ink">{otherUser.displayName || otherUser.username}</h2>
                  <p className="truncate text-xs text-ink-muted">
                    @{otherUser.username} · {isOnline(otherUser.id) ? "Online" : "Offline"}
                  </p>
                </div>
              </Link>
            ) : (
              <h2 className="font-semibold text-ink">Conversation</h2>
            )}
          </header>

          <div className="flex-1 space-y-3 overflow-y-auto bg-canvas/30 p-5">
            {loading ? (
              <LoadingState label="Loading conversation..." className="py-10" />
            ) : error ? (
              <Alert variant="danger">{error}</Alert>
            ) : !profileUsername ? (
              <EmptyState
                icon="✦"
                title="Pick a friend to start chatting"
                description="Choose someone from the list and say hello."
                className="border-line"
              />
            ) : messages.length === 0 ? (
              <EmptyState
                icon="✉"
                title="No messages yet"
                description="Say hello and start planning your next party."
                className="border-line"
              />
            ) : (
              messages.map((message) => {
                const isMine = message.senderId === user?.id;
                const senderName = isMine
                  ? user?.displayName || user?.username || "You"
                  : otherUser?.displayName || otherUser?.username || "?";
                const senderAvatar = isMine ? user?.avatarUrl : otherUser?.avatarUrl;
                const profileLink = profilePath(isMine ? user?.username : otherUser?.username);

                return (
                  <div
                    key={message.id}
                    className={cn("flex items-end gap-2", isMine ? "justify-end" : "justify-start")}
                  >
                    {!isMine && (
                      <Link to={profileLink} aria-label={`View ${senderName}'s profile`} className="shrink-0">
                        <Avatar name={senderName} src={senderAvatar} size="sm" />
                      </Link>
                    )}

                    <div
                      className={cn(
                        "max-w-[78%] rounded-2xl px-4 py-2.5 text-sm shadow-lg shadow-black/10",
                        isMine
                          ? "rounded-br-md bg-brand-500 text-white"
                          : "rounded-bl-md border border-line bg-surface-raised text-ink",
                      )}
                    >
                      <p className="whitespace-pre-wrap break-words">
                        <LinkifiedText
                          text={message.content}
                          className={isMine ? "text-white" : "text-brand-300 hover:text-brand-200"}
                        />
                      </p>
                      <p className={cn("mt-1 text-[11px]", isMine ? "text-white/60" : "text-ink-faint")}>
                        {new Date(message.createdAt).toLocaleTimeString()}
                      </p>
                    </div>

                    {isMine && (
                      <Link to={profileLink} aria-label="View your profile" className="shrink-0">
                        <Avatar name={senderName} src={senderAvatar} size="sm" />
                      </Link>
                    )}
                  </div>
                );
              })
            )}
          </div>

          <footer className="border-t border-line p-4">
            <form
              className="flex items-end gap-2"
              onSubmit={(event) => {
                event.preventDefault();
                sendMessage();
              }}
            >
              <Input
                id="message"
                value={messageText}
                onChange={(event) => setMessageText(event.target.value)}
                placeholder="Type a message..."
                aria-label="Message"
                autoComplete="off"
                disabled={!otherUser || loading || !socket?.connected}
              />

              <Button type="submit" disabled={!otherUser || !messageText.trim() || loading || !socket?.connected}>
                Send
              </Button>
            </form>
          </footer>
        </section>
      </div>
    </PageContainer>
  );
}
