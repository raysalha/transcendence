import { useEffect, useState } from "react";
import { useAuth } from "../auth/AuthContext";
import { deleteSession, getSessions, logout, Session } from "../api/auth";
import { useNavigate } from "react-router-dom";
import { apiFetch } from "../api/client";
import { QRCodeSVG } from "qrcode.react";

export default function Settings() {
    const auth = useAuth();
    const navigate = useNavigate();
    const [sessions, setSessions] = useState<Session[]>([]);

    const [twoFactorEnabled, setTwoFactorEnabled] = useState(false);
    const [twoFactorUri, setTwoFactorUri] = useState<string | null>(null);
    const [twoFactorCode, setTwoFactorCode] = useState("");

    const SetupTwoFactor = async () => {
        try {
            const data = await apiFetch("/auth/2fa/setup", {
                method: "POST",
                headers: {
                    Authorization: `Bearer ${auth.accessToken}`,
                },
            });

            setTwoFactorUri(data.uri);
        } catch (error) {
            console.error(error);
        }
    };

    const VerifyTwoFactor = async () => {
        try {
            await apiFetch("/auth/2fa/verify-setup", {
                method: "POST",
                headers: {
                    Authorization: `Bearer ${auth.accessToken}`,
                },
                body: JSON.stringify({
                    code: twoFactorCode,
                }),
            });

            setTwoFactorEnabled(true);
            setTwoFactorUri(null);
            setTwoFactorCode("");
        } catch (error) {
            console.error(error);
        }
    };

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

                {!twoFactorEnabled && !twoFactorUri && (
                    <button onClick={SetupTwoFactor}>Enable 2FA</button>
                )}

                {twoFactorUri && !twoFactorEnabled && (
                    <div>
                        <p>Scan this QR code with your authenticator app.</p>

                        <div className="p-4 bg-white">
                            <QRCodeSVG value={twoFactorUri} size={200} />
                        </div>

                        <input
                            type="text"
                            inputMode="numeric"
                            maxLength={6}
                            placeholder="Enter 6-digit code"
                            value={twoFactorCode}
                            onChange={(e) => setTwoFactorCode(e.target.value)}
                        />

                        <button onClick={VerifyTwoFactor}>Verify</button>
                    </div>
                )}

                {twoFactorEnabled && <p>✓ 2FA is enabled</p>}
            </div>
        </>
    );
}
