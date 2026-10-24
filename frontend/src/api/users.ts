import { apiFetch } from "./client";

export interface UpdateProfileRequest {
  username?: string;
  displayName?: string | null;
}

export interface UpdateProfileResponse {
  id: string;
  username: string;
  displayName: string | null;
}

export interface DeleteAccountRequest {
  username: string;
  password?: string;
}

export async function updateMyProfile(data: UpdateProfileRequest, accessToken: string): Promise<UpdateProfileResponse> {
  return apiFetch("/users/me", {
    method: "PATCH",
    headers: {
      Authorization: `Bearer ${accessToken}`,
    },
    body: JSON.stringify(data),
  });
}

export async function deleteMyAccount(data: DeleteAccountRequest, accessToken: string): Promise<null> {
  return apiFetch("/users/me", {
    method: "DELETE",
    headers: {
      Authorization: `Bearer ${accessToken}`,
    },
    body: JSON.stringify(data),
  });
}
