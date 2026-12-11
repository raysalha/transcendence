import { apiFetch, apiFetchAuth } from "./client";

export interface RegisterRequest {
  displayName: string;
  username: string;
  email: string;
  password: string;
  acceptedLegal: true;
}

export interface LoginRequest {
  email: string;
  password: string;
}

export interface Setup2FAResponse {
  qrCode: string;
  secret: string;
}

export interface Check2FAResponse {
  isEnabled: boolean;
}

export interface Disable2FAResponse {
  success?: boolean;
}

export interface ChangePasswordResponse {
  message: string;
}

export interface SurveyResponse {
  user?: { surveyCompleted?: boolean };
}

export function register(data: RegisterRequest) {
  return apiFetch("/auth/register", {
    method: "POST",
    body: JSON.stringify(data),
  });
}

export function completeGoogleRegistration(pendingToken: string) {
  return apiFetch("/auth/google/complete", {
    method: "POST",
    body: JSON.stringify({ pendingToken, acceptedLegal: true }),
  });
}

export function login(data: LoginRequest) {
  return apiFetch("/auth/login", {
    method: "POST",
    body: JSON.stringify(data),
  });
}

export function refresh() {
  return apiFetch("/auth/refresh", { method: "POST" });
}

export function createGuest() {
  return apiFetch("/auth/guest", {
    method: "POST",
  });
}

export function logout(accessToken?: string | null) {
  if (accessToken) {
    return apiFetchAuth("/auth/logout", accessToken, { method: "POST" });
  }

  return apiFetch("/auth/logout", { method: "POST" });
}

export interface Session {
  id: string;
  label: string | null;
  createdAt: string;
  expiresAt: string;
}

export function getSessions(accessToken: string): Promise<Session[]> {
  return apiFetchAuth<Session[]>("/auth/sessions", accessToken);
}

export function deleteSession(id: string, accessToken: string) {
  return apiFetchAuth(`/auth/sessions/${id}`, accessToken, { method: "DELETE" });
}

export function setup2FA(accessToken: string): Promise<Setup2FAResponse> {
  return apiFetchAuth<Setup2FAResponse>("/auth/2fa/setup", accessToken, { method: "POST" });
}

export function disable2FA(accessToken: string, password?: string): Promise<Disable2FAResponse> {
  return apiFetchAuth<Disable2FAResponse>("/auth/2fa/disable", accessToken, {
    method: "POST",
    body: JSON.stringify({ password }),
  });
}

export function check2FA(accessToken: string): Promise<Check2FAResponse> {
  return apiFetchAuth<Check2FAResponse>("/auth/2fa/isenabled", accessToken, { method: "POST" });
}

export function changePassword(
  currentPassword: string | undefined,
  newPassword: string,
  accessToken: string,
): Promise<ChangePasswordResponse> {
  return apiFetchAuth<ChangePasswordResponse>("/auth/change-password", accessToken, {
    method: "POST",
    body: JSON.stringify({ currentPassword, newPassword }),
  });
}

export function verify2FA(accessToken: string, secret: string, token: string) {
  return apiFetchAuth("/auth/2fa/verify", accessToken, {
    method: "POST",
    body: JSON.stringify({ secret, token }),
  });
}

export function login2FA(challengeId: string, token: string) {
  return apiFetch("/auth/login/2fa", {
    method: "POST",
    body: JSON.stringify({ challengeId, token }),
  });
}

export type MarioPartyFamiliarity = "played" | "heard_not_played" | "never";

export interface SurveyPayload {
  marioPartyFamiliarity: MarioPartyFamiliarity;
  is42Student: boolean;
  intraUsername?: string;
}

export type SurveyChartData = Record<string, number>;

export interface SurveyUserRow {
  id: string;
  username: string;
  displayName: string | null;
  surveyCompleted: boolean;
  marioPartyFamiliarity: string;
  is42Student: boolean | null;
  intraUsername: string | null;
}

export interface SurveyResults {
  totals?: { users?: number; completed?: number };
  dashboard?: Record<string, number>;
  charts?: { marioParty?: SurveyChartData; fortyTwo?: SurveyChartData };
  users?: SurveyUserRow[];
}

export function submitSurvey(data: SurveyPayload, accessToken: string): Promise<SurveyResponse> {
  return apiFetchAuth<SurveyResponse>("/survey", accessToken, {
    method: "POST",
    body: JSON.stringify(data),
  });
}

export function getSurveyResults(accessToken: string): Promise<SurveyResults> {
  return apiFetchAuth<SurveyResults>("/admin/survey/results", accessToken);
}
