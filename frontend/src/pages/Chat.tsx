import { useCallback, useEffect, useRef, useState } from "react";
import { Link, useSearchParams } from "react-router-dom";
import { useAuth } from "../auth/AuthContext";
import { apiFetchAuth } from "../api/client";
import { cn } from "../lib/cn";
import Alert from "../components/ui/Alert";
import Avatar from "../components/ui/Avatar";
import Button, { ButtonLink } from "../components/ui/Button";
import Input from "../components/ui/Input";
import { PageContainer, PageHeader } from "../components/ui/Page";
import { EmptyState, LoadingState } from "../components/ui/States";
import Spinner from "../components/ui/Spinner";

interface Message {
  id: number;
  content: string;
  senderId: string;
  receiverId: string;
  createdAt: string;
}

interface UserResult {
  id: string;
  username: string;
  displayName: string | null;
  avatarUrl: string | null;
}

export default function Chat() {
  const { accessToken, user, socket } = useAuth();
  const [searchParams] = useSearchParams();
  const profileUsername = searchParams.get("username");

  const [friends, setFriends] = useState<UserResult[]>([]);
  const [friendsLoading, setFriendsLoading] = useState(true);
  const [friendsError, setFriendsError] = useState("");

  const [otherUser, setOtherUser] = useState<UserResult | null>(null);
  const [messages, setMessages] = useState<Message[]>([]);
  const [messageText, setMessageText] = useState("");
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");

  const otherUserIdRef = useRef<string | null>(null);

  useEffect(() => {
    if (!accessToken) {
      setFriendsLoading(false);
      return;
    }

    let active = true;

    apiFetchAuth<UserResult[]>("/friends", accessToken)
      .then((data) => {
        if (active) setFriends(data);
      })
      .catch((err) => {
        if (active) setFriendsError(err instanceof Error ? err.message : "Failed to load friends");
      })
      .finally(() => {
        if (active) setFriendsLoading(false);
      });

    return () => {
      active = false;
    };
  }, [accessToken]);

  // Listen for messages using the shared app-wide socket.
  useEffect(() => {
    if (!socket) return;

    function handleNewMessage(message: Message) {
      const conversationUserId = otherUserIdRef.current;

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
    if (!accessToken || !profileUsername) {
      setLoading(false);
      return;
    }

    setLoading(true);
    setError("");
    setMessages([]);
    setOtherUser(null);
    otherUserIdRef.current = null;

    try {
      const selectedUser = await apiFetchAuth<UserResult>(
        `/users/${encodeURIComponent(profileUsername)}`,
        accessToken,
      );

      // Prevent accidentally opening a conversation with yourself.
      if (selectedUser.id === user?.id) {
        throw new Error("You cannot chat with yourself.");
      }

      otherUserIdRef.current = selectedUser.id;
      setOtherUser(selectedUser);

      const history = await apiFetchAuth<Message[]>(
        `/messages/${encodeURIComponent(selectedUser.id)}`,
        accessToken,
      );

      setMessages(history);
    } catch (err) {
      otherUserIdRef.current = null;
      setOtherUser(null);
      setError(err instanceof Error ? err.message : "Failed to load conversation");
    } finally {
      setLoading(false);
    }
  }, [accessToken, profileUsername, user?.id]);

  useEffect(() => {
    void loadChat();
  }, [loadChat]);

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
      <PageContainer>
        <EmptyState
          icon="✉"
          title="Sign in to use messages"
          description="Chat with your friends and plan your next match in real time."
          action={<ButtonLink to="/login">Sign in</ButtonLink>}
        />
      </PageContainer>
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

                return (
                  <Link
                    key={friend.id}
                    to={`/chat?username=${encodeURIComponent(friend.username)}`}
                    className={cn(
                      "flex items-center gap-3 rounded-xl px-3 py-2.5 transition",
                      selected
                        ? "bg-brand-500/15 text-ink"
                        : "text-ink-soft hover:bg-white/5 hover:text-ink",
                    )}
                  >
                    <Avatar name={friend.displayName || friend.username} src={friend.avatarUrl} size="sm" />
                    <div className="min-w-0">
                      <p className="truncate text-sm font-medium">{friend.displayName || friend.username}</p>
                      <p className="truncate text-xs text-ink-faint">@{friend.username}</p>
                    </div>
                  </Link>
                );
              })
            )}
          </div>
        </aside>

        <section className="flex h-[55vh] min-h-[24rem] flex-col md:h-auto md:min-h-0">
          <header className="flex items-center gap-3 border-b border-line px-5 py-4">
            {otherUser ? (
              <>
                <Avatar name={otherUser.displayName || otherUser.username} src={otherUser.avatarUrl} size="sm" />
                <div className="min-w-0">
                  <h2 className="truncate font-semibold text-ink">
                    {otherUser.displayName || otherUser.username}
                  </h2>
                  <p className="truncate text-xs text-ink-muted">@{otherUser.username}</p>
                </div>
              </>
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

                return (
                  <div
                    key={message.id}
                    className={cn("flex items-end gap-2", isMine ? "justify-end" : "justify-start")}
                  >
                    {!isMine && <Avatar name={senderName} src={senderAvatar} size="sm" />}

                    <div
                      className={cn(
                        "max-w-[78%] rounded-2xl px-4 py-2.5 text-sm shadow-lg shadow-black/10",
                        isMine
                          ? "rounded-br-md bg-brand-500 text-white"
                          : "rounded-bl-md border border-line bg-surface-raised text-ink",
                      )}
                    >
                      <p className="whitespace-pre-wrap break-words">{message.content}</p>
                      <p
                        className={cn(
                          "mt-1 text-[11px]",
                          isMine ? "text-white/60" : "text-ink-faint",
                        )}
                      >
                        {new Date(message.createdAt).toLocaleTimeString()}
                      </p>
                    </div>

                    {isMine && <Avatar name={senderName} src={senderAvatar} size="sm" />}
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

              <Button
                type="submit"
                disabled={!otherUser || !messageText.trim() || loading || !socket?.connected}
              >
                Send
              </Button>
            </form>
          </footer>
        </section>
      </div>
    </PageContainer>
  );
}
