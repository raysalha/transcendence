import AuthLayout from "../components/AuthLayout";
import AuthHeader from "../components/AuthHeader";
import AuthInput from "../components/AuthInput";
import AuthFooter from "../components/AuthFooter";
import GoogleButton from "../components/GoogleButton";
import Alert from "../components/ui/Alert";
import Button from "../components/ui/Button";
import { Card } from "../components/ui/Card";
import { type FormEvent, useState } from "react";
import { useNavigate } from "react-router-dom";
import { createGuest, login } from "../api/auth";
import { useAuth } from "../auth/AuthContext";
import {
  validateEmail,
  validateLoginForm,
  validatePassword,
  type LoginFormErrors,
} from "../lib/validation";

export default function Login() {
  const auth = useAuth();
  const navigate = useNavigate();

  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [fieldErrors, setFieldErrors] = useState<LoginFormErrors>({});

  const [loading, setLoading] = useState(false);
  const [guestLoading, setGuestLoading] = useState(false);
  const [error, setError] = useState("");

  async function handleSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();

    setError("");

    const nextErrors = validateLoginForm({ email, password });
    setFieldErrors(nextErrors);

    if (Object.keys(nextErrors).length > 0) return;

    setLoading(true);

    try {
      const result = await login({ email, password });

      if (result.requiresTwoFactor) {
        navigate("/login/2fa", {
          state: {
            challengeId: result.challengeId,
          },
        });
        return;
      }

      auth.login(result.accessToken, result.sessionId, result.user);
      navigate("/");
    } catch (error) {
      setError(error instanceof Error ? error.message : "Something went wrong");
    } finally {
      setLoading(false);
    }
  }

  async function handleGuest() {
    setError("");
    setGuestLoading(true);

    try {
      const result = await createGuest();
      auth.login(result.accessToken, result.sessionId, result.user);
      navigate("/game");
    } catch (error) {
      setError(error instanceof Error ? error.message : "Could not start a guest session");
    } finally {
      setGuestLoading(false);
    }
  }

  return (
    <AuthLayout>
      <AuthHeader title="Welcome back" subtitle="Sign in to continue to your party" />

      <Card padding="lg" tone="glass">
        <GoogleButton />

        <div className="my-6 flex items-center gap-3">
          <span className="h-px flex-1 bg-line" />
          <span className="text-xs font-medium uppercase tracking-widest text-ink-faint">or</span>
          <span className="h-px flex-1 bg-line" />
        </div>

        <form onSubmit={handleSubmit} className="space-y-5" noValidate>
          <AuthInput
            id="email"
            label="Email"
            type="email"
            placeholder="you@example.com"
            autoComplete="email"
            value={email}
            error={fieldErrors.email}
            onChange={(event) => {
              setEmail(event.target.value);
              setFieldErrors((current) => ({ ...current, email: undefined }));
            }}
            onBlur={() => setFieldErrors((current) => ({ ...current, email: validateEmail(email) ?? undefined }))}
          />

          <AuthInput
            id="password"
            label="Password"
            type="password"
            placeholder="••••••••"
            autoComplete="current-password"
            value={password}
            error={fieldErrors.password}
            onChange={(event) => {
              setPassword(event.target.value);
              setFieldErrors((current) => ({ ...current, password: undefined }));
            }}
            onBlur={() =>
              setFieldErrors((current) => ({ ...current, password: validatePassword(password) ?? undefined }))
            }
          />

          {error && <Alert variant="danger">{error}</Alert>}

          <Button type="submit" size="lg" fullWidth loading={loading}>
            {loading ? "Signing in..." : "Sign in"}
          </Button>
        </form>

        <AuthFooter text="Don't have an account?" linkText="Create one" to="/register" />

        <div className="mt-6 border-t border-line pt-6">
          <Button variant="secondary" size="lg" fullWidth loading={guestLoading} onClick={() => void handleGuest()}>
            Continue as guest
          </Button>
          <p className="mt-3 text-center text-xs text-ink-faint">
            Guests can play local games, join existing rooms, and play solo minigames.
          </p>
        </div>
      </Card>

      <p className="mt-6 text-center text-xs text-ink-faint">
        By continuing, you agree to our Terms &amp; Privacy Policy.
      </p>
    </AuthLayout>
  );
}
