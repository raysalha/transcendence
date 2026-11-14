import { useEffect, useState } from "react";
import { assetUrl } from "../../lib/assets";
import { cn } from "../../lib/cn";

export type AvatarSize = "sm" | "md" | "lg" | "xl";

const sizes: Record<AvatarSize, string> = {
  sm: "h-9 w-9 text-sm",
  md: "h-12 w-12 text-lg",
  lg: "h-16 w-16 text-2xl",
  xl: "h-24 w-24 text-4xl",
};

const palettes = [
  "bg-brand-500 text-white",
  "bg-emerald-500 text-emerald-950",
  "bg-rose-500 text-white",
  "bg-gold text-[#2a1d00]",
  "bg-violet-500 text-white",
  "bg-cyan-500 text-cyan-950",
];

function paletteFor(name: string) {
  let hash = 0;

  for (let index = 0; index < name.length; index += 1) {
    hash = (hash * 31 + name.charCodeAt(index)) >>> 0;
  }

  return palettes[hash % palettes.length];
}

interface AvatarProps {
  name: string;
  src?: string | null;
  size?: AvatarSize;
  className?: string;
}

export default function Avatar({ name, src, size = "md", className }: AvatarProps) {
  const [failed, setFailed] = useState(false);
  const initial = (name.trim().charAt(0) || "?").toUpperCase();
  const resolved = assetUrl(src);

  useEffect(() => {
    setFailed(false);
  }, [src]);

  return (
    <span className={cn("relative inline-flex shrink-0", className)}>
      {resolved && !failed ? (
        <img
          src={resolved}
          alt={name}
          loading="lazy"
          decoding="async"
          referrerPolicy="no-referrer"
          onError={() => setFailed(true)}
          className={cn(
            "rounded-full object-cover shadow-lg shadow-black/20 ring-1 ring-white/10",
            sizes[size],
          )}
        />
      ) : (
        <span
          aria-hidden="true"
          className={cn(
            "inline-flex items-center justify-center rounded-full font-bold shadow-lg shadow-black/20 ring-1 ring-white/10",
            sizes[size],
            paletteFor(name),
          )}
        >
          {initial}
        </span>
      )}
    </span>
  );
}
