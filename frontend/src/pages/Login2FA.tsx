import { FormEvent, useState } from "react";
import { useLocation, useNavigate } from "react-router-dom";
import { login2FA } from "../api/auth";
import { useAuth } from "../auth/AuthContext";
import AuthLayout from "../components/AuthLayout";
import AuthHeader from "../components/AuthHeader";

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
        <AuthLayout>
            <AuthHeader
                title="Two-factor authentication"
                subtitle="Enter the code from your authenticator app"
            />

            <div className="rounded-2xl border border-slate-800 bg-slate-900/80 p-8 shadow-2xl shadow-black/20 backdrop-blur">
                <form onSubmit={handleSubmit} className="space-y-5">
                    <div>
                        <label
                            htmlFor="token"
                            className="mb-2 block text-sm font-medium text-slate-200"
                        >
                            Verification code
                        </label>

                        <input
                            id="token"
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
                            className="w-full rounded-lg border border-slate-700 bg-slate-950 px-4 py-3 text-center text-2xl font-mono tracking-[0.5em] text-white outline-none transition focus:border-blue-500 focus:ring-2 focus:ring-blue-500/20"
                        />
                    </div>

                    <div className="rounded-lg border border-slate-800 bg-slate-950/50 px-4 py-3 text-sm text-slate-400">
                        Open your authenticator app and enter the current
                        6-digit code.
                    </div>

                    {error && (
                        <div className="rounded-lg border border-red-900 bg-red-950/50 px-4 py-3 text-sm text-red-400">
                            {error}
                        </div>
                    )}

                    <button
                        type="submit"
                        disabled={loading || token.length !== 6}
                        className="w-full rounded-lg bg-blue-600 px-4 py-3 text-sm font-semibold text-white shadow-lg shadow-blue-600/20 transition hover:bg-blue-500 focus:outline-none focus:ring-2 focus:ring-blue-500 focus:ring-offset-2 focus:ring-offset-slate-900 active:scale-[0.99] disabled:cursor-not-allowed disabled:opacity-50"
                    >
                        {loading ? "Verifying..." : "Verify"}
                    </button>
                </form>
            </div>

            <p className="mt-6 text-center text-xs text-slate-600">
                Your code refreshes every 30 seconds.
            </p>
        </AuthLayout>
    );
}

