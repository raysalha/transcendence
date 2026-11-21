import { useState } from "react";
import { Link } from "react-router-dom";

import Button from "./ui/Button";

const STORAGE_KEY = "cookieNoticeDismissed";

export default function CookieNotice() {
  const [visible, setVisible] = useState(() => localStorage.getItem(STORAGE_KEY) !== "1");

  if (!visible) return null;

  function dismiss() {
    localStorage.setItem(STORAGE_KEY, "1");
    setVisible(false);
  }

  return (
    <div
      role="region"
      aria-label="Cookie notice"
      className="fixed inset-x-0 bottom-0 z-50 border-t border-line bg-canvas/95 px-4 py-3 shadow-2xl shadow-black/40 backdrop-blur-xl"
    >
      <div className="mx-auto flex max-w-6xl flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
        <p className="text-xs leading-relaxed text-ink-muted sm:text-sm">
          This site uses cookies btw — one essential refresh cookie to keep you signed in. No ads, no trackers.{" "}
          <Link
            to="/privacy"
            className="font-semibold text-brand-300 underline decoration-brand-500/40 underline-offset-2 transition hover:text-brand-200"
          >
            Privacy Policy
          </Link>
        </p>
        <Button type="button" variant="secondary" size="sm" onClick={dismiss}>
          Got it
        </Button>
      </div>
    </div>
  );
}
