import { apiFetchAuth } from "./client";

export interface Message {
  id: number;
  content: string;
  senderId: string;
  receiverId: string;
  createdAt: string;
}

export function getMessages(userId: string, accessToken: string): Promise<Message[]> {
  return apiFetchAuth<Message[]>(`/messages/${encodeURIComponent(userId)}`, accessToken);
}
