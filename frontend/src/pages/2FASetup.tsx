import { useEffect, useState } from "react";
import { check2FA, disable2FA, setup2FA, verify2FA } from "../api/auth";
import { getMyProfile } from "../api/users";
import { useAuth } from "../auth/AuthContext";
import Alert from "../components/ui/Alert";
import Badge from "../components/ui/Badge";
import Button from "../components/ui/Button";
import { Card } from "../components/ui/Card";
import Input from "../components/ui/Input";
import Modal from "../components/ui/Modal";
import { PageContainer, PageHeader } from "../components/ui/Page";
import { LoadingState } from "../components/ui/States";
import { validateTotp } from "../lib/validation";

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
  const [tokenError, setTokenError] = useState<string | null>(null);
  const [passwordError, setPasswordError] = useState<string | null>(null);

  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");
  const [loading, setLoading] = useState(false);
  const [checking, setChecking] = useState(true);

  useEffect(() => {
    let active = true;

    const loadUser = async () => {
      const token = auth.getAccessToken();
      if (!token) {
        setChecking(false);
        return;
      }

      try {
        const response = await check2FA(token);
        if (active) set2FAEnabled(response.isEnabled);

        // `hasPassword` is normally included in the auth payload, but older
        // sessions may not have it. Fall back to the profile endpoint so the
        // disable form knows whether to ask for a password.
        if (auth.user?.hasPassword === undefined) {
          const profile = await getMyProfile(token);
          if (active) setHasPassword(profile?.hasPassword === true);
        } else if (active) {
          setHasPassword(auth.user.hasPassword === true);
        }
      } catch (err) {
        if (active) setError(err instanceof Error ? err.message : "Failed to load 2FA status");
      } finally {
        if (active) setChecking(false);
      }
    };

    loadUser();

    return () => {
      active = false;
    };
  }, [auth.getAccessToken, auth.user?.hasPassword]);

  useEffect(() => {
    if (!copiedSecret) return;

    const timer = window.setTimeout(() => setCopiedSecret(false), 2000);
    return () => window.clearTimeout(timer);
  }, [copiedSecret]);

  function clearMessages() {
    setError("");
    setNotice("");
    setTokenError(null);
    setPasswordError(null);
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
    setPasswordError(null);
  }

  async function disable() {
    if (!auth.accessToken) return;

    if (hasPassword && !password) {
      setPasswordError("Enter your account password to disable 2FA.");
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

    const nextTokenError = validateTotp(token);
    setTokenError(nextTokenError);

    if (nextTokenError) return;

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
    <PageContainer width="3xl">
      <PageHeader
        backTo="/settings"
        backLabel="Back to settings"
        eyebrow="Security"
        title="Two-factor authentication"
        description="Add an extra layer of security by requiring a code from your authenticator app when signing in."
      />

      <div className="mb-5 space-y-3">
        {error && <Alert variant="danger">{error}</Alert>}
        {notice && <Alert variant="success">{notice}</Alert>}
      </div>

      <Card padding="lg">
        <div className="flex flex-wrap items-start justify-between gap-4">
          <div>
            <h2 className="text-lg font-semibold text-ink">Authenticator app</h2>
            <p className="mt-1 text-sm text-ink-muted">
              Use Google Authenticator, Aegis, Bitwarden, 2FAS, Ente Auth, or another TOTP app.
            </p>
          </div>

          <Badge variant={is2FAEnabled ? "success" : "neutral"} dot>
            {is2FAEnabled ? "Enabled" : "Not enabled"}
          </Badge>
        </div>

        {checking ? (
          <LoadingState label="Checking 2FA status..." />
        ) : is2FAEnabled ? (
          <div className="mt-6 flex flex-col gap-4 rounded-xl border border-emerald-500/20 bg-emerald-500/5 p-5 sm:flex-row sm:items-center sm:justify-between">
            <div>
              <p className="font-medium text-emerald-200">Two-factor authentication is on.</p>
              <p className="mt-1 text-sm text-ink-muted">
                You will need your authenticator app the next time you sign in.
              </p>
            </div>

            <Button variant="danger" onClick={promptDisable} disabled={loading}>
              Disable 2FA
            </Button>
          </div>
        ) : qrCode ? (
          <div className="mt-6 space-y-5">
            <div className="rounded-xl border border-line bg-canvas-soft p-5">
              <p className="mb-4 text-sm text-ink-muted">Scan this QR code with your authenticator app.</p>

              <div className="flex justify-center">
                <img src={qrCode} alt="2FA QR Code" className="rounded-xl border border-line bg-white p-3" />
              </div>

              {secret && (
                <div className="mt-5 border-t border-line pt-5">
                  <p className="text-sm text-ink-muted">
                    Can&apos;t scan the QR code? Enter this setup key manually instead.
                  </p>

                  <div className="mt-3 flex flex-col gap-2 sm:flex-row sm:items-center">
                    <code className="flex-1 select-all break-all rounded-xl border border-line bg-surface px-4 py-3 font-mono text-sm tracking-wider text-ink">
                      {secret}
                    </code>

                    <Button variant="secondary" onClick={copySecret}>
                      {copiedSecret ? "Copied!" : "Copy key"}
                    </Button>
                  </div>
                </div>
              )}
            </div>

            <Input
              id="totp-code"
              label="Verification code"
              type="text"
              inputMode="numeric"
              maxLength={6}
              placeholder="123456"
              value={token}
              error={tokenError ?? undefined}
              onChange={(event) => {
                setToken(event.target.value.replace(/\D/g, ""));
                setTokenError(null);
              }}
              onBlur={() => setTokenError(validateTotp(token))}
              className="text-center font-mono text-xl tracking-[0.35em]"
            />

            <Button
              variant="success"
              size="lg"
              fullWidth
              loading={loading}
              disabled={token.length !== 6}
              onClick={() => void confirm2FA()}
            >
              {loading ? "Verifying..." : "Verify and enable 2FA"}
            </Button>
          </div>
        ) : (
          <div className="mt-6 rounded-xl border border-line bg-canvas-soft p-5">
            <p className="text-sm text-ink-muted">
              When enabled, you will enter a 6-digit code from your authenticator app after your password.
            </p>
            <Button className="mt-4" onClick={() => void enable2FA()} loading={loading}>
              Enable 2FA
            </Button>
          </div>
        )}
      </Card>

      <Modal
        open={showDisableConfirm}
        onClose={cancelDisable}
        danger
        title="Disable two-factor authentication?"
        description="This removes the extra protection from your account. You can enable it again later."
        footer={
          <>
            <Button variant="secondary" onClick={cancelDisable} disabled={loading}>
              Cancel
            </Button>
            <Button
              variant="danger"
              onClick={() => void disable()}
              loading={loading}
              disabled={hasPassword && password.length === 0}
            >
              {loading ? "Disabling..." : "Yes, disable 2FA"}
            </Button>
          </>
        }
      >
        <div className="space-y-4">
          {hasPassword && (
            <Input
              id="disable-2fa-password"
              label="Account password"
              type="password"
              autoComplete="current-password"
              placeholder="Enter your password"
              value={password}
              error={passwordError ?? undefined}
              onChange={(event) => {
                setPassword(event.target.value);
                setPasswordError(null);
              }}
              onBlur={() => {
                if (hasPassword && !password) {
                  setPasswordError("Enter your account password to disable 2FA.");
                }
              }}
            />
          )}

          {error && <Alert variant="danger">{error}</Alert>}
        </div>
      </Modal>
    </PageContainer>
  );
}
