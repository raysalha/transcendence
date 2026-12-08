import { type FormEvent, useState } from "react";
import { Navigate, useNavigate } from "react-router-dom";

import { submitSurvey, type MarioPartyFamiliarity } from "../api/auth";
import { useAuth } from "../auth/AuthContext";
import Alert from "../components/ui/Alert";
import Button from "../components/ui/Button";
import { Card } from "../components/ui/Card";
import { PageContainer, PageHeader } from "../components/ui/Page";
import { validateSurveyForm } from "../lib/validation";

export default function Survey() {
  const { accessToken, user, loading, updateUser } = useAuth();
  const navigate = useNavigate();

  const [marioPartyFamiliarity, setMarioPartyFamiliarity] = useState<MarioPartyFamiliarity | "">("");
  const [is42Student, setIs42Student] = useState<boolean | null>(null);
  const [intraUsername, setIntraUsername] = useState("");
  const [intraError, setIntraError] = useState<string | null>(null);
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState("");

  if (loading) {
    return (
      <PageContainer className="flex flex-1 items-center justify-center">
        <p className="text-ink-muted">Loading…</p>
      </PageContainer>
    );
  }

  if (!accessToken || !user) {
    return <Navigate to="/login" replace />;
  }

  if (user.surveyCompleted) {
    return <Navigate to="/" replace />;
  }

  async function handleSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setError("");

    const nextErrors = validateSurveyForm({
      marioPartyFamiliarity,
      is42Student,
      intraUsername,
    });

    setIntraError(nextErrors.intraUsername ?? null);

    if (nextErrors.general) {
      setError(nextErrors.general);
      return;
    }

    // The validator above guarantees both answers are present.
    if (!marioPartyFamiliarity || is42Student === null) return;

    setSubmitting(true);
    try {
      const result = await submitSurvey(
        {
          marioPartyFamiliarity,
          is42Student,
          intraUsername: is42Student ? intraUsername.trim() : undefined,
        },
        accessToken as string,
      );

      if (result?.user) {
        updateUser(result.user);
      } else {
        updateUser({ surveyCompleted: true });
      }

      sessionStorage.removeItem("surveyDeferred");
      navigate("/", { replace: true });
    } catch (e) {
      setError(e instanceof Error ? e.message : "Failed to save survey");
    } finally {
      setSubmitting(false);
    }
  }

  function handleSkip() {
    sessionStorage.setItem("surveyDeferred", "true");
    navigate("/", { replace: true });
  }

  const radioClass =
    "flex cursor-pointer items-start gap-3 rounded-xl border border-line bg-canvas-soft px-4 py-3 transition hover:border-brand-500/40";

  return (
    <PageContainer>
      <PageHeader
        eyebrow="Welcome"
        title="Quick survey"
        description="Help us learn a bit about you. You can skip this for now and answer later from the home page."
      />

      <Card padding="lg" tone="glass" className="mt-6 max-w-2xl">
        <form onSubmit={handleSubmit} className="space-y-8">
          <fieldset className="space-y-3">
            <legend className="text-base font-semibold text-ink">Have you heard of Mario Party before?</legend>

            <label className={radioClass}>
              <input
                type="radio"
                name="marioParty"
                className="mt-1"
                checked={marioPartyFamiliarity === "played"}
                onChange={() => setMarioPartyFamiliarity("played")}
              />
              <span className="text-ink-soft">Yes, I have played it</span>
            </label>

            <label className={radioClass}>
              <input
                type="radio"
                name="marioParty"
                className="mt-1"
                checked={marioPartyFamiliarity === "heard_not_played"}
                onChange={() => setMarioPartyFamiliarity("heard_not_played")}
              />
              <span className="text-ink-soft">Yes, but I have not played it</span>
            </label>

            <label className={radioClass}>
              <input
                type="radio"
                name="marioParty"
                className="mt-1"
                checked={marioPartyFamiliarity === "never"}
                onChange={() => setMarioPartyFamiliarity("never")}
              />
              <span className="text-ink-soft">No, never heard of it</span>
            </label>
          </fieldset>

          <fieldset className="space-y-3">
            <legend className="text-base font-semibold text-ink">Are you a 42 network student?</legend>

            <label className={radioClass}>
              <input
                type="radio"
                name="is42"
                className="mt-1"
                checked={is42Student === true}
                onChange={() => setIs42Student(true)}
              />
              <span className="text-ink-soft">Yes</span>
            </label>

            <label className={radioClass}>
              <input
                type="radio"
                name="is42"
                className="mt-1"
                checked={is42Student === false}
                onChange={() => setIs42Student(false)}
              />
              <span className="text-ink-soft">No</span>
            </label>

            {is42Student === true && (
              <div className="pt-2">
                <label htmlFor="intra" className="mb-2 block text-sm font-medium text-ink-soft">
                  Intra username
                </label>
                <input
                  id="intra"
                  type="text"
                  value={intraUsername}
                  onChange={(e) => {
                    setIntraUsername(e.target.value);
                    setIntraError(null);
                  }}
                  onBlur={() => {
                    if (is42Student && !intraUsername.trim()) {
                      setIntraError("Intra username is required");
                    }
                  }}
                  placeholder="Your intra login"
                  className="w-full rounded-xl border border-line bg-canvas-soft px-4 py-3 text-ink outline-none transition focus:border-brand-500/60"
                  maxLength={64}
                  aria-invalid={intraError ? true : undefined}
                  aria-describedby={intraError ? "intra-error" : undefined}
                />
                {intraError && (
                  <p id="intra-error" className="mt-1.5 text-xs text-red-400">
                    {intraError}
                  </p>
                )}
              </div>
            )}
          </fieldset>

          {error && <Alert variant="danger">{error}</Alert>}

          <div className="flex flex-wrap gap-3">
            <Button type="submit" size="lg" loading={submitting}>
              {submitting ? "Saving…" : "Submit survey"}
            </Button>
            <Button type="button" variant="secondary" size="lg" onClick={handleSkip} disabled={submitting}>
              Skip for now
            </Button>
          </div>
        </form>
      </Card>
    </PageContainer>
  );
}
