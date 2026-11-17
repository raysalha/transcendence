import type { ReactNode } from "react";
import { ButtonLink } from "./ui/Button";
import { PageContainer } from "./ui/Page";
import { EmptyState } from "./ui/States";

interface SignInPromptProps {
  icon?: ReactNode;
  title: string;
  description: string;
}

// Standard sign-in gate for pages that require an account.
export default function SignInPrompt({ icon = "🔒", title, description }: SignInPromptProps) {
  return (
    <PageContainer>
      <EmptyState
        icon={icon}
        title={title}
        description={description}
        action={<ButtonLink to="/login">Sign in</ButtonLink>}
      />
    </PageContainer>
  );
}
