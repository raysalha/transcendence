import { BrowserRouter, Navigate, Route, Routes, useLocation } from "react-router-dom";

import AppShell from "./components/AppShell";
import RequireAuth from "./components/RequireAuth";
import RequireAccount from "./components/RequireAccount";
import RedirectIfAuthenticated from "./components/RedirectIfAuthenticated";
import { useAuth } from "./auth/AuthContext";
import { RegistrationFlowProvider } from "./auth/RegistrationFlowContext";
import { RealtimeProvider } from "./realtime/RealtimeProvider";
import { AUTH_ROUTES, PUBLIC_LEGAL_ROUTES } from "./lib/routes";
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
import AcceptTerms from "./pages/AcceptTerms";
import TermsOfService from "./pages/TermsOfService";
import PrivacyPolicy from "./pages/PrivacyPolicy";
import NotFound from "./pages/NotFound";

function SurveyGate({ children }: { children: React.ReactNode }) {
  const { user, accessToken, loading } = useAuth();
  const location = useLocation();

  if (loading) return <>{children}</>;

  // Redirect unfinished surveys unless the user deferred, is on an auth page,
  // or is a guest (guests are not part of the survey flow).
  if (accessToken && user && !user.isGuest && user.surveyCompleted === false) {
    const deferred = sessionStorage.getItem("surveyDeferred") === "true";
    const exempt =
      location.pathname === "/survey" ||
      AUTH_ROUTES.includes(location.pathname) ||
      PUBLIC_LEGAL_ROUTES.includes(location.pathname);

    if (!deferred && !exempt) {
      return <Navigate to="/survey" replace />;
    }
  }

  return <>{children}</>;
}

function App() {
  return (
    <BrowserRouter>
      <RealtimeProvider>
        <RegistrationFlowProvider>
          <AppShell>
            <SurveyGate>
              <Routes>
                <Route path="/" element={<Home />} />
                <Route path="/game" element={<Game />} />
                <Route path="/leaderboards" element={<RequireAccount><Leaderboard /></RequireAccount>} />
                <Route path="/login" element={<RedirectIfAuthenticated><Login /></RedirectIfAuthenticated>} />
                <Route path="/login/2fa" element={<RedirectIfAuthenticated><Login2FA /></RedirectIfAuthenticated>} />
                <Route path="/register" element={<RedirectIfAuthenticated><Register /></RedirectIfAuthenticated>} />
                <Route path="/accept-terms" element={<AcceptTerms />} />
                <Route path="/terms" element={<TermsOfService />} />
                <Route path="/privacy" element={<PrivacyPolicy />} />
                <Route path="/survey" element={<RequireAuth><RequireAccount><Survey /></RequireAccount></RequireAuth>} />
                <Route path="/admin/survey" element={<RequireAuth><RequireAccount><AdminSurvey /></RequireAccount></RequireAuth>} />
                <Route path="/settings" element={<RequireAuth><RequireAccount><Settings /></RequireAccount></RequireAuth>} />
                <Route path="/settings/2fa" element={<RequireAuth><RequireAccount><Setup2FA /></RequireAccount></RequireAuth>} />
                <Route path="/settings/password" element={<RequireAuth><RequireAccount><ChangePassword /></RequireAccount></RequireAuth>} />
                <Route path="/settings/sessions" element={<RequireAuth><RequireAccount><Sessions /></RequireAccount></RequireAuth>} />
                <Route path="/oauth/success" element={<OAuthSuccess />} />
                <Route path="/chat" element={<RequireAccount><Chat /></RequireAccount>} />
                <Route path="/friends" element={<RequireAccount><Friends /></RequireAccount>} />
                <Route path="/profile" element={<RequireAccount><Profile /></RequireAccount>} />
                <Route path="/profile/:username" element={<RequireAccount><Profile /></RequireAccount>} />
                <Route path="*" element={<NotFound />} />
              </Routes>
            </SurveyGate>
          </AppShell>
        </RegistrationFlowProvider>
      </RealtimeProvider>
    </BrowserRouter>
  );
}

export default App;
