import type { ReactNode } from "react";
import { useAuth } from "../auth/AuthContext";
import { PageContainer } from "./ui/Page";
import { LoadingState } from "./ui/States";
import SignInPrompt from "./SignInPrompt";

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
      <SignInPrompt
        title="Sign in to continue"
        description="This page is part of your account settings and requires you to be signed in."
      />
    );
  }

  return <>{children}</>;
}
