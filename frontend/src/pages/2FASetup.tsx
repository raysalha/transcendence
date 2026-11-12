import { useEffect, useState } from "react";
import { check2FA, disable2FA, setup2FA, verify2FA } from "../api/auth";
import { apiFetch } from "../api/client";
import { useAuth } from "../auth/AuthContext";

export default function Setup2FA() {
  const auth = useAuth();

  const [qrCode, setQrCode] = useState<string | null>(null);
  const [secret, setSecret] = useState<string | null>(null);
  const [is2FAEnabled, set2FAEnabled] = useState<boolean>(false);
  const [hasPassword, setHasPassword] = useState<boolean>(auth.user?.hasPassword ?? false);
  const [token, setToken] = useState("");

  const [showDisableConfirm, setShowDisableConfirm] = useState(false);
  const [password, setPassword] = useState("");
  const [copiedSecret, setCopiedSecret] = useState(false);

  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");
  const [loading, setLoading] = useState(false);

  useEffect(() => {
    let active = true;

    const loadUser = async () => {
      if (!auth.accessToken) return;

      try {
        const response = await check2FA(auth.accessToken);
        if (active) set2FAEnabled(response.isEnabled);

        // `hasPassword` is normally included in the auth payload, but older
        // sessions may not have it. Fall back to the profile endpoint so the
        // disable form knows whether to ask for a password.
        if (auth.user?.hasPassword === undefined) {
          const profile = await apiFetch("/users/me/profile", {
            headers: {
              Authorization: `Bearer ${auth.accessToken}`,
            },
          });
          if (active) setHasPassword(profile?.hasPassword === true);
        } else if (active) {
          setHasPassword(auth.user.hasPassword === true);
        }
      } catch (err) {
        if (active) setError(err instanceof Error ? err.message : "Failed to load 2FA status");
      }
    };

    loadUser();

    return () => {
      active = false;
    };
  }, [auth.accessToken, auth.user?.hasPassword]);

  useEffect(() => {
    if (!copiedSecret) return;

    const timer = window.setTimeout(() => setCopiedSecret(false), 2000);
    return () => window.clearTimeout(timer);
  }, [copiedSecret]);

  function clearMessages() {
    setError("");
    setNotice("");
  }

  async function enable2FA() {
    if (!auth.accessToken) return;

    clearMessages();
    setLoading(true);

    try {
      const result = await setup2FA(auth.accessToken);

      setQrCode(result.qrCode);
      setSecret(result.secret);
      setToken("");
      setCopiedSecret(false);
    } catch (err) {
      setError(err instanceof Error ? err.message : "Failed to start 2FA setup");
    } finally {
      setLoading(false);
    }
  }

  async function copySecret() {
    if (!secret) return;

    try {
      await navigator.clipboard.writeText(secret);
    } catch {
      // Fallback for browsers where the Clipboard API is unavailable.
      const textarea = document.createElement("textarea");
      textarea.value = secret;
      textarea.style.position = "fixed";
      textarea.style.opacity = "0";
      document.body.appendChild(textarea);
      textarea.select();

      const copied = document.execCommand("copy");
      document.body.removeChild(textarea);

      if (!copied) {
        setError("Could not copy the setup key. Please select it and copy it manually.");
        return;
      }
    }

    setCopiedSecret(true);
  }

  function promptDisable() {
    clearMessages();
    setPassword("");
    setShowDisableConfirm(true);
  }

  function cancelDisable() {
    setShowDisableConfirm(false);
    setPassword("");
  }

  async function disable() {
    if (!auth.accessToken) return;

    if (hasPassword && !password) {
      setError("Enter your account password to disable 2FA.");
      return;
    }

    clearMessages();
    setLoading(true);

    try {
      const result = await disable2FA(auth.accessToken, hasPassword ? password : undefined);

      if (result?.success) {
        set2FAEnabled(false);
        setShowDisableConfirm(false);
        setPassword("");
        setNotice("Two-factor authentication has been disabled.");
      }
    } catch (err) {
      setError(err instanceof Error ? err.message : "Failed to disable 2FA");
    } finally {
      setLoading(false);
    }
  }

  async function confirm2FA() {
    if (!auth.accessToken || !secret) {
      return;
    }

    clearMessages();
    setLoading(true);

    try {
      await verify2FA(auth.accessToken, secret, token);

      setQrCode(null);
      setSecret(null);
      setToken("");
      setCopiedSecret(false);
      set2FAEnabled(true);
      setNotice("Two-factor authentication has been enabled.");
    } catch (err) {
      setError(err instanceof Error ? err.message : "Invalid code");
    } finally {
      setLoading(false);
    }
  }

  return (
    <>
      <div className="min-h-screen bg-zinc-950 text-zinc-100">
        <div className="mx-auto max-w-3xl px-6 py-12">
          <div className="rounded-2xl border border-zinc-800 bg-zinc-900 p-6 shadow-xl">
            <div className="mb-6">
              <h3 className="text-lg font-semibold text-zinc-100">Two-factor authentication</h3>

              <p className="mt-1 text-sm text-zinc-400">
                Add an extra layer of security to your account by requiring a verification code from your authenticator
                app when signing in.
              </p>
            </div>

            {error && (
              <div
                role="alert"
                className="mb-5 rounded-lg border border-red-900 bg-red-950/50 px-4 py-3 text-sm text-red-400"
              >
                {error}
              </div>
            )}

            {notice && (
              <div
                role="status"
                className="mb-5 rounded-lg border border-emerald-900 bg-emerald-950/50 px-4 py-3 text-sm text-emerald-400"
              >
                {notice}
              </div>
            )}

            {is2FAEnabled && (
              <>
                <p className="mb-4 text-sm text-emerald-400">Two-factor authentication is enabled.</p>

                {!showDisableConfirm && (
                  <button
                    onClick={promptDisable}
                    disabled={loading}
                    className="rounded-lg bg-indigo-600 px-4 py-2.5 text-sm font-medium text-white transition hover:bg-indigo-500 focus:outline-none focus:ring-2 focus:ring-indigo-500/50 disabled:cursor-not-allowed disabled:opacity-50"
                  >
                    Disable 2FA
                  </button>
                )}

                {showDisableConfirm && (
                  <div className="mt-4 space-y-4 rounded-xl border border-red-900/70 bg-red-950/20 p-5">
                    <div>
                      <p className="font-medium text-zinc-100">Disable two-factor authentication?</p>
                      <p className="mt-1 text-sm text-zinc-400">
                        This removes the extra protection from your account. You can enable it again later.
                      </p>
                    </div>

                    {hasPassword && (
                      <div>
                        <label htmlFor="disable-2fa-password" className="mb-2 block text-sm font-medium text-zinc-200">
                          Account password
                        </label>

                        <input
                          id="disable-2fa-password"
                          type="password"
                          autoComplete="current-password"
                          placeholder="Enter your password"
                          value={password}
                          onChange={(e) => setPassword(e.target.value)}
                          className="w-full rounded-lg border border-zinc-700 bg-zinc-950 px-4 py-3 text-zinc-100 outline-none transition focus:border-indigo-500 focus:ring-2 focus:ring-indigo-500/20"
                        />
                      </div>
                    )}

                    <div className="flex flex-wrap gap-3">
                      <button
                        onClick={disable}
                        disabled={loading || (hasPassword && password.length === 0)}
                        className="rounded-lg bg-red-600 px-4 py-2.5 text-sm font-semibold text-white transition hover:bg-red-500 disabled:cursor-not-allowed disabled:opacity-50"
                      >
                        {loading ? "Disabling..." : "Yes, disable 2FA"}
                      </button>

                      <button
                        onClick={cancelDisable}
                        disabled={loading}
                        className="rounded-lg border border-zinc-700 px-4 py-2.5 text-sm font-medium text-zinc-200 transition hover:bg-zinc-800 disabled:cursor-not-allowed disabled:opacity-50"
                      >
                        Cancel
                      </button>
                    </div>
                  </div>
                )}
              </>
            )}

            {!is2FAEnabled && (
              <button
                onClick={enable2FA}
                disabled={loading}
                className="rounded-lg bg-indigo-600 px-4 py-2.5 text-sm font-medium text-white transition hover:bg-indigo-500 focus:outline-none focus:ring-2 focus:ring-indigo-500/50 disabled:cursor-not-allowed disabled:opacity-50"
              >
                Enable 2FA
              </button>
            )}

            {qrCode && (
              <div className="mt-6 space-y-5">
                <div className="rounded-xl border border-zinc-800 bg-zinc-950 p-5">
                  <p className="mb-4 text-sm text-zinc-400">
                    Scan this QR code with Google Authenticator, Aegis, Bitwarden, 2FAS, Ente Auth, or another
                    authenticator app.
                  </p>

                  <div className="flex justify-center">
                    <img src={qrCode} alt="2FA QR Code" className="rounded-lg border border-zinc-800 bg-white p-3" />
                  </div>

                  {secret && (
                    <div className="mt-5 border-t border-zinc-800 pt-5">
                      <p className="text-sm text-zinc-400">
                        Can&apos;t scan the QR code? Enter this setup key manually in your authenticator app.
                      </p>

                      <div className="mt-3 flex flex-col gap-2 sm:flex-row sm:items-center">
                        <code className="flex-1 select-all break-all rounded-lg border border-zinc-700 bg-zinc-900 px-4 py-3 font-mono text-sm tracking-wider text-zinc-100">
                          {secret}
                        </code>

                        <button
                          type="button"
                          onClick={copySecret}
                          className="rounded-lg border border-zinc-700 px-4 py-3 text-sm font-medium text-zinc-100 transition hover:bg-zinc-800 focus:outline-none focus:ring-2 focus:ring-indigo-500/50"
                        >
                          {copiedSecret ? "Copied!" : "Copy key"}
                        </button>
                      </div>
                    </div>
                  )}
                </div>

                <div>
                  <label htmlFor="totp-code" className="mb-2 block text-sm font-medium text-zinc-200">
                    Verification code
                  </label>

                  <input
                    id="totp-code"
                    type="text"
                    inputMode="numeric"
                    maxLength={6}
                    placeholder="123456"
                    value={token}
                    onChange={(e) => setToken(e.target.value.replace(/\D/g, ""))}
                    className="w-full rounded-lg border border-zinc-700 bg-zinc-950 px-4 py-3 text-center font-mono text-xl tracking-[0.4em] text-zinc-100 outline-none transition focus:border-indigo-500 focus:ring-2 focus:ring-indigo-500/20"
                  />
                </div>

                <button
                  onClick={confirm2FA}
                  disabled={loading || token.length !== 6}
                  className="w-full rounded-lg bg-emerald-600 px-4 py-3 text-sm font-semibold text-white transition hover:bg-emerald-500 disabled:cursor-not-allowed disabled:opacity-50"
                >
                  {loading ? "Verifying..." : "Verify and Enable 2FA"}
                </button>
              </div>
            )}
          </div>
        </div>
      </div>
    </>
  );
}
