import type { ReactNode } from "react";
import { Link } from "react-router-dom";
import { PageContainer, PageHeader } from "../components/ui/Page";
import { Section } from "../components/ui/Card";

type SettingIcon = "profile" | "friends" | "password" | "shield" | "monitor";

const icons: Record<SettingIcon, ReactNode> = {
  profile: (
    <svg viewBox="0 0 24 24" className="h-5 w-5" fill="none" aria-hidden="true">
      <circle cx="12" cy="8" r="3.4" stroke="currentColor" strokeWidth="1.7" />
      <path d="M5 20c.7-3.6 3.5-5.4 7-5.4s6.3 1.8 7 5.4" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" />
    </svg>
  ),
  friends: (
    <svg viewBox="0 0 24 24" className="h-5 w-5" fill="none" aria-hidden="true">
      <circle cx="9" cy="8" r="3.1" stroke="currentColor" strokeWidth="1.7" />
      <path d="M3.5 19c.6-3 2.8-4.6 5.5-4.6s4.9 1.6 5.5 4.6" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" />
      <path d="M16 5.4a2.9 2.9 0 0 1 0 5.4M17.2 14.8c2 .5 3.2 2 3.6 4.2" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" />
    </svg>
  ),
  password: (
    <svg viewBox="0 0 24 24" className="h-5 w-5" fill="none" aria-hidden="true">
      <circle cx="8" cy="12" r="3.2" stroke="currentColor" strokeWidth="1.7" />
      <path d="M11.2 12H21M17.5 12v3M20 12v2.5" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" />
    </svg>
  ),
  shield: (
    <svg viewBox="0 0 24 24" className="h-5 w-5" fill="none" aria-hidden="true">
      <path d="M12 3 5 6v5.5c0 4.3 2.9 7.6 7 9.5 4.1-1.9 7-5.2 7-9.5V6z" stroke="currentColor" strokeWidth="1.7" strokeLinejoin="round" />
      <path d="m9 11.5 2 2 4-4" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" strokeLinejoin="round" />
    </svg>
  ),
  monitor: (
    <svg viewBox="0 0 24 24" className="h-5 w-5" fill="none" aria-hidden="true">
      <rect x="3" y="4.5" width="18" height="12" rx="2" stroke="currentColor" strokeWidth="1.7" />
      <path d="M9 20h6M12 16.5V20" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" />
    </svg>
  ),
};

function SettingsLink({
  to,
  title,
  description,
  icon,
  accent,
}: {
  to: string;
  title: string;
  description: string;
  icon: SettingIcon;
  accent: string;
}) {
  return (
    <Link
      to={to}
      className="flex items-center gap-4 px-5 py-5 transition hover:bg-surface-raised sm:px-6"
    >
      <span className={`flex h-10 w-10 shrink-0 items-center justify-center rounded-xl ${accent}`}>
        {icons[icon]}
      </span>

      <span className="min-w-0 flex-1">
        <span className="block font-medium text-ink">{title}</span>
        <span className="mt-0.5 block text-sm text-ink-muted">{description}</span>
      </span>

      <span aria-hidden="true" className="text-lg text-ink-faint">
        →
      </span>
    </Link>
  );
}

export default function Settings() {
  return (
    <PageContainer width="4xl">
      <PageHeader
        eyebrow="Account"
        title="Settings"
        description="Manage your profile, friends, and account security in one place."
      />

      <div className="space-y-6">
        <Section
          title="Account"
          description="Your public profile and social connections."
          className="overflow-hidden"
        >
          <div className="divide-y divide-line">
            <SettingsLink
              to="/profile"
              title="Profile"
              description="Update your display name and username."
              icon="profile"
              accent="bg-player-blue/15 text-player-blue"
            />
            <SettingsLink
              to="/friends"
              title="Friends"
              description="Find players, accept requests, and manage your list."
              icon="friends"
              accent="bg-player-green/15 text-player-green"
            />
          </div>
        </Section>

        <Section
          title="Security"
          description="Protect your account and control where you are signed in."
          className="overflow-hidden"
        >
          <div className="divide-y divide-line">
            <SettingsLink
              to="/settings/password"
              title="Password"
              description="Change your password or add one to a Google account."
              icon="password"
              accent="bg-brand-500/15 text-brand-300"
            />
            <SettingsLink
              to="/settings/2fa"
              title="Two-factor authentication"
              description="Add a verification code from your authenticator app."
              icon="shield"
              accent="bg-gold/15 text-gold"
            />
            <SettingsLink
              to="/settings/sessions"
              title="Active sessions"
              description="View and revoke devices signed into your account."
              icon="monitor"
              accent="bg-player-red/15 text-player-red"
            />
          </div>
        </Section>
      </div>
    </PageContainer>
  );
}
