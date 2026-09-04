import { useEffect, useState } from "react";
import { useAuth } from "../auth/AuthContext";
import { deleteSession, getSessions, logout, Session } from "../api/auth";
import { useNavigate } from "react-router-dom";

export default function Sessions() {
    const auth = useAuth();
    const navigate = useNavigate();

    const [sessions, setSessions] = useState<Session[]>([]);

    useEffect(() => {
        if (!auth.accessToken) return;

        getSessions(auth.accessToken).then(setSessions);
    }, [auth.accessToken]);

    async function handleRevoke(session: Session) {
        try {
            if (!auth.accessToken) return;

            await deleteSession(session.id, auth.accessToken);

            setSessions((current) =>
                current.filter((item) => item.id !== session.id)
            );

            if (session.id === auth.sessionId) {
                await logout();
                auth.logout();
                navigate("/");
            }
        } catch (error) {
            // not logged in? do nothing.
        }
    }

    return (
        <div className="min-h-screen bg-zinc-950 text-zinc-100">
            <div className="mx-auto max-w-3xl px-6 py-12">
                {/* Header */}
                <div className="mb-8">
                    <button
                        onClick={() => navigate("/settings")}
                        className="mb-5 text-sm text-zinc-400 transition hover:text-zinc-100"
                    >
                        ← Back to settings
                    </button>

                    <h1 className="text-3xl font-bold tracking-tight">
                        Active Sessions
                    </h1>

                    <p className="mt-2 text-zinc-400">
                        Manage the devices currently signed into your account.
                    </p>
                </div>

                {/* Sessions */}
                <div className="space-y-4">
                    {sessions.length === 0 && (
                        <div className="rounded-2xl border border-zinc-800 bg-zinc-900 p-8 text-center">
                            <p className="text-zinc-400">
                                No active sessions found.
                            </p>
                        </div>
                    )}

                    {sessions.map((session) => {
                        const isCurrent = session.id === auth.sessionId;

                        return (
                            <div
                                key={session.id}
                                className={`rounded-2xl border bg-zinc-900 p-6 shadow-lg transition ${
                                    isCurrent
                                        ? "border-indigo-500/50"
                                        : "border-zinc-800"
                                }`}
                            >
                                <div className="flex items-start justify-between gap-4">
                                    <div className="min-w-0">
                                        <div className="flex flex-wrap items-center gap-2">
                                            <h2 className="font-semibold">
                                                {session.label ??
                                                    "Unnamed session"}
                                            </h2>

                                            {isCurrent && (
                                                <span className="rounded-full bg-indigo-500/15 px-2.5 py-1 text-xs font-medium text-indigo-400">
                                                    This device
                                                </span>
                                            )}
                                        </div>

                                        <div className="mt-4 space-y-1 text-sm text-zinc-400">
                                            <p>
                                                <span className="text-zinc-500">
                                                    Created:
                                                </span>{" "}
                                                {new Date(
                                                    session.createdAt
                                                ).toLocaleString()}
                                            </p>

                                            <p>
                                                <span className="text-zinc-500">
                                                    Expires:
                                                </span>{" "}
                                                {new Date(
                                                    session.expiresAt
                                                ).toLocaleString()}
                                            </p>
                                        </div>
                                    </div>

                                    <button
                                        onClick={() => handleRevoke(session)}
                                        className="shrink-0 rounded-lg border border-red-500/30 px-3 py-2 text-sm font-medium text-red-400 transition hover:border-red-500/50 hover:bg-red-500/10 hover:text-red-300"
                                    >
                                        {isCurrent ? "Log out" : "Revoke"}
                                    </button>
                                </div>
                            </div>
                        );
                    })}
                </div>
            </div>
        </div>
    );
}

