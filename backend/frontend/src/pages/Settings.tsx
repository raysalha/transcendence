import { useNavigate } from "react-router-dom";

export default function Settings() {
    const navigate = useNavigate();

    return (
        <div className="min-h-screen bg-zinc-950 text-zinc-100">
            <div className="mx-auto max-w-3xl px-6 py-12">
                <div className="mb-8">
                    <h1 className="text-3xl font-bold tracking-tight">
                        Settings
                    </h1>
                    <p className="mt-2 text-zinc-400">
                        Manage your account and security settings.
                    </p>
                </div>

                <div className="space-y-6">
                    {/* Security */}
                    <section className="overflow-hidden rounded-2xl border border-zinc-800 bg-zinc-900 shadow-xl">
                        <div className="border-b border-zinc-800 px-6 py-5">
                            <h2 className="text-lg font-semibold">Security</h2>
                            <p className="mt-1 text-sm text-zinc-400">
                                Manage your password and active sessions.
                            </p>
                        </div>

                        <div className="divide-y divide-zinc-800">
                            <button
                                onClick={() => navigate("/settings/password")}
                                className="flex w-full items-center justify-between px-6 py-5 text-left transition hover:bg-zinc-800/60"
                            >
                                <div>
                                    <p className="font-medium">
                                        Change Password
                                    </p>
                                    <p className="mt-1 text-sm text-zinc-400">
                                        Update your account password.
                                    </p>
                                </div>

                                <span className="text-xl text-zinc-500">→</span>
                            </button>

                            <button
                                onClick={() => navigate("/settings/2fa")}
                                className="flex w-full items-center justify-between px-6 py-5 text-left transition hover:bg-zinc-800/60"
                            >
                                <div>
                                    <p className="font-medium">
                                        2FA
                                    </p>
                                    <p className="mt-1 text-sm text-zinc-400">
                                        Manage 2FA setup.
                                    </p>
                                </div>

                                <span className="text-xl text-zinc-500">→</span>
                            </button>

                            <button
                                onClick={() => navigate("/settings/sessions")}
                                className="flex w-full items-center justify-between px-6 py-5 text-left transition hover:bg-zinc-800/60"
                            >
                                <div>
                                    <p className="font-medium">
                                        Active Sessions
                                    </p>
                                    <p className="mt-1 text-sm text-zinc-400">
                                        View and revoke devices logged into your
                                        account.
                                    </p>
                                </div>

                                <span className="text-xl text-zinc-500">→</span>
                            </button>
                        </div>
                    </section>
                </div>
            </div>
        </div>
    );
}
