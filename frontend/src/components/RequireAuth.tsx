import type { ReactNode } from "react";
import { useAuth } from "../auth/AuthContext";
import { ButtonLink } from "./ui/Button";
import { PageContainer } from "./ui/Page";
import { EmptyState, LoadingState } from "./ui/States";

export default function RequireAuth({ children }: { children: ReactNode }) {
  const { accessToken, loading } = useAuth();

  if (loading) {
    return (
      <PageContainer className="flex flex-1 items-center">
        <LoadingState label="Checking your session..." className="w-full" />
      </PageContainer>
    );
  }

  if (!accessToken) {
    return (
      <PageContainer>
        <EmptyState
          icon="🔒"
          title="Sign in to continue"
          description="This page is part of your account settings and requires you to be signed in."
          action={<ButtonLink to="/login">Sign in</ButtonLink>}
        />
      </PageContainer>
    );
  }

  return <>{children}</>;
}
