import { BrowserRouter, Navigate, Route, Routes, useLocation } from "react-router-dom";

import AppShell from "./components/AppShell";
import RequireAuth from "./components/RequireAuth";
import { useAuth } from "./auth/AuthContext";
import Register from "./pages/Register";
import Login from "./pages/Login";
import Home from "./pages/Home";
import Sessions from "./pages/Sessions";
import OAuthSuccess from "./pages/OAuthSuccess";
import ChangePassword from "./pages/ChangePassword";
import Settings from "./pages/Settings";
import Setup2FA from "./pages/2FASetup";
import Login2FA from "./pages/Login2FA";
import Chat from "./pages/Chat";
import Friends from "./pages/Friends";
import Profile from "./pages/Profile";
import Leaderboard from "./pages/Leaderboard";
import Game from "./pages/Game";
import Survey from "./pages/Survey";
import AdminSurvey from "./pages/AdminSurvey";
import NotFound from "./pages/NotFound";

function SurveyGate({ children }: { children: React.ReactNode }) {
  const { user, accessToken, loading } = useAuth();
  const location = useLocation();

  if (loading) return <>{children}</>;

  if (accessToken && user && user.surveyCompleted === false) {
    const deferred = sessionStorage.getItem("surveyDeferred") === "true";
    const exempt =
      location.pathname === "/survey" ||
      location.pathname === "/login" ||
      location.pathname === "/login/2fa" ||
      location.pathname === "/register" ||
      location.pathname === "/oauth/success";

    if (!deferred && !exempt) {
      return <Navigate to="/survey" replace />;
    }
  }

  return <>{children}</>;
}

function App() {
  return (
    <BrowserRouter>
      <AppShell>
        <SurveyGate>
          <Routes>
            <Route path="/" element={<Home />} />
            <Route path="/game" element={<Game />} />
            <Route path="/leaderboards" element={<Leaderboard />} />
            <Route path="/login" element={<Login />} />
            <Route path="/login/2fa" element={<Login2FA />} />
            <Route path="/register" element={<Register />} />
            <Route path="/survey" element={<RequireAuth><Survey /></RequireAuth>} />
            <Route path="/admin/survey" element={<RequireAuth><AdminSurvey /></RequireAuth>} />
            <Route path="/settings" element={<RequireAuth><Settings /></RequireAuth>} />
            <Route path="/settings/2fa" element={<RequireAuth><Setup2FA /></RequireAuth>} />
            <Route path="/settings/password" element={<RequireAuth><ChangePassword /></RequireAuth>} />
            <Route path="/settings/sessions" element={<RequireAuth><Sessions /></RequireAuth>} />
            <Route path="/oauth/success" element={<OAuthSuccess />} />
            <Route path="/chat" element={<Chat />} />
            <Route path="/friends" element={<Friends />} />
            <Route path="/profile" element={<Profile />} />
            <Route path="/profile/:username" element={<Profile />} />
            <Route path="*" element={<NotFound />} />
          </Routes>
        </SurveyGate>
      </AppShell>
    </BrowserRouter>
  );
}

export default App;
