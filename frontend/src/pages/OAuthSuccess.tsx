import { useEffect } from "react";
import { useNavigate } from "react-router-dom";
import { refresh } from "../api/auth";
import { useAuth } from "../auth/AuthContext";
import AuthLayout from "../components/AuthLayout";
import { Card } from "../components/ui/Card";
import { LoadingState } from "../components/ui/States";

export default function OAuthSuccess() {
  const navigate = useNavigate();
  const { login } = useAuth();

  useEffect(() => {
    refresh()
      .then((result) => {
        if (!result) {
          navigate("/login");
          return;
        }

        login(result.accessToken, result.sessionId, result.user);

        localStorage.setItem("hasSession", "true");

        navigate("/");
      })
      .catch(() => {
        navigate("/login");
      });
  }, [login, navigate]);

  return (
    <AuthLayout>
      <Card padding="lg" tone="glass">
        <LoadingState label="Signing you in..." className="py-8" />
      </Card>
    </AuthLayout>
  );
}
