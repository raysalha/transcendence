import type { ReactNode } from "react";
import { cn } from "../../lib/cn";

export type AlertVariant = "info" | "success" | "warning" | "danger";

const styles: Record<AlertVariant, string> = {
  info: "border-brand-500/30 bg-brand-500/10 text-brand-100",
  success: "border-emerald-500/30 bg-emerald-500/10 text-emerald-200",
  warning: "border-amber-500/30 bg-amber-500/10 text-amber-200",
  danger: "border-red-500/30 bg-red-500/10 text-red-200",
};

const icons: Record<AlertVariant, ReactNode> = {
  info: <span className="font-bold">i</span>,
  success: <span className="font-bold">✓</span>,
  warning: <span className="font-bold">!</span>,
  danger: <span className="font-bold">!</span>,
};

interface AlertProps {
  variant?: AlertVariant;
  title?: string;
  children: ReactNode;
  className?: string;
}

export default function Alert({ variant = "info", title, children, className }: AlertProps) {
  return (
    <div
      role={variant === "danger" ? "alert" : "status"}
      className={cn("flex items-start gap-3 rounded-xl border px-4 py-3 text-sm", styles[variant], className)}
    >
      <span
        aria-hidden="true"
        className="mt-0.5 flex h-5 w-5 shrink-0 items-center justify-center rounded-full border border-current/30 text-[11px]"
      >
        {icons[variant]}
      </span>

      <div className="min-w-0">
        {title && <p className="font-semibold">{title}</p>}
        <div className={cn(title && "mt-0.5", "break-words opacity-90")}>{children}</div>
      </div>
    </div>
  );
}
