import { createContext, useCallback, useContext, useEffect, useRef, useState } from "react";
import { refresh } from "../api/auth";
import { setUnauthorizedHandler } from "../api/client";
import { createSocket } from "../socket";
import { getRefreshDelayMs, shouldRefreshToken } from "./token";
import type { Socket } from "socket.io-client";

interface User {
  id: string;
  email: string;
  displayName?: string | null;
  username?: string;
  avatarUrl?: string | null;
  hasPassword?: boolean;
  hasGoogle?: boolean;
  isAdmin?: boolean;
  surveyCompleted?: boolean;
  isGuest?: boolean;
}

interface SessionResult {
  accessToken: string;
  sessionId: string;
  user: User;
}

interface AuthContextType {
  user: User | null;
  accessToken: string | null;
  sessionId: string | null;
  loading: boolean;
  socket: Socket | null;

  login: (accessToken: string, sessionId: string, user: User) => void;
  logout: () => void;
  updateUser: (patch: Partial<User>) => void;
  ensureFreshToken: () => Promise<SessionResult | null>;
  // Read the newest token without making callers depend on its state value.
  // Access tokens rotate periodically; effects that only need the token at call
  // time should not re-run on every rotation.
  getAccessToken: () => string | null;
}

const AuthContext = createContext<AuthContextType | null>(null);
const REFRESH_RETRY_MS = 30_000;

// Account and guest auth responses carry slightly different flag sets; normalize
// them so every consumer sees the same shape.
function normalizeUser(raw: User): User {
  return {
    id: raw.id,
    email: raw.email,
    displayName: raw.displayName,
    username: raw.username,
    avatarUrl: raw.avatarUrl,
    hasPassword: raw.hasPassword,
    hasGoogle: raw.hasGoogle,
    isAdmin: raw.isAdmin ?? false,
    surveyCompleted: raw.surveyCompleted,
    isGuest: raw.isGuest ?? false,
  };
}

export function AuthProvider({ children }: { children: React.ReactNode }) {
  const [user, setUser] = useState<User | null>(null);
  const [accessToken, setAccessToken] = useState<string | null>(null);
  const [sessionId, setSessionId] = useState<string | null>(null);
  const [loading, setLoading] = useState(true);
  const [socket, setSocket] = useState<Socket | null>(null);

  const accessTokenRef = useRef<string | null>(null);
  const refreshTimerRef = useRef<number | null>(null);
  const retryTimerRef = useRef<number | null>(null);
  const refreshInFlightRef = useRef<Promise<SessionResult | null> | null>(null);
  const refreshSessionRef = useRef<() => Promise<SessionResult | null>>(async () => null);

  const clearRefreshTimers = useCallback(() => {
    if (refreshTimerRef.current !== null) {
      window.clearTimeout(refreshTimerRef.current);
      refreshTimerRef.current = null;
    }
    if (retryTimerRef.current !== null) {
      window.clearTimeout(retryTimerRef.current);
      retryTimerRef.current = null;
    }
  }, []);

  const applySession = useCallback((result: SessionResult) => {
    clearRefreshTimers();
    accessTokenRef.current = result.accessToken;
    setAccessToken(result.accessToken);
    setSessionId(result.sessionId);
    setUser(normalizeUser(result.user));
    localStorage.setItem("hasSession", "true");
  }, [clearRefreshTimers]);

  const clearSession = useCallback(() => {
    clearRefreshTimers();
    accessTokenRef.current = null;
    setAccessToken(null);
    setSessionId(null);
    setUser(null);
    localStorage.removeItem("hasSession");
  }, [clearRefreshTimers]);

  const scheduleRetry = useCallback(() => {
    if (retryTimerRef.current !== null) return;
    retryTimerRef.current = window.setTimeout(() => {
      retryTimerRef.current = null;
      void refreshSessionRef.current();
    }, REFRESH_RETRY_MS);
  }, []);

  const refreshSession = useCallback(async (): Promise<SessionResult | null> => {
    if (refreshInFlightRef.current) return refreshInFlightRef.current;

    const task = (async () => {
      try {
        const result = (await refresh()) as SessionResult | null;
        if (!result?.accessToken || !result.user) {
          throw new Error("Invalid refresh response");
        }
        applySession(result);
        return result;
      } catch (error) {
        const status = (error as { status?: number }).status;
        if (status === 401) {
          clearSession();
        } else {
          // Network hiccup or temporary server failure: keep the current token
          // and try again shortly instead of forcing a new login.
          scheduleRetry();
        }
        return null;
      } finally {
        refreshInFlightRef.current = null;
      }
    })();

    refreshInFlightRef.current = task;
    return task;
  }, [applySession, clearSession, scheduleRetry]);

  const ensureFreshToken = useCallback(async (): Promise<SessionResult | null> => {
    if (!accessToken) return null;
    if (shouldRefreshToken(accessToken) || !user) {
      return refreshSession();
    }
    return { accessToken, sessionId: sessionId ?? "", user };
  }, [accessToken, sessionId, user, refreshSession]);

  useEffect(() => {
    refreshSessionRef.current = refreshSession;
  }, [refreshSession]);

  // Let authenticated requests refresh once after a 401. If the session was
  // revoked, refreshSession clears the local session and the request fails.
  useEffect(() => {
    setUnauthorizedHandler(async () => {
      const result = await refreshSessionRef.current();
      return result?.accessToken ?? null;
    });

    return () => setUnauthorizedHandler(null);
  }, []);

  useEffect(() => {
    accessTokenRef.current = accessToken;
  }, [accessToken]);

  // Restore the existing session when the app starts.
  useEffect(() => {
    if (localStorage.getItem("hasSession") !== "true") {
      setLoading(false);
      return;
    }

    let active = true;
    void refreshSession().finally(() => {
      if (active) setLoading(false);
    });
    return () => {
      active = false;
    };
  }, [refreshSession]);

  // Refresh proactively before the short-lived access token expires.
  useEffect(() => {
    clearRefreshTimers();
    if (!accessToken) return;

    const delay = getRefreshDelayMs(accessToken);
    if (delay === null) {
      void refreshSessionRef.current();
      return;
    }

    refreshTimerRef.current = window.setTimeout(() => {
      refreshTimerRef.current = null;
      void refreshSessionRef.current();
    }, delay);

    return () => clearRefreshTimers();
  }, [accessToken, clearRefreshTimers]);

  // Background tabs can have delayed timers, so check again when the user returns.
  useEffect(() => {
    const checkToken = () => {
      if (document.visibilityState !== "visible") return;
      const token = accessTokenRef.current;
      if (token && shouldRefreshToken(token)) {
        void refreshSessionRef.current();
      }
    };

    window.addEventListener("focus", checkToken);
    document.addEventListener("visibilitychange", checkToken);
    return () => {
      window.removeEventListener("focus", checkToken);
      document.removeEventListener("visibilitychange", checkToken);
    };
  }, []);

  // Maintain one shared Socket.IO connection for full accounts. This effect
  // deliberately ignores accessToken: it rotates every few minutes, and
  // recreating the socket would flicker presence and drop live events.
  useEffect(() => {
    if (!user || user.isGuest) {
      setSocket(null);
      return;
    }

    const newSocket = createSocket(accessTokenRef.current ?? "");
    setSocket(newSocket);

    return () => {
      newSocket.disconnect();
    };
  }, [user?.id, user?.isGuest]);

  // Token rotation keeps the socket authenticated for its next reconnect
  // without tearing down the current connection.
  useEffect(() => {
    if (!socket || !accessToken) return;
    socket.auth = { token: accessToken };
  }, [socket, accessToken]);

  // A session revocation or account deletion disconnects the socket from the
  // server. Try one reconnect so the auth middleware can confirm whether the
  // account is still valid; if not, connect_error clears the local session.
  useEffect(() => {
    if (!socket || !user || user.isGuest) return;

    let retryTimer: number | null = null;

    const handleDisconnect = (reason: string) => {
      if (reason !== "io server disconnect") return;

      retryTimer = window.setTimeout(() => {
        retryTimer = null;
        if (!socket.connected) socket.connect();
      }, 1500);
    };

    socket.on("disconnect", handleDisconnect);

    return () => {
      if (retryTimer !== null) window.clearTimeout(retryTimer);
      socket.off("disconnect", handleDisconnect);
    };
  }, [socket, user?.id, user?.isGuest]);

  // If a reconnect fails because the access token expired, refresh once and
  // retry. A revoked session fails the refresh and clears local auth.
  useEffect(() => {
    if (!socket) return;

    let handling = false;

    const handleConnectError = (error: Error) => {
      const message = error?.message ?? "";
      if (handling || !/token|session|auth|user not found/i.test(message)) return;

      handling = true;

      void refreshSessionRef.current()
        .then((result) => {
          if (!result) return;
          socket.auth = { token: result.accessToken };
          socket.connect();
        })
        .finally(() => {
          window.setTimeout(() => {
            handling = false;
          }, 3000);
        });
    };

    socket.on("connect_error", handleConnectError);

    return () => {
      socket.off("connect_error", handleConnectError);
    };
  }, [socket]);

  const login = useCallback(
    (token: string, newSessionId: string, nextUser: User) => {
      applySession({ accessToken: token, sessionId: newSessionId, user: nextUser });
      sessionStorage.removeItem("surveyDeferred");
    },
    [applySession],
  );

  const logout = useCallback(() => {
    clearSession();
  }, [clearSession]);

  const updateUser = useCallback((patch: Partial<User>) => {
    setUser((current) => (current ? { ...current, ...patch } : current));
  }, []);

  const getAccessToken = useCallback(() => accessTokenRef.current, []);

  return (
    <AuthContext.Provider
      value={{
        user,
        accessToken,
        sessionId,
        loading,
        socket,
        login,
        logout,
        updateUser,
        ensureFreshToken,
        getAccessToken,
      }}
    >
      {children}
    </AuthContext.Provider>
  );
}

export function useAuth() {
  const context = useContext(AuthContext);

  if (!context) {
    throw new Error("useAuth must be used inside AuthProvider");
  }

  return context;
}
