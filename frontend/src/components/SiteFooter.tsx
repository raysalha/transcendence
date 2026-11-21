import { Link } from "react-router-dom";

export default function SiteFooter() {
  return (
    <footer className="border-t border-line/70 bg-canvas/70">
      <div className="mx-auto flex w-full max-w-6xl flex-col items-center justify-between gap-2 px-4 py-6 text-xs text-ink-faint sm:flex-row sm:px-6">
        <p>© {new Date().getFullYear()} ft_transcendence · Built for the 42 curriculum</p>
        <nav aria-label="Legal" className="flex items-center gap-5">
          <Link to="/terms" className="transition hover:text-ink-soft">
            Terms of Service
          </Link>
          <Link to="/privacy" className="transition hover:text-ink-soft">
            Privacy Policy
          </Link>
        </nav>
      </div>
    </footer>
  );
}
