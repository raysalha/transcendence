import { useEffect, useState } from "react";
import { useAuth } from "../auth/AuthContext";
import { deleteSession, getSessions, logout, type Session } from "../api/auth";
import { useNavigate } from "react-router-dom";
import Alert from "../components/ui/Alert";
import Badge from "../components/ui/Badge";
import Button from "../components/ui/Button";
import { Card } from "../components/ui/Card";
import { PageContainer, PageHeader } from "../components/ui/Page";
import { EmptyState, LoadingState } from "../components/ui/States";

export default function Sessions() {
  const auth = useAuth();
  const navigate = useNavigate();

  const [sessions, setSessions] = useState<Session[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [revoking, setRevoking] = useState<string | null>(null);

  useEffect(() => {
    if (!auth.accessToken) {
      setLoading(false);
      return;
    }

    let active = true;

    getSessions(auth.accessToken)
      .then((data) => {
        if (active) setSessions(data);
      })
      .catch((err) => {
        if (active) setError(err instanceof Error ? err.message : "Could not load your sessions");
      })
      .finally(() => {
        if (active) setLoading(false);
      });

    return () => {
      active = false;
    };
  }, [auth.accessToken]);

  async function handleRevoke(session: Session) {
    if (!auth.accessToken) return;

    setRevoking(session.id);
    setError("");

    try {
      await deleteSession(session.id, auth.accessToken);

      setSessions((current) => current.filter((item) => item.id !== session.id));

      if (session.id === auth.sessionId) {
        // The session row is already deleted, so a token-authenticated logout
        // would 401. Clearing the cookie and local state is enough.
        await logout();
        auth.logout();
        navigate("/");
      }
    } catch (err) {
      setError(err instanceof Error ? err.message : "Could not revoke this session");
    } finally {
      setRevoking(null);
    }
  }

  return (
    <PageContainer width="4xl">
      <PageHeader
        backTo="/settings"
        backLabel="Back to settings"
        eyebrow="Security"
        title="Active sessions"
        description="Manage the devices currently signed into your account."
      />

      {error && (
        <Alert variant="danger" className="mb-5">
          {error}
        </Alert>
      )}

      {loading ? (
        <Card>
          <LoadingState label="Loading your sessions..." />
        </Card>
      ) : sessions.length === 0 ? (
        <Card>
          <EmptyState icon="⌁" title="No active sessions" description="Sign in on a device and it will appear here." />
        </Card>
      ) : (
        <div className="space-y-4">
          {sessions.map((session) => {
            const isCurrent = session.id === auth.sessionId;

            return (
              <Card key={session.id} tone={isCurrent ? "brand" : "default"}>
                <div className="flex flex-wrap items-start justify-between gap-4">
                  <div className="min-w-0">
                    <div className="flex flex-wrap items-center gap-2">
                      <h2 className="font-semibold text-ink">{session.label ?? "Unnamed session"}</h2>
                      {isCurrent && (
                        <Badge variant="brand" dot>
                          This device
                        </Badge>
                      )}
                    </div>

                    <div className="mt-3 grid gap-1 text-sm text-ink-muted sm:grid-cols-2 sm:gap-x-8">
                      <p>
                        <span className="text-ink-faint">Created:</span> {new Date(session.createdAt).toLocaleString()}
                      </p>
                      <p>
                        <span className="text-ink-faint">Expires:</span> {new Date(session.expiresAt).toLocaleString()}
                      </p>
                    </div>
                  </div>

                  <Button
                    variant="danger"
                    size="sm"
                    loading={revoking === session.id}
                    onClick={() => void handleRevoke(session)}
                  >
                    {isCurrent ? "Log out" : "Revoke"}
                  </Button>
                </div>
              </Card>
            );
          })}
        </div>
      )}
    </PageContainer>
  );
}
