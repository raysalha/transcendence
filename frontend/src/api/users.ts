import { apiFetchAuth } from "./client";

export interface UpdateProfileRequest {
  username?: string;
  displayName?: string | null;
}

export interface UpdateProfileResponse {
  id: string;
  username: string;
  displayName: string | null;
  avatarUrl: string | null;
}

export interface AvatarResponse {
  avatarUrl: string | null;
}

export interface DeleteAccountRequest {
  username: string;
  password?: string;
}

export async function updateMyProfile(data: UpdateProfileRequest, accessToken: string): Promise<UpdateProfileResponse> {
  return apiFetchAuth<UpdateProfileResponse>("/users/me", accessToken, {
    method: "PATCH",
    body: JSON.stringify(data),
  });
}

export async function uploadAvatar(file: File, accessToken: string): Promise<AvatarResponse> {
  const body = new FormData();
  body.append("avatar", file);

  return apiFetchAuth<AvatarResponse>("/users/me/avatar", accessToken, {
    method: "POST",
    body,
  });
}

export async function deleteAvatar(accessToken: string): Promise<AvatarResponse> {
  return apiFetchAuth<AvatarResponse>("/users/me/avatar", accessToken, {
    method: "DELETE",
  });
}

export async function deleteMyAccount(data: DeleteAccountRequest, accessToken: string): Promise<null> {
  return apiFetchAuth<null>("/users/me", accessToken, {
    method: "DELETE",
    body: JSON.stringify(data),
  });
}
