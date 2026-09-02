import { useEffect, useState } from "react";
import { useAuth } from "../auth/AuthContext";
import { deleteSession, getSessions, logout, Session } from "../api/auth";
import { useNavigate } from "react-router-dom";

export default function Settings() {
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
        <>
            {sessions.map((session) => (
                <div key={session.id}>
                    <strong>{session.label ?? "Unnamed session"}</strong>

                    {session.id === auth.sessionId && <span>This device</span>}

                    <p>
                        Created: {new Date(session.createdAt).toLocaleString()}
                    </p>

                    <p>
                        Expires: {new Date(session.expiresAt).toLocaleString()}
                    </p>

                    <button
                        onClick={() => {
                            handleRevoke(session);
                        }}
                    >
                        Revoke
                    </button>
                </div>
            ))}
        </>
    );
}

