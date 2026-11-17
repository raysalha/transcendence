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
import { createGuest, register } from "../api/auth";
import { useAuth } from "../auth/AuthContext";
import { validateUsername } from "../lib/validation";

export default function Register() {
  const navigate = useNavigate();
  const auth = useAuth();

  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [confPassword, setConfPassword] = useState("");
  const [displayName, setName] = useState("");
  const [username, setUsername] = useState("");

  const [loading, setLoading] = useState(false);
  const [guestLoading, setGuestLoading] = useState(false);
  const [error, setError] = useState("");

  async function handleSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();

    setError("");
    setLoading(true);

    try {
      if (password !== confPassword) throw new Error("Passwords do not match");

      const { username: normalizedUsername, error: usernameError } = validateUsername(username);
      if (usernameError) throw new Error(usernameError);

      const result = await register({ displayName, username: normalizedUsername, email, password });

      if (result?.accessToken && result?.sessionId && result?.user) {
        auth.login(result.accessToken, result.sessionId, result.user);
        navigate("/");
      } else {
        navigate("/login");
      }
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
      <AuthHeader title="Create an account" subtitle="Join the party and start your adventure" />

      <Card padding="lg" tone="glass">
        <GoogleButton />

        <div className="my-6 flex items-center gap-3">
          <span className="h-px flex-1 bg-line" />
          <span className="text-xs font-medium uppercase tracking-widest text-ink-faint">or</span>
          <span className="h-px flex-1 bg-line" />
        </div>

        <form onSubmit={handleSubmit} className="space-y-5">
          <AuthInput
            id="name"
            label="Display name"
            placeholder="How friends will see you"
            autoComplete="nickname"
            onChange={(event) => setName(event.target.value)}
          />

          <AuthInput
            id="username"
            label="Username"
            placeholder="lowercase, numbers, underscores"
            autoComplete="username"
            onChange={(event) => setUsername(event.target.value)}
          />

          <AuthInput
            id="email"
            label="Email"
            type="email"
            placeholder="you@example.com"
            autoComplete="email"
            onChange={(event) => setEmail(event.target.value)}
          />

          <AuthInput
            id="password"
            label="Password"
            type="password"
            placeholder="••••••••"
            autoComplete="new-password"
            onChange={(event) => setPassword(event.target.value)}
          />

          <AuthInput
            id="confirmPassword"
            label="Confirm password"
            type="password"
            placeholder="••••••••"
            autoComplete="new-password"
            onChange={(event) => setConfPassword(event.target.value)}
          />

          {error && <Alert variant="danger">{error}</Alert>}

          <Button type="submit" size="lg" fullWidth loading={loading}>
            {loading ? "Creating account..." : "Create account"}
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
        By creating an account, you agree to our Terms &amp; Privacy Policy.
      </p>
    </AuthLayout>
  );
}
