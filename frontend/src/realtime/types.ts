import type { Message } from "../api/messages";
import type { FriendRequest, PublicUser } from "../api/users";

// Payloads emitted by the backend. Aggregates such as leaderboards and admin
// counts are deliberately not included; those views refetch over REST.

export interface NewMessageEvent extends Message {
  sender?: PublicUser;
}

export interface PresenceSnapshot {
  userIds: string[];
}

export interface PresenceUpdate {
  userId: string;
  isOnline: boolean;
}

export interface FriendRequestEvent {
  request: FriendRequest;
}

export interface FriendRemovedEvent {
  userId: string;
  otherUserId: string;
}

export interface ProfileUpdatedEvent {
  user: PublicUser;
}

export interface UserDeletedEvent {
  userId: string;
  username: string;
}

export interface SessionsChangedEvent {
  userId: string;
}

export interface SessionRevokedEvent {
  sessionId: string;
}

export interface AccountUpdatedEvent {
  surveyCompleted?: boolean;
}
