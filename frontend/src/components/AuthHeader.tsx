interface AuthHeaderProps {
  title: string;
  subtitle: string;
}

export default function AuthHeader({ title, subtitle }: AuthHeaderProps) {
  return (
    <div className="mb-6 text-center">
      <h1 className="font-display text-3xl font-black tracking-tight text-ink">{title}</h1>
      <p className="mt-2 text-sm text-ink-muted">{subtitle}</p>
    </div>
  );
}
