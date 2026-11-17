import type { ReactNode } from "react";
import { useAuth } from "../auth/AuthContext";
import { ButtonLink } from "./ui/Button";
import { PageContainer } from "./ui/Page";
import { EmptyState, LoadingState } from "./ui/States";

export default function RequireAccount({ children }: { children: ReactNode }) {
  const { accessToken, user, loading } = useAuth();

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
          description="This page is part of your account and requires a full account."
          action={<ButtonLink to="/login">Sign in</ButtonLink>}
        />
      </PageContainer>
    );
  }

  if (user?.isGuest) {
    return (
      <PageContainer>
        <EmptyState
          icon="👤"
          title="Guest accounts are limited"
          description="Guests can play local games, join existing online rooms, and play solo minigames. Create an account to use friends, chat, profiles, leaderboards, and settings."
          action={
            <div className="flex flex-wrap justify-center gap-3">
              <ButtonLink to="/game">Play now</ButtonLink>
              <ButtonLink to="/register" variant="secondary">
                Create account
              </ButtonLink>
            </div>
          }
        />
      </PageContainer>
    );
  }

  return <>{children}</>;
}
