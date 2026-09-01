const API_URL = "http://localhost:3000";

export async function apiFetch(path: string, options: RequestInit = {}) {
    const response = await fetch(`${API_URL}${path}`, {
        ...options,
        credentials: "include",
        headers: {
            "Content-Type": "application/json",
            ...options.headers,
        },
    });

    if (!response.ok) {
        const error = await response.json();
        throw new Error(error.error ?? "Unknown Error");
    }

    if (response.status === 204) return null;

    return response.json();
}
