import type { ReactNode } from "react";

import { PageContainer, PageHeader } from "./ui/Page";
import { Card } from "./ui/Card";

export interface LegalSection {
  title: string;
  paragraphs?: string[];
  bullets?: string[];
}

interface LegalPageProps {
  eyebrow: string;
  title: string;
  description: string;
  updated: string;
  sections: LegalSection[];
  footer?: ReactNode;
}

export default function LegalPage({
  eyebrow,
  title,
  description,
  updated,
  sections,
  footer,
}: LegalPageProps) {
  return (
    <PageContainer width="4xl">
      <PageHeader eyebrow={eyebrow} title={title} description={description} />

      <Card padding="lg" tone="default">
        <p className="mb-8 text-xs font-medium uppercase tracking-widest text-ink-faint">
          Last updated: {updated}
        </p>

        <div className="space-y-9">
          {sections.map((section, index) => (
            <section key={section.title}>
              <h2 className="mb-3 text-lg font-semibold tracking-tight text-ink">
                {index + 1}. {section.title}
              </h2>

              {section.paragraphs?.map((paragraph) => (
                <p key={paragraph} className="mb-3 text-sm leading-7 text-ink-muted last:mb-0">
                  {paragraph}
                </p>
              ))}

              {section.bullets && (
                <ul className="mt-3 list-disc space-y-2 pl-5 text-sm leading-7 text-ink-muted marker:text-brand-400">
                  {section.bullets.map((bullet) => (
                    <li key={bullet}>{bullet}</li>
                  ))}
                </ul>
              )}
            </section>
          ))}
        </div>

        {footer && <div className="mt-10 border-t border-line pt-6 text-sm text-ink-muted">{footer}</div>}
      </Card>
    </PageContainer>
  );
}
