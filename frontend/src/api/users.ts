import { apiFetchAuth } from "./client";

export interface PublicUser {
  id: string;
  username: string;
  displayName: string | null;
  avatarUrl: string | null;
}

export interface ProfileUser extends PublicUser {
  isOnline: boolean;
}

export interface ProfileData extends ProfileUser {
  hasPassword?: boolean;
  friends: ProfileUser[];
  relationship: {
    isOwnProfile: boolean;
    areFriends: boolean;
    outgoingRequestPending: boolean;
    incomingRequestPending: boolean;
  };
}

export interface FriendRequest {
  id: string;
  senderId: string;
  receiverId: string;
  status: "PENDING" | "ACCEPTED" | "DECLINED";
  sender?: PublicUser;
  receiver?: PublicUser;
}

export interface UpdateProfileRequest {
  username?: string;
  displayName?: string | null;
}

export type UpdateProfileResponse = PublicUser;

export interface AvatarResponse {
  avatarUrl: string | null;
}

export interface DeleteAccountRequest {
  username: string;
  password?: string;
}

export function getMyProfile(accessToken: string): Promise<ProfileData> {
  return apiFetchAuth<ProfileData>("/users/me/profile", accessToken);
}

export function getUserProfile(username: string, accessToken: string): Promise<ProfileData> {
  return apiFetchAuth<ProfileData>(`/users/${encodeURIComponent(username)}/profile`, accessToken);
}

export function getUserByUsername(username: string, accessToken: string): Promise<PublicUser> {
  return apiFetchAuth<PublicUser>(`/users/${encodeURIComponent(username)}`, accessToken);
}

export function getFriends(accessToken: string): Promise<PublicUser[]> {
  return apiFetchAuth<PublicUser[]>("/friends", accessToken);
}

export function searchUsers(query: string, accessToken: string): Promise<PublicUser[]> {
  return apiFetchAuth<PublicUser[]>(`/users/search?username=${encodeURIComponent(query)}`, accessToken);
}

export function getIncomingFriendRequests(accessToken: string): Promise<FriendRequest[]> {
  return apiFetchAuth<FriendRequest[]>("/friends/requests/incoming", accessToken);
}

export function getOutgoingFriendRequests(accessToken: string): Promise<FriendRequest[]> {
  return apiFetchAuth<FriendRequest[]>("/friends/requests/outgoing", accessToken);
}

export function sendFriendRequest(userId: string, accessToken: string): Promise<FriendRequest> {
  return apiFetchAuth<FriendRequest>(`/friends/requests/${encodeURIComponent(userId)}`, accessToken, {
    method: "POST",
  });
}

export function respondToFriendRequest(
  requestId: string,
  action: "accept" | "decline",
  accessToken: string
): Promise<FriendRequest> {
  return apiFetchAuth<FriendRequest>(`/friends/requests/${encodeURIComponent(requestId)}/${action}`, accessToken, {
    method: "PATCH",
  });
}

export function removeFriend(userId: string, accessToken: string): Promise<null> {
  return apiFetchAuth<null>(`/friends/${encodeURIComponent(userId)}`, accessToken, { method: "DELETE" });
}

export function updateMyProfile(data: UpdateProfileRequest, accessToken: string): Promise<UpdateProfileResponse> {
  return apiFetchAuth<UpdateProfileResponse>("/users/me", accessToken, {
    method: "PATCH",
    body: JSON.stringify(data),
  });
}

export function uploadAvatar(file: File, accessToken: string): Promise<AvatarResponse> {
  const body = new FormData();
  body.append("avatar", file);

  return apiFetchAuth<AvatarResponse>("/users/me/avatar", accessToken, {
    method: "POST",
    body,
  });
}

export function deleteAvatar(accessToken: string): Promise<AvatarResponse> {
  return apiFetchAuth<AvatarResponse>("/users/me/avatar", accessToken, {
    method: "DELETE",
  });
}

export function deleteMyAccount(data: DeleteAccountRequest, accessToken: string): Promise<null> {
  return apiFetchAuth<null>("/users/me", accessToken, {
    method: "DELETE",
    body: JSON.stringify(data),
  });
}
