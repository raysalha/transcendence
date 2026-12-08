import type { ReactNode } from "react";
import { Navigate } from "react-router-dom";
import { useAuth } from "../auth/AuthContext";
import { PageContainer } from "./ui/Page";
import { LoadingState } from "./ui/States";

// Auth pages are only for signed-out visitors and guests. A full account is
// sent home once its restored session is known.
export default function RedirectIfAuthenticated({ children }: { children: ReactNode }) {
  const { accessToken, user, loading } = useAuth();

  if (loading) {
    return (
      <PageContainer className="flex flex-1 items-center">
        <LoadingState label="Checking your session..." className="w-full" />
      </PageContainer>
    );
  }

  if (accessToken && user && !user.isGuest) {
    return <Navigate to="/" replace />;
  }

  return <>{children}</>;
}
