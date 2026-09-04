import { FormEvent, useState } from "react";
import { useLocation, useNavigate } from "react-router-dom";
import { login2FA } from "../api/auth";
import { useAuth } from "../auth/AuthContext";

interface LocationState {
    challengeId?: string;
}

export default function Login2FA() {
    const navigate = useNavigate();
    const location = useLocation();
    const auth = useAuth();

    const { challengeId } = (location.state as LocationState) || {};

    const [token, setToken] = useState("");
    const [error, setError] = useState<string | null>(null);
    const [loading, setLoading] = useState(false);

    async function handleSubmit(event: FormEvent) {
        event.preventDefault();

        if (!challengeId) {
            navigate("/login");
            return;
        }

        setError(null);
        setLoading(true);

        try {
            const result = await login2FA(challengeId, token);

            auth.login(result.accessToken, result.sessionId, result.user);

            navigate("/");
        } catch (error) {
            setError(
                error instanceof Error
                    ? error.message
                    : "Invalid authentication code"
            );
        } finally {
            setLoading(false);
        }
    }

    return (
        <div>
            <h1>Two-factor authentication</h1>

            <p>Enter the 6-digit code from your authenticator app.</p>

            <form onSubmit={handleSubmit}>
                <input
                    type="text"
                    inputMode="numeric"
                    autoComplete="one-time-code"
                    maxLength={6}
                    value={token}
                    onChange={(event) => {
                        setToken(event.target.value.replace(/\D/g, ""));
                    }}
                    placeholder="123456"
                    autoFocus
                />

                {error && <p>{error}</p>}

                <button type="submit" disabled={loading || token.length !== 6}>
                    {loading ? "Verifying..." : "Verify"}
                </button>
            </form>
        </div>
    );
}

