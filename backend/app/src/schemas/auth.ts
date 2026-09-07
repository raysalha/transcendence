import { z } from "zod";

export const registerSchema = z.object({
  displayName: z.string().optional(),
  username: z.string().min(1),
  email: z.email(),
  password: z.string().min(8).max(128),
});

export const loginSchema = z.object({
  email: z.email(),
  password: z.string().min(1),
});

export const changePasswordSchema = z.object({
  currentPassword: z.string().optional(),
  newPassword: z.string().min(8),
});

export type RegisterInput = z.infer<typeof registerSchema>;
export type LoginInput = z.infer<typeof loginSchema>;
export type changePasswordInput = z.infer<typeof changePasswordSchema>;
