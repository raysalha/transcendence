import { apiFetch } from "./client";

export interface RegisterRequest {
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

export async function setupTwoFactor(accessToken: string | null) {
    return apiFetch("/auth/2fa/setup", {
        method: "POST",
        headers: {
            Authorization: `Bearer ${accessToken}`,
        },
    });
}

export async function verifyTwoFactor(accessToken: string | null, twoFactorCode: string) {
    return apiFetch("/auth/2fa/verify-setup", {
        method: "POST",
        headers: {
            Authorization: `Bearer ${accessToken}`,
        },
        body: JSON.stringify({
            code: twoFactorCode,
        }),
    });
}
