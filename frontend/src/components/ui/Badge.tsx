import type { ReactNode } from "react";
import { cn } from "../../lib/cn";

export type BadgeVariant = "neutral" | "brand" | "success" | "warning" | "danger" | "gold";

const styles: Record<BadgeVariant, string> = {
  neutral: "border-line-strong bg-white/5 text-ink-soft",
  brand: "border-brand-500/30 bg-brand-500/15 text-brand-200",
  success: "border-emerald-500/30 bg-emerald-500/15 text-emerald-300",
  warning: "border-amber-500/30 bg-amber-500/15 text-amber-300",
  danger: "border-red-500/30 bg-red-500/15 text-red-300",
  gold: "border-gold/30 bg-gold/15 text-gold-soft",
};

const dotStyles: Record<BadgeVariant, string> = {
  neutral: "bg-ink-faint",
  brand: "bg-brand-400",
  success: "bg-emerald-400",
  warning: "bg-amber-400",
  danger: "bg-red-400",
  gold: "bg-gold",
};

interface BadgeProps {
  variant?: BadgeVariant;
  dot?: boolean;
  children: ReactNode;
  className?: string;
}

export default function Badge({ variant = "neutral", dot = false, children, className }: BadgeProps) {
  return (
    <span
      className={cn(
        "inline-flex items-center gap-1.5 rounded-full border px-2.5 py-1 text-xs font-medium",
        styles[variant],
        className,
      )}
    >
      {dot && <span aria-hidden="true" className={cn("h-1.5 w-1.5 rounded-full", dotStyles[variant])} />}
      {children}
    </span>
  );
}
