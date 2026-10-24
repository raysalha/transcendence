import { z } from "zod";

export const registerSchema = z.object({
  displayName: z.string().optional(),
  username: z.string().trim().min(3).max(32).regex(/^[a-z0-9_]+$/),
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

export const updateProfileSchema = z.object({
  username: z.string().trim().min(3).max(32).regex(/^[a-z0-9_]+$/).optional(),
  displayName: z.union([z.string().trim().max(50), z.null()]).optional(),
});

export const deleteAccountSchema = z.object({
  username: z.string().trim().min(1),
  password: z.string().optional(),
});

export type RegisterInput = z.infer<typeof registerSchema>;
export type LoginInput = z.infer<typeof loginSchema>;
export type changePasswordInput = z.infer<typeof changePasswordSchema>;
export type UpdateProfileInput = z.infer<typeof updateProfileSchema>;
export type DeleteAccountInput = z.infer<typeof deleteAccountSchema>;
