import { useCallback, useEffect, useState } from "react";
import { Navigate } from "react-router-dom";

import { getSurveyResults, type SurveyChartData, type SurveyResults } from "../api/auth";
import { useAuth } from "../auth/AuthContext";
import { ButtonLink } from "../components/ui/Button";
import { Card } from "../components/ui/Card";
import { PageContainer, PageHeader } from "../components/ui/Page";
import { EmptyState, LoadingState } from "../components/ui/States";

const COLORS = ["#4f8cff", "#ffcc4d", "#ff6b6b", "#4cd964", "#b084ff", "#94a3b8"];

// Render a simple SVG pie chart from label/value counts.
function PieChart({ data, labels }: { data: SurveyChartData; labels: Record<string, string> }) {
  const entries = Object.entries(data);
  const total = entries.reduce((sum, [, v]) => sum + v, 0);

  if (total <= 0) {
    return <p className="text-sm text-ink-muted">No responses yet.</p>;
  }

  let cumulative = 0;
  const slices = entries.map(([key, value], i) => {
    const start = cumulative / total;
    cumulative += value;
    const end = cumulative / total;
    const large = end - start > 0.5 ? 1 : 0;

    // Convert the slice's cumulative share into an SVG arc.
    const a0 = 2 * Math.PI * start - Math.PI / 2;
    const a1 = 2 * Math.PI * end - Math.PI / 2;
    const x0 = 50 + 40 * Math.cos(a0);
    const y0 = 50 + 40 * Math.sin(a0);
    const x1 = 50 + 40 * Math.cos(a1);
    const y1 = 50 + 40 * Math.sin(a1);

    if (value === total) {
      return <circle key={key} cx="50" cy="50" r="40" fill={COLORS[i % COLORS.length]} />;
    }

    const d = `M 50 50 L ${x0} ${y0} A 40 40 0 ${large} 1 ${x1} ${y1} Z`;
    return <path key={key} d={d} fill={COLORS[i % COLORS.length]} />;
  });

  return (
    <div className="flex flex-col items-center gap-4 sm:flex-row sm:items-start">
      <svg viewBox="0 0 100 100" className="h-48 w-48 shrink-0" aria-label="Pie chart">
        {slices}
      </svg>
      <ul className="space-y-2 text-sm">
        {entries.map(([key, value], i) => (
          <li key={key} className="flex items-center gap-2 text-ink-soft">
            <span className="inline-block h-3 w-3 rounded-sm" style={{ backgroundColor: COLORS[i % COLORS.length] }} />
            <span>
              {labels[key] ?? key}: <strong className="text-ink">{value}</strong>
              {total > 0 ? ` (${Math.round((value / total) * 100)}%)` : ""}
            </span>
          </li>
        ))}
      </ul>
    </div>
  );
}

export default function AdminSurvey() {
  const { accessToken, getAccessToken, user, loading } = useAuth();
  const [data, setData] = useState<SurveyResults | null>(null);
  const [error, setError] = useState("");
  const [fetching, setFetching] = useState(true);

  const loadResults = useCallback(async () => {
    const token = getAccessToken();
    if (!token || !user?.isAdmin) {
      setFetching(false);
      return;
    }

    setFetching(true);
    setError("");

    try {
      const res = await getSurveyResults(token);
      setData(res);
    } catch (e) {
      setError(e instanceof Error ? e.message : "Failed to load results");
    } finally {
      setFetching(false);
    }
  }, [getAccessToken, user?.isAdmin]);

  useEffect(() => {
    void loadResults();
  }, [loadResults]);

  if (loading || fetching) {
    return (
      <PageContainer className="flex flex-1 items-center">
        <LoadingState label="Loading survey results..." className="w-full" />
      </PageContainer>
    );
  }

  if (!accessToken || !user) {
    return <Navigate to="/login" replace />;
  }

  if (!user.isAdmin) {
    return (
      <PageContainer>
        <EmptyState icon="⛔" title="Access denied" description="This page is only available to admins." />
      </PageContainer>
    );
  }

  if (error) {
    return (
      <PageContainer>
        <EmptyState icon="⚠️" title="Could not load results" description={error} />
      </PageContainer>
    );
  }

  const marioLabels = {
    played: "Yes, I have played it",
    heard_not_played: "Yes, but I have not played it",
    never: "No, never heard of it",
    unanswered: "Unanswered",
  };

  const ftLabels = {
    yes: "Yes, 42 student",
    no: "No, not a 42 student",
    unanswered: "Unanswered",
  };

  const dash = data?.dashboard ?? {};

  const statCards: Array<{ label: string; value: number | string; hint?: string }> = [
    { label: "Online now", value: dash.onlineUsers ?? 0, hint: "Connected users (sockets)" },
    { label: "In game", value: dash.inGameUsers ?? 0, hint: "Attached to game server" },
    { label: "Total users", value: data?.totals?.users ?? 0 },
    { label: "Surveys completed", value: data?.totals?.completed ?? 0 },
    { label: "New users (24h)", value: dash.usersLast24h ?? 0 },
    { label: "New users (7d)", value: dash.usersLast7d ?? 0 },
    { label: "Matches played", value: dash.matchesTotal ?? 0 },
    { label: "Minigame results", value: dash.minigameResultsTotal ?? 0 },
    { label: "Active sessions", value: dash.activeSessions ?? 0, hint: "Non-expired refresh tokens" },
    { label: "Friendships", value: dash.friendshipsAccepted ?? 0, hint: "Accepted pairs" },
    { label: "Pending requests", value: dash.friendRequestsPending ?? 0 },
    { label: "Messages sent", value: dash.messagesTotal ?? 0 },
  ];

  return (
    <PageContainer>
      <PageHeader
        eyebrow="Admin"
        title="Admin dashboard"
        description={`Survey results and live analytics · ${data?.totals?.users ?? 0} users total`}
      />

      <div className="mt-6 grid gap-4 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4">
        {statCards.map((s) => (
          <Card key={s.label} padding="md" tone="glass">
            <p className="text-xs font-semibold uppercase tracking-wide text-ink-muted">{s.label}</p>
            <p className="mt-2 text-2xl font-bold text-ink">{s.value}</p>
            {s.hint && <p className="mt-1 text-xs text-ink-faint">{s.hint}</p>}
          </Card>
        ))}
      </div>

      <div className="mt-6 grid gap-6 lg:grid-cols-2">
        <Card padding="lg" tone="glass">
          <h2 className="mb-4 text-lg font-semibold text-ink">Have you heard of Mario Party before?</h2>
          <PieChart data={data?.charts?.marioParty ?? {}} labels={marioLabels} />
        </Card>

        <Card padding="lg" tone="glass">
          <h2 className="mb-4 text-lg font-semibold text-ink">Are you a 42 network student?</h2>
          <PieChart data={data?.charts?.fortyTwo ?? {}} labels={ftLabels} />
        </Card>
      </div>

      <Card padding="lg" tone="glass" className="mt-6 overflow-x-auto">
        <h2 className="mb-4 text-lg font-semibold text-ink">Responses</h2>
        <table className="min-w-full text-left text-sm">
          <thead className="text-ink-muted">
            <tr>
              <th className="px-3 py-2">User</th>
              <th className="px-3 py-2">Completed</th>
              <th className="px-3 py-2">Mario Party</th>
              <th className="px-3 py-2">42 student</th>
              <th className="px-3 py-2">Intra</th>
              <th className="px-3 py-2">Profile</th>
            </tr>
          </thead>
          <tbody className="text-ink-soft">
            {(data?.users ?? []).map((u) => (
              <tr key={u.id} className="border-t border-line/60">
                <td className="px-3 py-2">{u.displayName || u.username}</td>
                <td className="px-3 py-2">{u.surveyCompleted ? "Yes" : "No"}</td>
                <td className="px-3 py-2">{marioLabels[u.marioPartyFamiliarity as keyof typeof marioLabels] ?? "—"}</td>
                <td className="px-3 py-2">{u.is42Student === true ? "Yes" : u.is42Student === false ? "No" : "—"}</td>
                <td className="px-3 py-2">{u.intraUsername || "—"}</td>
                <td className="px-3 py-2">
                  <ButtonLink to={`/profile/${u.username}`} variant="secondary" size="sm">
                    View profile
                  </ButtonLink>
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </Card>
    </PageContainer>
  );
}
