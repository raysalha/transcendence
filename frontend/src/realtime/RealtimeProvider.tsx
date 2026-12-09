import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
  type ReactNode,
} from "react";
import { useNavigate } from "react-router-dom";

import { getIncomingFriendRequests } from "../api/users";
import { useAuth } from "../auth/AuthContext";
import type {
  AccountUpdatedEvent,
  FriendRequestEvent,
  NewMessageEvent,
  PresenceSnapshot,
  PresenceUpdate,
  ProfileUpdatedEvent,
  SessionRevokedEvent,
  UserDeletedEvent,
} from "./types";

export type ToastVariant = "info" | "success" | "warning" | "danger";

export interface RealtimeToast {
  id: number;
  title: string;
  description?: string;
  variant?: ToastVariant;
}

interface RealtimeContextValue {
  onlineUserIds: ReadonlySet<string>;
  presenceLoaded: boolean;
  isOnline: (userId: string, fallback?: boolean) => boolean;
  unreadMessages: number;
  unreadByUser: Readonly<Record<string, number>>;
  pendingFriendRequests: number;
  toasts: RealtimeToast[];
  pushToast: (toast: Omit<RealtimeToast, "id">) => void;
  dismissToast: (id: number) => void;
  setActiveConversation: (userId: string | null) => void;
  markConversationRead: (userId: string) => void;
}

const RealtimeContext = createContext<RealtimeContextValue | null>(null);
const TOAST_DURATION_MS = 6000;

let nextToastId = 1;

function messagePreview(content: string): string {
  const compact = content.trim().replace(/\s+/g, " ");
  return compact.length > 90 ? `${compact.slice(0, 90)}…` : compact;
}

export function RealtimeProvider({ children }: { children: ReactNode }) {
  const { user, accessToken, sessionId, socket, updateUser, logout } = useAuth();
  const navigate = useNavigate();

  const [onlineUserIds, setOnlineUserIds] = useState<Set<string>>(new Set());
  const [presenceLoaded, setPresenceLoaded] = useState(false);
  const [unreadByUser, setUnreadByUser] = useState<Record<string, number>>({});
  const [pendingRequestIds, setPendingRequestIds] = useState<Set<string>>(new Set());
  const [toasts, setToasts] = useState<RealtimeToast[]>([]);

  const activeConversationRef = useRef<string | null>(null);
  const toastTimersRef = useRef<Map<number, number>>(new Map());

  const dismissToast = useCallback((id: number) => {
    const timer = toastTimersRef.current.get(id);
    if (timer !== undefined) {
      window.clearTimeout(timer);
      toastTimersRef.current.delete(id);
    }
    setToasts((current) => current.filter((toast) => toast.id !== id));
  }, []);

  const pushToast = useCallback(
    (toast: Omit<RealtimeToast, "id">) => {
      const id = nextToastId++;
      setToasts((current) => [...current, { id, ...toast }]);

      const timer = window.setTimeout(() => {
        toastTimersRef.current.delete(id);
        setToasts((current) => current.filter((item) => item.id !== id));
      }, TOAST_DURATION_MS);

      toastTimersRef.current.set(id, timer);
    },
    [],
  );

  useEffect(() => {
    const timers = toastTimersRef.current;

    return () => {
      for (const timer of timers.values()) window.clearTimeout(timer);
      timers.clear();
    };
  }, []);

  // A new account/session gets a clean local realtime state.
  useEffect(() => {
    setOnlineUserIds(new Set());
    setPresenceLoaded(false);
    setUnreadByUser({});
    setPendingRequestIds(new Set());
  }, [user?.id]);

  // Clear presence when the connection drops; it is reseeded on reconnect.
  useEffect(() => {
    if (!socket) return;

    const handleDisconnect = (reason: string) => {
      if (reason === "io client disconnect") return;
      setPresenceLoaded(false);
      setOnlineUserIds(new Set());
    };

    socket.on("disconnect", handleDisconnect);

    return () => {
      socket.off("disconnect", handleDisconnect);
    };
  }, [socket]);

  // Presence snapshot on connect, then small transitions.
  useEffect(() => {
    if (!socket) return;

    const handleSnapshot = (payload: PresenceSnapshot) => {
      setOnlineUserIds(new Set(payload.userIds));
      setPresenceLoaded(true);
    };

    const handlePresence = (payload: PresenceUpdate) => {
      setOnlineUserIds((current) => {
        const next = new Set(current);
        if (payload.isOnline) next.add(payload.userId);
        else next.delete(payload.userId);
        return next;
      });
      setPresenceLoaded(true);
    };

    const requestSnapshot = () => socket.emit("presence:request");

    socket.on("presence:snapshot", handleSnapshot);
    socket.on("presence:update", handlePresence);
    socket.on("connect", requestSnapshot);

    if (socket.connected) requestSnapshot();

    return () => {
      socket.off("presence:snapshot", handleSnapshot);
      socket.off("presence:update", handlePresence);
      socket.off("connect", requestSnapshot);
    };
  }, [socket]);

  // Seed the friend-request badge so it is correct after login/reload, and
  // reseed after a reconnect because events sent while offline are gone.
  useEffect(() => {
    if (!socket || !accessToken || !user || user.isGuest) return;

    let active = true;

    const loadPending = () => {
      getIncomingFriendRequests(accessToken)
        .then((requests) => {
          if (!active) return;
          setPendingRequestIds(new Set(requests.map((request) => request.id)));
        })
        .catch(() => {
          // The badge will still update from live events.
        });
    };

    loadPending();
    socket.on("connect", loadPending);

    return () => {
      active = false;
      socket.off("connect", loadPending);
    };
  }, [socket, accessToken, user?.id, user?.isGuest]);

  // Messages: count unread conversations and show a toast when a friend writes.
  useEffect(() => {
    if (!socket || !user) return;

    const handleMessage = (message: NewMessageEvent) => {
      if (message.senderId === user.id) return;
      if (activeConversationRef.current === message.senderId) return;

      setUnreadByUser((current) => ({
        ...current,
        [message.senderId]: (current[message.senderId] ?? 0) + 1,
      }));

      const senderName = message.sender?.displayName || message.sender?.username || "A friend";
      pushToast({
        title: "New message",
        description: `${senderName}: ${messagePreview(message.content)}`,
        variant: "info",
      });
    };

    socket.on("new_message", handleMessage);

    return () => {
      socket.off("new_message", handleMessage);
    };
  }, [socket, user?.id, pushToast]);

  // Friend requests: keep the nav badge and notifications live.
  useEffect(() => {
    if (!socket || !user) return;

    const handleNewRequest = ({ request }: FriendRequestEvent) => {
      if (request.receiverId !== user.id) return;

      setPendingRequestIds((current) => {
        const next = new Set(current);
        next.add(request.id);
        return next;
      });

      const senderName = request.sender?.displayName || request.sender?.username || "Someone";
      pushToast({
        title: "New friend request",
        description: `${senderName} wants to join your party.`,
        variant: "info",
      });
    };

    const handleUpdatedRequest = ({ request }: FriendRequestEvent) => {
      if (request.status === "PENDING") return;

      setPendingRequestIds((current) => {
        if (!current.has(request.id)) return current;
        const next = new Set(current);
        next.delete(request.id);
        return next;
      });
    };

    socket.on("friend_request:new", handleNewRequest);
    socket.on("friend_request:updated", handleUpdatedRequest);

    return () => {
      socket.off("friend_request:new", handleNewRequest);
      socket.off("friend_request:updated", handleUpdatedRequest);
    };
  }, [socket, user?.id, pushToast]);

  // Account-level updates: own profile changes, survey completion, deletion,
  // and session revocation.
  useEffect(() => {
    if (!socket) return;

    const handleProfile = ({ user: updated }: ProfileUpdatedEvent) => {
      if (user?.id !== updated.id) return;
      updateUser({
        username: updated.username,
        displayName: updated.displayName,
        avatarUrl: updated.avatarUrl,
      });
    };

    const handleAccount = (payload: AccountUpdatedEvent) => {
      updateUser(payload);
    };

    const handleDeleted = ({ userId }: UserDeletedEvent) => {
      if (user?.id !== userId) return;
      logout();
      navigate("/");
    };

    const handleSessionRevoked = ({ sessionId: revokedId }: SessionRevokedEvent) => {
      if (!sessionId || revokedId !== sessionId) return;
      logout();
      navigate("/");
    };

    socket.on("profile:updated", handleProfile);
    socket.on("account:updated", handleAccount);
    socket.on("user:deleted", handleDeleted);
    socket.on("session:revoked", handleSessionRevoked);

    return () => {
      socket.off("profile:updated", handleProfile);
      socket.off("account:updated", handleAccount);
      socket.off("user:deleted", handleDeleted);
      socket.off("session:revoked", handleSessionRevoked);
    };
  }, [socket, user?.id, sessionId, updateUser, logout, navigate]);

  const markConversationRead = useCallback((userId: string) => {
    setUnreadByUser((current) => {
      if (!(userId in current)) return current;
      const next = { ...current };
      delete next[userId];
      return next;
    });
  }, []);

  const setActiveConversation = useCallback(
    (userId: string | null) => {
      activeConversationRef.current = userId;
      if (userId) markConversationRead(userId);
    },
    [markConversationRead],
  );

  const isOnline = useCallback(
    (userId: string, fallback = false) => (presenceLoaded ? onlineUserIds.has(userId) : fallback),
    [presenceLoaded, onlineUserIds],
  );

  const unreadMessages = useMemo(
    () => Object.values(unreadByUser).reduce((total, count) => total + count, 0),
    [unreadByUser],
  );

  const value = useMemo<RealtimeContextValue>(
    () => ({
      onlineUserIds,
      presenceLoaded,
      isOnline,
      unreadMessages,
      unreadByUser,
      pendingFriendRequests: pendingRequestIds.size,
      toasts,
      pushToast,
      dismissToast,
      setActiveConversation,
      markConversationRead,
    }),
    [
      onlineUserIds,
      presenceLoaded,
      isOnline,
      unreadMessages,
      unreadByUser,
      pendingRequestIds,
      toasts,
      pushToast,
      dismissToast,
      setActiveConversation,
      markConversationRead,
    ],
  );

  return <RealtimeContext.Provider value={value}>{children}</RealtimeContext.Provider>;
}

export function useRealtime() {
  const context = useContext(RealtimeContext);

  if (!context) {
    throw new Error("useRealtime must be used inside RealtimeProvider");
  }

  return context;
}
