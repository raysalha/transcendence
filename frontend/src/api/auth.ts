import { apiFetch } from "./client";

export interface RegisterRequest {
  displayName: string;
  username: string;
  email: string;
  password: string;
}

export interface LoginRequest {
  email: string;
  password: string;
}

export async function register(data: RegisterRequest) {
  return apiFetch("/auth/register", {
    method: "POST",
    body: JSON.stringify(data),
  });
}

export async function login(data: LoginRequest) {
  return apiFetch("/auth/login", {
    method: "POST",
    body: JSON.stringify(data),
  });
}

export async function refresh() {
  return await apiFetch("/auth/refresh", {
    method: "POST",
  });
}

export async function logout() {
  return await apiFetch("/auth/logout", {
    method: "POST",
  });
}

export interface Session {
  id: string;
  label: string | null;
  createdAt: string;
  expiresAt: string;
}

export async function getSessions(accessToken: string): Promise<Session[]> {
  return apiFetch("/auth/sessions", {
    headers: {
      Authorization: `Bearer ${accessToken}`,
    },
  });
}

export async function deleteSession(id: string, accessToken: string) {
  return apiFetch(`/auth/sessions/${id}`, {
    method: "DELETE",
    headers: {
      Authorization: `Bearer ${accessToken}`,
    },
  });
}

export async function setup2FA(accessToken: string) {
  return apiFetch("/auth/2fa/setup", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${accessToken}`,
    },
  });
}

export async function disable2FA(accessToken: string, password?: string) {
  return apiFetch("/auth/2fa/disable", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${accessToken}`,
    },
    body: JSON.stringify({ password }),
  });
}

export async function check2FA(accessToken: string) {
  return apiFetch("/auth/2fa/isenabled", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${accessToken}`,
    },
  });
}

export async function changePassword(currentPassword: string | undefined, newPassword: string, accessToken: string) {
  return apiFetch("/auth/change-password", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${accessToken}`,
    },
    body: JSON.stringify({
      currentPassword,
      newPassword,
    }),
  });
}

export async function verify2FA(accessToken: string, secret: string, token: string) {
  return apiFetch("/auth/2fa/verify", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${accessToken}`,
    },
    body: JSON.stringify({
      secret,
      token,
    }),
  });
}

export async function login2FA(challengeId: string, token: string) {
  return apiFetch("/auth/login/2fa", {
    method: "POST",
    body: JSON.stringify({
      challengeId,
      token,
    }),
  });
}

export type MarioPartyFamiliarity = "played" | "heard_not_played" | "never";

export interface SurveyPayload {
  marioPartyFamiliarity: MarioPartyFamiliarity;
  is42Student: boolean;
  intraUsername?: string;
}

export async function submitSurvey(data: SurveyPayload, accessToken: string) {
  return apiFetch("/survey", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${accessToken}`,
    },
    body: JSON.stringify(data),
  });
}

export async function getSurveyResults(accessToken: string) {
  return apiFetch("/admin/survey/results", {
    headers: {
      Authorization: `Bearer ${accessToken}`,
    },
  });
}
