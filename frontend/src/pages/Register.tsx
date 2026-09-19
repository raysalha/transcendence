import AuthLayout from "../components/AuthLayout";
import AuthHeader from "../components/AuthHeader";
import AuthInput from "../components/AuthInput";
import AuthFooter from "../components/AuthFooter";
import { FormEvent, useState } from "react";
import { useNavigate } from "react-router-dom";
import { register } from "../api/auth";

export default function Register() {
    const navigate = useNavigate();

    const [email, setEmail] = useState("");
    const [password, setPassword] = useState("");
    const [confPassword, setConfPassword] = useState("");
    const [displayName, setName] = useState("");
    const [username, setUsername] = useState("");

    const [loading, setLoading] = useState(false);
    const [error, setError] = useState("");

    async function handleSubmit(event: FormEvent<HTMLFormElement>) {
        event.preventDefault();

        setError("");
        setLoading(true);

        try {
            if (password !== confPassword)
                throw new Error("Passwords do not match");

            await register({ displayName, username, email, password });

            navigate("/login");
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
                title="Create an account"
                subtitle="Join us and start your adventure"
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
                        id="name"
                        label="Display Name"
                        placeholder="Display Name"
                        onChange={(event) => setName(event.target.value)}
                    />

                    <AuthInput
                        id="username"
                        label="Username"
                        placeholder="Username"
                        onChange={(event) => setUsername(event.target.value)}
                    />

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

                    <AuthInput
                        id="confirmPassword"
                        label="Confirm password"
                        type="password"
                        placeholder="••••••••"
                        onChange={(event) =>
                            setConfPassword(event.target.value)
                        }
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
                        {loading ? "Signing up..." : "Create account"}
                    </button>
                </form>

                <AuthFooter
                    text="Already have an account?"
                    linkText="Sign in"
                    to="/login"
                />
            </div>

            <p className="mt-6 text-center text-xs text-slate-600">
                By creating an account, you agree to our Terms & Privacy Policy.
            </p>
        </AuthLayout>
    );
}

