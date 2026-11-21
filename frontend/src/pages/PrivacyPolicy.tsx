import { Link } from "react-router-dom";

import LegalPage, { type LegalSection } from "../components/LegalPage";

const sections: LegalSection[] = [
  {
    title: "Who We Are",
    paragraphs: [
      "This Privacy Policy explains how ft_transcendence handles personal data. The Service is an educational web application created for the 42 curriculum and is operated by the project contributors. It is not a commercial service.",
      "This policy applies to the website, the React frontend, the backend API, the Godot game, and related features such as chat, friends, leaderboards, and surveys.",
    ],
  },
  {
    title: "Data We Collect",
    paragraphs: [
      "We only collect data needed to run and secure the Service. Depending on how you use it, this may include:",
    ],
    bullets: [
      "Account details: email address, username, display name, and password hash. Passwords are never stored in plain text.",
      "Sign-in details: Google account ID and profile picture when you choose Google sign-in, plus two-factor authentication secret when enabled.",
      "Session and security data: refresh tokens, session labels, creation and expiry times, and request information such as IP address and user agent where available.",
      "Game data: friends, chat messages, match results, and in-game statistics.",
      "Survey data: Mario Party familiarity, 42 student status, and optional intra username.",
      "Guest data: a temporary generated username, display name, and session data. Guest rows are deleted on logout or session expiry.",
    ],
  },
  {
    title: "How We Use Your Data",
    paragraphs: ["We use this data to:"],
    bullets: [
      "authenticate you and keep you signed in securely;",
      "create and restore game sessions, including online rooms and reconnects;",
      "show profiles, avatars, friends, messages, and leaderboards;",
      "store and display survey responses in the admin dashboard;",
      "prevent abuse, investigate security issues, and enforce our Terms of Service;",
      "meet legal or platform requirements where applicable.",
    ],
  },
  {
    title: "Cookies and Local Storage",
    paragraphs: [
      "This site uses cookies btw — specifically one essential refresh cookie that lets you stay signed in without re-entering your password. The cookie is set with HttpOnly, Secure in production, and SameSite=Lax where supported.",
      "We do not use advertising cookies, tracking pixels, or third-party analytics cookies. The frontend also uses browser storage such as localStorage or sessionStorage for harmless UI state, including whether you dismissed the cookie notice and whether you deferred the survey.",
    ],
  },
  {
    title: "Legal Grounds",
    paragraphs: [
      "We process account and game data to provide the Service you asked for, session and security data to protect accounts and prevent abuse, survey data with your participation, and limited data where required by law or legitimate project interests.",
    ],
  },
  {
    title: "Who We Share With",
    paragraphs: [
      "We do not sell your personal data. Data is shared only when needed to operate the Service:",
    ],
    bullets: [
      "with Google, if you choose to sign in with Google, to verify your identity and provide your basic profile information;",
      "with hosting and infrastructure providers that run the application and database;",
      "with other users, but only the information that is normally visible in the Service, such as your username, display name, avatar, messages, and game statistics;",
      "with authorities, if disclosure is required by law or necessary to protect the Service and its users.",
    ],
  },
  {
    title: "Retention",
    paragraphs: [
      "Access tokens are short-lived and refresh tokens expire automatically. Guest accounts and their data are deleted when the guest logs out or the session expires.",
      "Permanent account data is kept until you request deletion or we remove the account under the Terms of Service. Aggregated or anonymous statistics may be kept after account deletion because they no longer identify you.",
    ],
  },
  {
    title: "Security",
    paragraphs: [
      "All connections between your browser or external scripts and the backend use HTTPS. Passwords are hashed before storage, refresh cookies are HttpOnly and Secure in production, and two-factor authentication is available for additional protection.",
      "No system is perfectly secure, but we design the Service to limit access to data to what is needed for each feature.",
    ],
  },
  {
    title: "Your Rights",
    paragraphs: [
      "Depending on your location, you may have the right to access the data we hold about you, correct it, export it, request deletion, restrict processing, or withdraw consent where consent was used.",
      "To exercise these rights, contact the project maintainer through the repository issue tracker or your 42 supervisor. We may need to verify your identity before acting on a request.",
    ],
  },
  {
    title: "Children",
    paragraphs: [
      "The Service is not intended for children under the age of digital consent in their country. If you believe a child has provided personal data, contact us so we can remove it.",
    ],
  },
  {
    title: "Changes and Contact",
    paragraphs: [
      "We may update this Privacy Policy as the Service changes. Updates will be posted here with a new “Last updated” date.",
      "For privacy questions, open an issue in the project repository or contact your 42 supervisor. For the full rules of the Service, see the Terms of Service.",
    ],
  },
];

export default function PrivacyPolicy() {
  return (
    <LegalPage
      eyebrow="Legal"
      title="Privacy Policy"
      description="What data ft_transcendence collects, why we collect it, how long we keep it, and what choices you have."
      updated="21 November 2026"
      sections={sections}
      footer={
        <>
          Want the rules instead? Read the{" "}
          <Link to="/terms" className="font-semibold text-brand-300 transition hover:text-brand-200">
            Terms of Service
          </Link>
          .
        </>
      }
    />
  );
}
