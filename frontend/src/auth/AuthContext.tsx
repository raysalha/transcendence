import { createContext, useContext, useState } from "react";
import { useEffect } from "react";
import { refresh } from "../api/auth";

interface User {
    id: string;
    email: string;
    hasPassword: boolean;
    hasGoogle: boolean;
}

interface AuthContextType {
    user: User | null;
    accessToken: string | null;
    sessionId: string | null;
    loading: boolean;

    login: (accessToken: string, sessionId: string, user: User) => void;

    logout: () => void;
}

const AuthContext = createContext<AuthContextType | null>(null);

export function AuthProvider({ children }: { children: React.ReactNode }) {
    const [user, setUser] = useState<User | null>(null);

    const [accessToken, setAccessToken] = useState<string | null>(null);
    const [sessionId, setsessionId] = useState<string | null>(null);
    const [loading, setLoading] = useState(true);

    useEffect(() => {
        if (localStorage.getItem("hasSession") !== "true") {
            setLoading(false);
            return;
        }
        refresh()
            .then((result) => {
                if (result) {
                    setAccessToken(result.accessToken);
                    setsessionId(result.sessionId);
                    setUser(result.user);
                }
            })
            .finally(() => {
                setLoading(false);
            });
    }, []);

    function login(token: string, sessionId: string, user: User) {
        setAccessToken(token);
        setsessionId(sessionId);
        setUser(user);
        localStorage.setItem("hasSession", "true");
    }

    function logout() {
        setAccessToken(null);
        setsessionId(null);
        setUser(null);
        localStorage.removeItem("hasSession");
    }

    return (
        <AuthContext.Provider
            value={{
                user,
                accessToken,
                sessionId,
                loading,
                login,
                logout,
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

