import { Link } from "react-router-dom";

interface AuthFooterProps {
  text: string;
  linkText: string;
  to: string;
}

export default function AuthFooter({ text, linkText, to }: AuthFooterProps) {
  return (
    <p className="mt-6 text-center text-sm text-ink-muted">
      {text}{" "}
      <Link to={to} className="font-semibold text-brand-300 transition hover:text-brand-200">
        {linkText}
      </Link>
    </p>
  );
}
