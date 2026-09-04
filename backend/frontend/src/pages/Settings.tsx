import { useEffect, useState } from "react";
import { useAuth } from "../auth/AuthContext";
import { deleteSession, getSessions, logout, Session, setup2FA, verify2FA } from "../api/auth";
import { useNavigate } from "react-router-dom";

export default function Settings() {
    const auth = useAuth();
    const navigate = useNavigate();
    const [sessions, setSessions] = useState<Session[]>([]);

    const [qrCode, setQrCode] = useState<string | null>(null);
    const [secret, setSecret] = useState<string | null>(null);
    const [token, setToken] = useState("");

    async function enable2FA() {
        if (!auth.accessToken) return;

        const result = await setup2FA(
            auth.accessToken,
        );

        setQrCode(result.qrCode);
        setSecret(result.secret);
    }

    async function confirm2FA() {
        if (!auth.accessToken || !secret) {
            return;
        }

        try {
            await verify2FA(
                auth.accessToken,
                secret,
                token,
            );

            alert("2FA enabled!");

            setQrCode(null);
            setSecret(null);
            setToken("");
        } catch {
            alert("Invalid code");
        }
    }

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

            <div>
                <h3>Two-factor authentication</h3>

                <button onClick={enable2FA}>
                    Enable 2FA
                </button>

                {qrCode && (
                    <>
                        <img
                            src={qrCode}
                            alt="2FA QR Code"
                        />

                        <input
                            type="text"
                            placeholder="123456"
                            value={token}
                            onChange={(e) =>
                                setToken(e.target.value)
                            }
                        />

                        <button
                            onClick={confirm2FA}
                        >
                            Verify
                        </button>
                    </>
                )}
            </div>
        </>
    );
}
