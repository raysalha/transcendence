import { useEffect, useState } from "react";
import { Link, useNavigate } from "react-router-dom";

import { completeGoogleRegistration, register } from "../api/auth";
import { useAuth } from "../auth/AuthContext";
import { useRegistrationFlow } from "../auth/RegistrationFlowContext";
import type { RegisterField, RegisterFormErrors } from "../lib/validation";
import AuthHeader from "../components/AuthHeader";
import AuthLayout from "../components/AuthLayout";
import Alert from "../components/ui/Alert";
import Button from "../components/ui/Button";
import { Card } from "../components/ui/Card";

function readGoogleToken(): string | null {
  const hash = window.location.hash.replace(/^#/, "");
  if (!hash) return null;

  return new URLSearchParams(hash).get("google");
}

const REGISTER_FIELDS: RegisterField[] = [
  "displayName",
  "username",
  "email",
  "password",
  "confirmPassword",
];

// Map backend Zod issue paths back to the matching registration field.
function registrationFieldErrors(error: unknown): RegisterFormErrors {
  const details = (error as { details?: unknown })?.details;

  if (!Array.isArray(details)) return {};

  const errors: RegisterFormErrors = {};

  for (const item of details) {
    const detail = item as { path?: unknown; message?: unknown };
    const field = Array.isArray(detail.path) ? detail.path[0] : undefined;

    if (
      typeof field === "string" &&
      REGISTER_FIELDS.includes(field as RegisterField) &&
      typeof detail.message === "string" &&
      !errors[field as RegisterField]
    ) {
      errors[field as RegisterField] = detail.message;
    }
  }

  return errors;
}

export default function AcceptTerms() {
  const navigate = useNavigate();
  const auth = useAuth();
  const { pendingRegistration, clearFlow } = useRegistrationFlow();

  // Google's callback puts the short-lived handoff token in the URL fragment.
  const [googleToken] = useState(readGoogleToken);
  const [agreed, setAgreed] = useState(false);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState("");

  const flow = googleToken ? "google" : pendingRegistration ? "register" : null;

  useEffect(() => {
    if (googleToken) {
      window.history.replaceState(null, "", window.location.pathname + window.location.search);
    }

    if (!flow) navigate("/", { replace: true });
  }, [flow, googleToken, navigate]);

  async function handleContinue() {
    if (!flow || !agreed) return;

    setError("");
    setLoading(true);

    try {
      if (flow === "google" && googleToken) {
        await completeGoogleRegistration(googleToken);
        clearFlow();
        navigate("/oauth/success");
        return;
      }

      if (flow === "register" && pendingRegistration) {
        const result = await register({ ...pendingRegistration, acceptedLegal: true });

        if (result?.accessToken && result?.sessionId && result?.user) {
          auth.login(result.accessToken, result.sessionId, result.user);
          clearFlow();
          navigate("/");
        } else {
          clearFlow();
          navigate("/login");
        }
        return;
      }

      throw new Error("Your sign-in session expired. Please start again.");
    } catch (error) {
      const message = error instanceof Error ? error.message : "Something went wrong";
      const status = (error as { status?: number }).status;

      // Registration validation/conflict errors belong on the register form,
      // not on the legal acceptance step. Keep the draft so the user can fix it.
      if (flow === "register" && (status === 400 || status === 409)) {
        const fieldErrors = registrationFieldErrors(error);

        navigate("/register", {
          replace: true,
          state: {
            registrationError: Object.keys(fieldErrors).length === 0 ? message : undefined,
            fieldErrors,
          },
        });
        return;
      }

      setError(message);
      setLoading(false);
    }
  }

  return (
    <AuthLayout>
      <AuthHeader
        title="Almost there"
        subtitle={
          flow === "google"
            ? "One last step before finishing with Google"
            : "Please review our legal terms before we continue"
        }
      />

      <Card padding="lg" tone="glass">
        <div className="rounded-xl border border-line-strong bg-surface/70 p-4">
          <div className="flex items-start gap-3">
            <input
              id="accept-legal"
              type="checkbox"
              checked={agreed}
              onChange={(event) => setAgreed(event.target.checked)}
              className="mt-0.5 h-4 w-4 shrink-0 cursor-pointer accent-brand-400"
            />
            <label htmlFor="accept-legal" className="cursor-pointer text-sm leading-relaxed text-ink-soft">
              I have read and agree to the{" "}
              <Link
                to="/terms"
                target="_blank"
                rel="noreferrer"
                className="font-semibold text-brand-300 underline decoration-brand-500/40 underline-offset-2 transition hover:text-brand-200"
              >
                Terms of Service
              </Link>{" "}
              (Terms and Conditions) and the{" "}
              <Link
                to="/privacy"
                target="_blank"
                rel="noreferrer"
                className="font-semibold text-brand-300 underline decoration-brand-500/40 underline-offset-2 transition hover:text-brand-200"
              >
                Privacy Policy
              </Link>
              .
            </label>
          </div>
        </div>

        <p className="mt-4 text-xs text-ink-faint">
          Both documents open in a new tab. Tick the box when you’re done to proceed.
        </p>

        {error && (
          <Alert variant="danger" className="mt-5">
            {error}
          </Alert>
        )}

        <div className="mt-6 space-y-3">
          <Button
            type="button"
            size="lg"
            fullWidth
            disabled={!agreed}
            loading={loading}
            onClick={() => void handleContinue()}
          >
            Continue
          </Button>
          <Button
            type="button"
            variant="ghost"
            size="md"
            fullWidth
            disabled={loading}
            onClick={() => navigate(flow === "google" ? "/login" : "/register")}
          >
            {flow === "google" ? "Back to sign in" : "Back to registration"}
          </Button>
        </div>
      </Card>
    </AuthLayout>
  );
}
