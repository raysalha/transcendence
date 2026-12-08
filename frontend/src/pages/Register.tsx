import AuthLayout from "../components/AuthLayout";
import AuthHeader from "../components/AuthHeader";
import AuthInput from "../components/AuthInput";
import AuthFooter from "../components/AuthFooter";
import GoogleButton from "../components/GoogleButton";
import Alert from "../components/ui/Alert";
import Button from "../components/ui/Button";
import { Card } from "../components/ui/Card";
import { type FormEvent, useState } from "react";
import { useLocation, useNavigate } from "react-router-dom";
import { createGuest } from "../api/auth";
import { useAuth } from "../auth/AuthContext";
import { useRegistrationFlow } from "../auth/RegistrationFlowContext";
import {
  normalizeEmail,
  validateDisplayName,
  validateEmail,
  validateNewPassword,
  validateRegisterForm,
  validateUsername,
  type RegisterField,
  type RegisterFormErrors,
} from "../lib/validation";

interface RegisterLocationState {
  registrationError?: string;
  fieldErrors?: RegisterFormErrors;
}

export default function Register() {
  const navigate = useNavigate();
  const location = useLocation();
  const auth = useAuth();
  const { pendingRegistration, startRegistration } = useRegistrationFlow();

  const draft = pendingRegistration;
  const incomingState = location.state as RegisterLocationState | null;

  const [email, setEmail] = useState(draft?.email ?? "");
  const [password, setPassword] = useState(draft?.password ?? "");
  const [confPassword, setConfPassword] = useState(draft?.password ?? "");
  const [displayName, setName] = useState(draft?.displayName ?? "");
  const [username, setUsername] = useState(draft?.username ?? "");

  const [guestLoading, setGuestLoading] = useState(false);
  const [error, setError] = useState(incomingState?.registrationError ?? "");
  const [fieldErrors, setFieldErrors] = useState<RegisterFormErrors>(incomingState?.fieldErrors ?? {});

  function clearFieldError(field: RegisterField) {
    setFieldErrors((current) => ({ ...current, [field]: undefined }));
    setError("");
  }

  function handleSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();

    setError("");

    const nextErrors = validateRegisterForm({
      displayName,
      username,
      email,
      password,
      confirmPassword: confPassword,
    });

    setFieldErrors(nextErrors);

    if (Object.keys(nextErrors).length > 0) return;

    const { username: normalizedUsername } = validateUsername(username);

    startRegistration({
      displayName: displayName.trim(),
      username: normalizedUsername,
      email: normalizeEmail(email),
      password,
    });
    navigate("/accept-terms");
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
      <AuthHeader title="Create an account" subtitle="Join the party and start your adventure" />

      <Card padding="lg" tone="glass">
        <GoogleButton />

        <div className="my-6 flex items-center gap-3">
          <span className="h-px flex-1 bg-line" />
          <span className="text-xs font-medium uppercase tracking-widest text-ink-faint">or</span>
          <span className="h-px flex-1 bg-line" />
        </div>

        <form onSubmit={handleSubmit} className="space-y-5" noValidate>
          <AuthInput
            id="name"
            label="Display name"
            placeholder="How friends will see you"
            autoComplete="nickname"
            value={displayName}
            maxLength={50}
            error={fieldErrors.displayName}
            onChange={(event) => {
              setName(event.target.value);
              clearFieldError("displayName");
            }}
            onBlur={() =>
              setFieldErrors((current) => ({
                ...current,
                displayName: validateDisplayName(displayName) ?? undefined,
              }))
            }
          />

          <AuthInput
            id="username"
            label="Username"
            placeholder="lowercase, numbers, underscores"
            autoComplete="username"
            value={username}
            maxLength={32}
            error={fieldErrors.username}
            onChange={(event) => {
              setUsername(event.target.value);
              clearFieldError("username");
            }}
            onBlur={() =>
              setFieldErrors((current) => ({
                ...current,
                username: validateUsername(username).error ?? undefined,
              }))
            }
          />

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
              clearFieldError("email");
            }}
            onBlur={() =>
              setFieldErrors((current) => ({ ...current, email: validateEmail(email) ?? undefined }))
            }
          />

          <AuthInput
            id="password"
            label="Password"
            type="password"
            placeholder="At least 8 characters"
            autoComplete="new-password"
            value={password}
            error={fieldErrors.password}
            onChange={(event) => {
              setPassword(event.target.value);
              setFieldErrors((current) => ({ ...current, password: undefined, confirmPassword: undefined }));
              setError("");
            }}
            onBlur={() =>
              setFieldErrors((current) => ({
                ...current,
                password: validateNewPassword(password) ?? undefined,
              }))
            }
          />

          <AuthInput
            id="confirmPassword"
            label="Confirm password"
            type="password"
            placeholder="••••••••"
            autoComplete="new-password"
            value={confPassword}
            error={fieldErrors.confirmPassword}
            onChange={(event) => {
              setConfPassword(event.target.value);
              clearFieldError("confirmPassword");
            }}
            onBlur={() =>
              setFieldErrors((current) => ({
                ...current,
                confirmPassword: !confPassword
                  ? "Please confirm your password"
                  : confPassword !== password
                    ? "Passwords do not match"
                    : undefined,
              }))
            }
          />

          {error && <Alert variant="danger">{error}</Alert>}

          <Button type="submit" size="lg" fullWidth>
            Create account
          </Button>
        </form>

        <AuthFooter text="Already have an account?" linkText="Sign in" to="/login" />

        <div className="mt-6 border-t border-line pt-6">
          <Button variant="secondary" size="lg" fullWidth loading={guestLoading} onClick={() => void handleGuest()}>
            Play as guest instead
          </Button>
          <p className="mt-3 text-center text-xs text-ink-faint">
            Guests can play local games, join existing rooms, and play solo minigames.
          </p>
        </div>
      </Card>

      <p className="mt-6 text-center text-xs text-ink-faint">
        On the next step you’ll review and accept our Terms &amp; Privacy Policy.
      </p>
    </AuthLayout>
  );
}
