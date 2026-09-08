import { useEffect, useState } from "react";
import { check2FA, disable2FA, setup2FA, verify2FA } from "../api/auth";
import { useAuth } from "../auth/AuthContext";

export default function Setup2FA() {
    const auth = useAuth();

    const [qrCode, setQrCode] = useState<string | null>(null);
    const [secret, setSecret] = useState<string | null>(null);
    const [is2FAEnabled, set2FAEnabled] = useState<boolean>(false);
    const [token, setToken] = useState("");

    useEffect(() => {
        const loadUser = async () => {
            if (!auth.accessToken) return;
            const response = await check2FA(auth.accessToken);
            set2FAEnabled(response.isEnabled);
        };

        loadUser();
    }, [auth.accessToken]);

    async function enable2FA() {
        if (!auth.accessToken) return;

        const result = await setup2FA(auth.accessToken);

        setQrCode(result.qrCode);
        setSecret(result.secret);
    }

    async function disable() {
        if (!auth.accessToken) return;

        const result = await disable2FA(auth.accessToken);
        if (result.success)
            set2FAEnabled(false);
    }

    async function confirm2FA() {
        if (!auth.accessToken || !secret) {
            return;
        }

        try {
            await verify2FA(auth.accessToken, secret, token);

            alert("2FA enabled!");

            setQrCode(null);
            setSecret(null);
            setToken("");
            set2FAEnabled(true);
        } catch {
            alert("Invalid code");
        }
    }

    return (
        <>
            <div className="min-h-screen bg-zinc-950 text-zinc-100">
                <div className="mx-auto max-w-3xl px-6 py-12">
                    <div className="rounded-2xl border border-zinc-800 bg-zinc-900 p-6 shadow-xl">
                        <div className="mb-6">
                            <h3 className="text-lg font-semibold text-zinc-100">
                                Two-factor authentication
                            </h3>

                            <p className="mt-1 text-sm text-zinc-400">
                                Add an extra layer of security to your account
                                by requiring a verification code from your
                                authenticator app when signing in.
                            </p>
                        </div>
                        {is2FAEnabled && (
                            <button
                                onClick={disable}
                                className="rounded-lg bg-indigo-600 px-4 py-2.5 text-sm font-medium text-white transition hover:bg-indigo-500 focus:outline-none focus:ring-2 focus:ring-indigo-500/50"
                            >
                                Disable 2FA
                            </button>
                        )}
                        {!is2FAEnabled && (
                            <button
                                onClick={enable2FA}
                                className="rounded-lg bg-indigo-600 px-4 py-2.5 text-sm font-medium text-white transition hover:bg-indigo-500 focus:outline-none focus:ring-2 focus:ring-indigo-500/50"
                            >
                                Enable 2FA
                            </button>
                        )}

                        {qrCode && (
                            <div className="space-y-5">
                                <div className="rounded-xl border border-zinc-800 bg-zinc-950 p-5">
                                    <p className="mb-4 text-sm text-zinc-400">
                                        Scan this QR code with Google
                                        Authenticator, Aegis, Bitwarden, 2FAS,
                                        Ente Auth, or another authenticator app.
                                    </p>

                                    <div className="flex justify-center">
                                        <img
                                            src={qrCode}
                                            alt="2FA QR Code"
                                            className="rounded-lg border border-zinc-800 bg-white p-3"
                                        />
                                    </div>
                                </div>

                                <div>
                                    <label
                                        htmlFor="totp-code"
                                        className="mb-2 block text-sm font-medium text-zinc-200"
                                    >
                                        Verification code
                                    </label>

                                    <input
                                        id="totp-code"
                                        type="text"
                                        inputMode="numeric"
                                        maxLength={6}
                                        placeholder="123456"
                                        value={token}
                                        onChange={(e) =>
                                            setToken(
                                                e.target.value.replace(
                                                    /\D/g,
                                                    ""
                                                )
                                            )
                                        }
                                        className="w-full rounded-lg border border-zinc-700 bg-zinc-950 px-4 py-3 text-center font-mono text-xl tracking-[0.4em] text-zinc-100 outline-none transition focus:border-indigo-500 focus:ring-2 focus:ring-indigo-500/20"
                                    />
                                </div>

                                <button
                                    onClick={confirm2FA}
                                    disabled={token.length !== 6}
                                    className="w-full rounded-lg bg-emerald-600 px-4 py-3 text-sm font-semibold text-white transition hover:bg-emerald-500 disabled:cursor-not-allowed disabled:opacity-50"
                                >
                                    Verify and Enable 2FA
                                </button>
                            </div>
                        )}
                    </div>
                </div>
            </div>
        </>
    );
}

