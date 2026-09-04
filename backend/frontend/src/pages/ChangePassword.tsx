import { useState } from "react";
import { changePassword, logout } from "../api/auth";
import { useAuth } from "../auth/AuthContext";
import { useNavigate } from "react-router-dom";

export default function ChangePassword() {
    const auth = useAuth();
    const navigate = useNavigate();

    const [currentPassword, setCurrentPassword] = useState("");
    const [newPassword, setNewPassword] = useState("");
    const [confirmPassword, setConfirmPassword] = useState("");

    const [error, setError] = useState("");
    const [success, setSuccess] = useState("");

    const isGoogleOnly = !auth.user?.hasPassword && auth.user?.hasGoogle;

    async function handleSubmit(event: React.FormEvent<HTMLFormElement>) {
        event.preventDefault();

        setError("");
        setSuccess("");

        if (newPassword !== confirmPassword) {
            setError("Passwords do not match");
            return;
        }

        if (newPassword.length < 8) {
            setError("Password must be at least 8 characters");
            return;
        }

        try {
            const result = await changePassword(
                isGoogleOnly ? undefined : currentPassword,
                newPassword,
                auth.accessToken ?? "",
            );

            setCurrentPassword("");
            setNewPassword("");
            setConfirmPassword("");
            setSuccess(result.message);
            await logout();
            auth.logout();
            navigate("/login");
        } catch (error: any) {
            setError(error.message);
        }
    }

    return (
        <div className="min-h-screen bg-zinc-950 text-zinc-100">
            <div className="mx-auto max-w-lg px-6 py-12">
                {/* Header */}
                <div className="mb-8">
                    <button
                        onClick={() => navigate("/settings")}
                        className="mb-5 text-sm text-zinc-400 transition hover:text-zinc-100"
                    >
                        ← Back to settings
                    </button>

                    <h1 className="text-3xl font-bold tracking-tight">
                        {isGoogleOnly ? "Set password" : "Change password"}
                    </h1>

                    <p className="mt-2 text-zinc-400">
                        {isGoogleOnly
                            ? "Set a password so you can also sign in using your email."
                            : "Update your password to keep your account secure."}
                    </p>
                </div>

                {/* Form */}
                <form
                    onSubmit={handleSubmit}
                    className="rounded-2xl border border-zinc-800 bg-zinc-900 p-6 shadow-xl"
                >
                    <div className="space-y-5">
                        {!isGoogleOnly && (
                            <div>
                                <label
                                    htmlFor="currentPassword"
                                    className="mb-2 block text-sm font-medium text-zinc-200"
                                >
                                    Current password
                                </label>

                                <input
                                    id="currentPassword"
                                    type="password"
                                    value={currentPassword}
                                    onChange={(event) =>
                                        setCurrentPassword(event.target.value)
                                    }
                                    className="w-full rounded-lg border border-zinc-700 bg-zinc-950 px-4 py-3 text-zinc-100 outline-none transition placeholder:text-zinc-600 focus:border-indigo-500 focus:ring-2 focus:ring-indigo-500/20"
                                    placeholder="Enter your current password"
                                    autoComplete="current-password"
                                />
                            </div>
                        )}

                        <div>
                            <label
                                htmlFor="newPassword"
                                className="mb-2 block text-sm font-medium text-zinc-200"
                            >
                                New password
                            </label>

                            <input
                                id="newPassword"
                                type="password"
                                value={newPassword}
                                onChange={(event) =>
                                    setNewPassword(event.target.value)
                                }
                                className="w-full rounded-lg border border-zinc-700 bg-zinc-950 px-4 py-3 text-zinc-100 outline-none transition placeholder:text-zinc-600 focus:border-indigo-500 focus:ring-2 focus:ring-indigo-500/20"
                                placeholder="At least 8 characters"
                                autoComplete="new-password"
                            />
                        </div>

                        <div>
                            <label
                                htmlFor="confirmPassword"
                                className="mb-2 block text-sm font-medium text-zinc-200"
                            >
                                Confirm new password
                            </label>

                            <input
                                id="confirmPassword"
                                type="password"
                                value={confirmPassword}
                                onChange={(event) =>
                                    setConfirmPassword(event.target.value)
                                }
                                className="w-full rounded-lg border border-zinc-700 bg-zinc-950 px-4 py-3 text-zinc-100 outline-none transition placeholder:text-zinc-600 focus:border-indigo-500 focus:ring-2 focus:ring-indigo-500/20"
                                placeholder="Repeat your new password"
                                autoComplete="new-password"
                            />
                        </div>

                        {/* Messages */}
                        {error && (
                            <div className="rounded-lg border border-red-500/30 bg-red-500/10 px-4 py-3 text-sm text-red-400">
                                {error}
                            </div>
                        )}

                        {success && (
                            <div className="rounded-lg border border-emerald-500/30 bg-emerald-500/10 px-4 py-3 text-sm text-emerald-400">
                                {success}
                            </div>
                        )}

                        <button
                            type="submit"
                            className="w-full rounded-lg bg-indigo-600 px-4 py-3 font-medium text-white transition hover:bg-indigo-500 focus:outline-none focus:ring-2 focus:ring-indigo-500/50 active:bg-indigo-700"
                        >
                            {isGoogleOnly ? "Set password" : "Change password"}
                        </button>
                    </div>
                </form>

                {/* Password requirements */}
                <div className="mt-5 rounded-xl border border-zinc-800 bg-zinc-900/50 p-5">
                    <p className="text-sm font-medium text-zinc-300">
                        Password requirements
                    </p>

                    <ul className="mt-3 space-y-2 text-sm text-zinc-500">
                        <li>• At least 8 characters</li>
                        <li>• Use a password you don't use elsewhere</li>
                    </ul>
                </div>
            </div>
        </div>
    );
}

