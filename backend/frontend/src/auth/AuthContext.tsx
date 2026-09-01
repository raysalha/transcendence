import { createContext, useContext, useState } from "react";
import { useEffect } from "react";
import { refresh } from "../api/auth";

interface User {
    id: string;
    email: string;
}

interface AuthContextType {
    user: User | null;
    accessToken: string | null;
    loading: boolean;

    login: (accessToken: string, user: User) => void;

    logout: () => void;
}

const AuthContext = createContext<AuthContextType | null>(null);

export function AuthProvider({ children }: { children: React.ReactNode }) {
    const [user, setUser] = useState<User | null>(null);

    const [accessToken, setAccessToken] = useState<string | null>(null);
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
                    setUser(result.user);
                }
            })
            .finally(() => {
                setLoading(false);
            });
    }, []);

    function login(token: string, user: User) {
        setAccessToken(token);
        setUser(user);
        localStorage.setItem("hasSession", "true");
    }

    function logout() {
        setAccessToken(null);
        setUser(null);
        localStorage.removeItem("hasSession");
    }

    return (
        <AuthContext.Provider
            value={{
                user,
                accessToken,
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

