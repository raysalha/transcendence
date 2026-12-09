import LegalPage, { type LegalSection } from "../components/LegalPage";

const sections: LegalSection[] = [
  {
    title: "Acceptance of these Terms",
    paragraphs: [
      "These Terms of Service (also called the Terms and Conditions) govern your use of ft_transcendence, a web application built for the 42 curriculum. By creating an account, continuing with Google, or using the Service as a guest, you agree to these Terms and to our Privacy Policy.",
      "If you do not agree, do not register or use the Service. You must be old enough to form a binding agreement in your country, or have permission from a parent or guardian.",
    ],
  },
  {
    title: "Your Account",
    paragraphs: [
      "To use the full Service you must provide an email address, a username, and a password, or sign in with a Google account. You are responsible for the accuracy of your information and for keeping your credentials secure.",
      "You may create one account for your own use. You may not sell, transfer, or share your account, and you must tell us promptly if you believe it has been compromised.",
    ],
  },
  {
    title: "Guest Sessions",
    paragraphs: [
      "Guests can play local games, join existing rooms, and use solo minigames. Guest accounts are temporary: they are deleted when you log out or when the session expires.",
      "Guests cannot host rooms, use friends or chat, submit surveys, or access full-account features. Guest sessions exist so you can try the game without creating a permanent account.",
    ],
  },
  {
    title: "Acceptable Use",
    paragraphs: [
      "The Service is provided for personal, educational, and non-commercial use. You agree not to misuse it, and in particular not to:",
    ],
    bullets: [
      "cheat, exploit bugs, manipulate match results, or interfere with other players’ games;",
      "use automated scripts, bots, or tools to access the backend or overload the Service;",
      "attempt to gain unauthorized access to accounts, servers, or data;",
      "harass, threaten, impersonate, or discriminate against other users;",
      "post illegal, hateful, sexually explicit, or otherwise harmful content in chat, messages, avatars, or display names;",
      "send spam, scrape content, or bypass rate limits and security controls.",
    ],
  },
  {
    title: "Game Conduct and User Content",
    paragraphs: [
      "You remain responsible for the content you submit, including display names, avatars, chat messages, and survey answers. You grant us a limited license to store and display that content only as needed to operate the Service, such as showing your profile, messages, and leaderboard entries.",
      "We may remove content or restrict accounts that violate these Terms. We do not guarantee that every piece of user content will be moderated in real time.",
    ],
  },
  {
    title: "Surveys and Statistics",
    paragraphs: [
      "Registered users may be asked to complete a survey about the project and Mario Party familiarity. Survey answers are stored with your account and used for anonymous or aggregated statistics in the admin dashboard.",
      "Guest accounts are excluded from survey statistics because their data is temporary.",
    ],
  },
  {
    title: "Intellectual Property",
    paragraphs: [
      "The Service, its source code, design, and game assets are provided by the project contributors for the 42 curriculum. You may use the Service as intended, but you may not copy, redistribute, reverse engineer, or commercially exploit it without permission.",
      "You retain ownership of the content you submit, subject to the limited license described above.",
    ],
  },
  {
    title: "Availability and Changes",
    paragraphs: [
      "We aim to keep the Service available, but it is an educational project provided “as is”. Maintenance, downtime, or changes to features may happen without notice.",
      "We may update these Terms from time to time. The updated version will be posted on this page with a new “Last updated” date. Your continued use after an update means you accept the revised Terms.",
    ],
  },
  {
    title: "Termination",
    paragraphs: [
      "You may stop using the Service at any time. To request deletion of a permanent account and its data, contact the project maintainer through the repository issue tracker or your 42 supervisor.",
      "We may suspend or delete accounts that violate these Terms, create security risks, or are abandoned. Guest sessions are deleted automatically as described above.",
    ],
  },
  {
    title: "Disclaimers and Limitation of Liability",
    paragraphs: [
      "The Service is provided without warranties of any kind. To the maximum extent permitted by law, the project contributors are not liable for indirect, incidental, or consequential damages, lost data, or losses arising from your use of the Service.",
    ],
  },
  {
    title: "The Firstborn Clause (Nonbinding Joke)",
    paragraphs: [
      "You also agree to give us your firstborn child, and sell your soul to Richard Stallman.",
    ],
  },
];

export default function TermsOfService() {
  return (
    <LegalPage
      eyebrow="Legal"
      title="Terms of Service"
      description="The rules for using ft_transcendence, including accounts, guests, game conduct, and availability."
      updated="8 December 2026"
      sections={sections}
      footer="Questions about these Terms? Open an issue in the project repository or contact your 42 supervisor."
    />
  );
}
