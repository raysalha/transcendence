import AuthLayout from "../components/AuthLayout";
import AuthHeader from "../components/AuthHeader";
import AuthInput from "../components/AuthInput";
import AuthFooter from "../components/AuthFooter";
import { FormEvent, useState } from "react";
import { useNavigate } from "react-router-dom";
import { login } from "../api/auth";
import { useAuth } from "../auth/AuthContext";

export default function Login() {
    const auth = useAuth();
    const navigate = useNavigate();

    const [email, setEmail] = useState("");
    const [password, setPassword] = useState("");

    const [loading, setLoading] = useState(false);
    const [error, setError] = useState("");

    async function handleSubmit(event: FormEvent<HTMLFormElement>) {
        event.preventDefault();

        setError("");
        setLoading(true);

        try {
            const result = await login({ email, password });
            auth.login(result.accessToken, result.sessionId, result.user);

            if (result.requiresTwoFactor) {
                navigate("/login/2fa", {
                    state: {
                        challengeId: result.challengeId,
                    },
                });
                return;
            }

            navigate("/");
        } catch (error) {
            setError(
                error instanceof Error ? error.message : "Something went wrong"
            );
        } finally {
            setLoading(false);
        }
    }

    return (
        <AuthLayout>
            <AuthHeader
                title="Welcome back"
                subtitle="Sign in to continue to your account"
            />

            <div className="rounded-2xl border border-slate-800 bg-slate-900/80 p-8 shadow-2xl shadow-black/20 backdrop-blur">
                <button
                    type="button"
                    onClick={() => {
                        window.location.href =
                            "http://localhost:3000/auth/google";
                    }}
                    className="w-full rounded-lg bg-white mb-4 px-4 py-3 text-sm font-semibold text-black shadow-lg shadow-white/20 transition hover:bg-gray-200 focus:outline-none focus:ring-2 focus:ring-gray-500 focus:ring-offset-2 focus:ring-offset-slate-900 active:scale-[0.99]"
                >
                    <img src="/assets/google.svg" className="absolute" />
                    <p>Continue with Google</p>
                </button>

                <p className="text-xs text-gray-500 text-center mb-4">OR</p>

                <form onSubmit={handleSubmit} className="space-y-5">
                    <AuthInput
                        id="email"
                        label="Email"
                        type="email"
                        placeholder="you@example.com"
                        onChange={(event) => setEmail(event.target.value)}
                    />

                    <AuthInput
                        id="password"
                        label="Password"
                        type="password"
                        placeholder="••••••••"
                        onChange={(event) => setPassword(event.target.value)}
                    />

                    {error && (
                        <div className="rounded-lg border border-red-900 bg-red-950/50 px-4 py-3 text-sm text-red-400">
                            {error}
                        </div>
                    )}

                    <button
                        type="submit"
                        disabled={loading}
                        className="w-full rounded-lg bg-blue-600 px-4 py-3 text-sm font-semibold text-white shadow-lg shadow-blue-600/20 transition hover:bg-blue-500 focus:outline-none focus:ring-2 focus:ring-blue-500 focus:ring-offset-2 focus:ring-offset-slate-900 active:scale-[0.99]"
                    >
                        {loading ? "Signing in..." : "Sign in"}
                    </button>
                </form>
                <AuthFooter
                    text="Don't have an account?"
                    linkText="Create one"
                    to="/register"
                />
            </div>

            <p className="mt-6 text-center text-xs text-slate-600">
                By continuing, you agree to our Terms & Privacy Policy.
            </p>
        </AuthLayout>
    );
}

