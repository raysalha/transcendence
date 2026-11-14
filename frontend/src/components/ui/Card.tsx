import type { HTMLAttributes, ReactNode } from "react";
import { cn } from "../../lib/cn";

type CardTone = "default" | "brand" | "danger" | "gold" | "glass";

interface CardProps extends HTMLAttributes<HTMLDivElement> {
  padding?: "none" | "sm" | "md" | "lg";
  tone?: CardTone;
}

const paddings = {
  none: "",
  sm: "p-4",
  md: "p-5 sm:p-6",
  lg: "p-6 sm:p-8",
};

const tones: Record<CardTone, string> = {
  default: "border-line bg-surface",
  brand: "border-brand-500/40 bg-brand-950/20",
  danger: "border-red-500/30 bg-red-500/5",
  gold: "border-gold/20 bg-gold/5",
  glass: "border-line bg-surface/80 backdrop-blur",
};

export function Card({ padding = "md", tone = "default", className, ...props }: CardProps) {
  return (
    <div
      className={cn(
        "rounded-2xl border shadow-xl shadow-black/20",
        tones[tone],
        paddings[padding],
        className,
      )}
      {...props}
    />
  );
}

interface CardHeaderProps {
  title: ReactNode;
  description?: ReactNode;
  action?: ReactNode;
  className?: string;
}

export function CardHeader({ title, description, action, className }: CardHeaderProps) {
  return (
    <div className={cn("flex flex-wrap items-start justify-between gap-4", className)}>
      <div className="min-w-0">
        <h2 className="text-lg font-semibold tracking-tight text-ink">{title}</h2>
        {description && <p className="mt-1 text-sm text-ink-muted">{description}</p>}
      </div>
      {action && <div className="shrink-0">{action}</div>}
    </div>
  );
}

export function CardContent({ className, ...props }: HTMLAttributes<HTMLDivElement>) {
  return <div className={cn("mt-5", className)} {...props} />;
}

export function CardFooter({ className, ...props }: HTMLAttributes<HTMLDivElement>) {
  return (
    <div
      className={cn("mt-6 flex flex-wrap items-center gap-3 border-t border-line pt-5", className)}
      {...props}
    />
  );
}

interface SectionProps {
  title?: ReactNode;
  description?: ReactNode;
  action?: ReactNode;
  children: ReactNode;
  className?: string;
}

export function Section({ title, description, action, children, className }: SectionProps) {
  return (
    <section className={cn("rounded-2xl border border-line bg-surface", className)}>
      {(title || action) && (
        <div className="border-b border-line px-5 py-4 sm:px-6">
          <CardHeader title={title} description={description} action={action} />
        </div>
      )}
      {children}
    </section>
  );
}
