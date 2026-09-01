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
    try {
        return await apiFetch("/auth/refresh", {
            method: "POST",
        });
    } catch (error) {
        return null;
    }
}

export async function logout() {
    try {
        return await apiFetch("/auth/logout", {
            method: "POST",
        });
    } catch (error) {
        return null;
    }
}
