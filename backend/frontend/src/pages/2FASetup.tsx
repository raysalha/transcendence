import { useState } from "react";
import { setup2FA, verify2FA } from "../api/auth";
import { useAuth } from "../auth/AuthContext";

export default function Setup2FA() {
    const auth = useAuth();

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

    return (
        <>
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
