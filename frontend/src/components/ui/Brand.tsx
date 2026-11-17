import { Link } from "react-router-dom";
import { cn } from "../../lib/cn";

interface BrandProps {
  className?: string;
}

export default function Brand({ className }: BrandProps) {
  return (
    <Link
      to="/"
      aria-label="42 Party home"
      className={cn("group inline-flex items-center gap-3 rounded-xl focus:outline-none", className)}
    >
      <img
        src="/assets/logo.svg"
        alt=""
        aria-hidden="true"
        className="h-10 w-10 shrink-0 transition-transform duration-200 group-hover:scale-105"
      />

      <span className="font-display text-lg font-black tracking-tight text-ink">
        42 <span className="text-gold">PARTY</span>
      </span>
    </Link>
  );
}
