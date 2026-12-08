import { type FormEvent, useState } from "react";
import { useLocation, useNavigate } from "react-router-dom";
import { login2FA } from "../api/auth";
import { useAuth } from "../auth/AuthContext";
import AuthLayout from "../components/AuthLayout";
import AuthHeader from "../components/AuthHeader";
import Alert from "../components/ui/Alert";
import Button from "../components/ui/Button";
import { Card } from "../components/ui/Card";
import Input from "../components/ui/Input";
import { validateTotp } from "../lib/validation";

interface LocationState {
  challengeId?: string;
}

export default function Login2FA() {
  const navigate = useNavigate();
  const location = useLocation();
  const auth = useAuth();

  const { challengeId } = (location.state as LocationState) || {};

  const [token, setToken] = useState("");
  const [tokenError, setTokenError] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [loading, setLoading] = useState(false);

  async function handleSubmit(event: FormEvent) {
    event.preventDefault();

    if (!challengeId) {
      navigate("/login", { replace: true });
      return;
    }

    const nextTokenError = validateTotp(token);
    setTokenError(nextTokenError);

    if (nextTokenError) return;

    setError(null);
    setLoading(true);

    try {
      const result = await login2FA(challengeId, token);

      auth.login(result.accessToken, result.sessionId, result.user);

      navigate("/");
    } catch (error) {
      setError(error instanceof Error ? error.message : "Invalid authentication code");
    } finally {
      setLoading(false);
    }
  }

  return (
    <AuthLayout>
      <AuthHeader title="Two-factor authentication" subtitle="Enter the code from your authenticator app" />

      <Card padding="lg" tone="glass">
        <form onSubmit={handleSubmit} className="space-y-5" noValidate>
          <Input
            id="token"
            label="Verification code"
            type="text"
            inputMode="numeric"
            autoComplete="one-time-code"
            maxLength={6}
            value={token}
            error={tokenError ?? undefined}
            onChange={(event) => {
              setToken(event.target.value.replace(/\D/g, ""));
              setTokenError(null);
            }}
            onBlur={() => setTokenError(validateTotp(token))}
            placeholder="123456"
            autoFocus
            className="text-center font-mono text-2xl tracking-[0.5em]"
          />

          <div className="rounded-xl border border-line bg-canvas-soft px-4 py-3 text-sm text-ink-muted">
            Open your authenticator app and enter the current 6-digit code.
          </div>

          {error && <Alert variant="danger">{error}</Alert>}

          <Button type="submit" size="lg" fullWidth loading={loading} disabled={token.length !== 6}>
            {loading ? "Verifying..." : "Verify"}
          </Button>
        </form>
      </Card>

      <p className="mt-6 text-center text-xs text-ink-faint">Your code refreshes every 30 seconds.</p>
    </AuthLayout>
  );
}
