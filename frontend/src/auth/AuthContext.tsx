import { createContext, useCallback, useContext, useEffect, useState } from "react";
import { refresh } from "../api/auth";
import { createSocket } from "../socket";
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

interface AuthContextType {
  user: User | null;
  accessToken: string | null;
  sessionId: string | null;
  loading: boolean;
  socket: Socket | null;

  login: (accessToken: string, sessionId: string, user: User) => void;
  logout: () => void;
  updateUser: (patch: Partial<User>) => void;
}

const AuthContext = createContext<AuthContextType | null>(null);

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

  // Restore the existing session when the app starts.
  useEffect(() => {
    if (localStorage.getItem("hasSession") !== "true") {
      setLoading(false);
      return;
    }

    refresh()
      .then((result) => {
        if (result) {
          setAccessToken(result.accessToken);
          setSessionId(result.sessionId);
          setUser(normalizeUser(result.user));
        }
      })
      .catch(() => {
        // The stored session is no longer valid.
        localStorage.removeItem("hasSession");
      })
      .finally(() => {
        setLoading(false);
      });
  }, []);

  // Maintain one shared Socket.IO connection for full accounts. Guests have no
  // social features and the server rejects guest chat connections.
  useEffect(() => {
    if (!accessToken || user?.isGuest) {
      setSocket(null);
      return;
    }

    const newSocket = createSocket(accessToken);

    newSocket.on("connect_error", (err) => {
      console.error("Socket connection error:", err.message);
    });

    setSocket(newSocket);

    return () => {
      newSocket.disconnect();
    };
  }, [accessToken, user?.isGuest]);

  const login = useCallback((token: string, newSessionId: string, nextUser: User) => {
    setAccessToken(token);
    setSessionId(newSessionId);
    setUser(normalizeUser(nextUser));
    localStorage.setItem("hasSession", "true");
    sessionStorage.removeItem("surveyDeferred");
  }, []);

  const logout = useCallback(() => {
    setAccessToken(null);
    setSessionId(null);
    setUser(null);
    localStorage.removeItem("hasSession");
  }, []);

  const updateUser = useCallback((patch: Partial<User>) => {
    setUser((current) => (current ? { ...current, ...patch } : current));
  }, []);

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
