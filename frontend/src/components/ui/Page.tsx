import type { ReactNode } from "react";
import { Link } from "react-router-dom";
import { cn } from "../../lib/cn";

type PageWidth = "3xl" | "4xl" | "6xl";

const widths: Record<PageWidth, string> = {
  "3xl": "max-w-3xl",
  "4xl": "max-w-4xl",
  "6xl": "max-w-6xl",
};

interface PageContainerProps {
  children: ReactNode;
  className?: string;
  width?: PageWidth;
}

export function PageContainer({ children, className, width = "6xl" }: PageContainerProps) {
  return (
    <div className={cn("mx-auto w-full px-4 py-10 sm:px-6 sm:py-12", widths[width], className)}>
      {children}
    </div>
  );
}

interface PageHeaderProps {
  eyebrow?: string;
  title: ReactNode;
  description?: ReactNode;
  actions?: ReactNode;
  backLabel?: string;
  backTo?: string;
  onBack?: () => void;
  className?: string;
}

export function PageHeader({
  eyebrow,
  title,
  description,
  actions,
  backLabel = "Back",
  backTo,
  onBack,
  className,
}: PageHeaderProps) {
  return (
    <header className={cn("mb-8", className)}>
      {(backTo || onBack) && (
        <div className="mb-4">
          {backTo ? (
            <Link
              to={backTo}
              className="inline-flex items-center gap-1.5 text-sm font-medium text-ink-muted transition hover:text-ink"
            >
              <span aria-hidden="true">←</span> {backLabel}
            </Link>
          ) : (
            <button
              type="button"
              onClick={onBack}
              className="inline-flex items-center gap-1.5 text-sm font-medium text-ink-muted transition hover:text-ink"
            >
              <span aria-hidden="true">←</span> {backLabel}
            </button>
          )}
        </div>
      )}

      <div className="flex flex-wrap items-end justify-between gap-5">
        <div className="min-w-0">
          {eyebrow && (
            <p className="mb-2 text-xs font-semibold uppercase tracking-[0.18em] text-brand-300">{eyebrow}</p>
          )}
          <h1 className="font-display text-3xl font-black tracking-tight text-ink sm:text-4xl">{title}</h1>
          {description && <p className="mt-2 max-w-2xl text-sm text-ink-muted sm:text-base">{description}</p>}
        </div>

        {actions && <div className="flex flex-wrap items-center gap-3">{actions}</div>}
      </div>
    </header>
  );
}
