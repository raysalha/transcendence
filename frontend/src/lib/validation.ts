// Shared client-side validation mirroring the backend schemas. The backend
// still validates every request; these checks keep invalid data off the wire
// and show errors on the form where they belong.

export type FieldErrors<Field extends string> = Partial<Record<Field, string>>;

const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const USERNAME_PATTERN = /^[a-z0-9_]+$/;

function compact<Field extends string>(errors: Record<Field, string | null>): FieldErrors<Field> {
  const result: FieldErrors<Field> = {};

  for (const field of Object.keys(errors) as Field[]) {
    const message = errors[field];
    if (message) result[field] = message;
  }

  return result;
}

// Normalize a username and return the first validation error, if any.
export function validateUsername(value: string): { username: string; error: string | null } {
  const username = value.trim().toLowerCase();

  if (!username) return { username, error: "Username is required" };
  if (!USERNAME_PATTERN.test(username))
    return { username, error: "Username can only contain lowercase letters, numbers, and underscores" };
  if (username.length < 3) return { username, error: "Username must be at least 3 characters" };
  if (username.length > 32) return { username, error: "Username must be at most 32 characters" };

  return { username, error: null };
}

export function normalizeEmail(value: string): string {
  return value.trim().toLowerCase();
}

export function validateEmail(value: string): string | null {
  const email = value.trim();

  if (!email) return "Email is required";
  if (!EMAIL_PATTERN.test(email)) return "Enter a valid email address";

  return null;
}

export function validateDisplayName(value: string): string | null {
  if (value.trim().length > 50) return "Display name must be at most 50 characters";

  return null;
}

export function validatePassword(value: string): string | null {
  if (!value) return "Password is required";

  return null;
}

export function validateNewPassword(value: string): string | null {
  if (!value) return "Password is required";
  if (value.length < 8) return "Password must be at least 8 characters";
  if (value.length > 128) return "Password must be at most 128 characters";

  return null;
}

export function validateTotp(value: string): string | null {
  if (!/^\d{6}$/.test(value.trim())) return "Enter the 6-digit code";

  return null;
}

export function validateCurrentPassword(value: string): string | null {
  if (!value) return "Current password is required";

  return null;
}

export interface LoginFormValues {
  email: string;
  password: string;
}

export type LoginFormErrors = FieldErrors<"email" | "password">;

export function validateLoginForm(values: LoginFormValues): LoginFormErrors {
  return compact({
    email: validateEmail(values.email),
    password: validatePassword(values.password),
  });
}

export interface RegisterFormValues {
  displayName: string;
  username: string;
  email: string;
  password: string;
  confirmPassword: string;
}

export type RegisterField = keyof RegisterFormValues;
export type RegisterFormErrors = FieldErrors<RegisterField>;

export function validateRegisterForm(values: RegisterFormValues): RegisterFormErrors {
  const username = validateUsername(values.username);

  return compact({
    displayName: validateDisplayName(values.displayName),
    username: username.error,
    email: validateEmail(values.email),
    password: validateNewPassword(values.password),
    confirmPassword: !values.confirmPassword
      ? "Please confirm your password"
      : values.confirmPassword !== values.password
        ? "Passwords do not match"
        : null,
  });
}

export interface ChangePasswordFormValues {
  currentPassword: string;
  newPassword: string;
  confirmPassword: string;
  requiresCurrentPassword: boolean;
}

export type ChangePasswordField = keyof Omit<ChangePasswordFormValues, "requiresCurrentPassword">;
export type ChangePasswordFormErrors = FieldErrors<ChangePasswordField>;

export function validateChangePasswordForm(values: ChangePasswordFormValues): ChangePasswordFormErrors {
  return compact({
    currentPassword: values.requiresCurrentPassword ? validateCurrentPassword(values.currentPassword) : null,
    newPassword: validateNewPassword(values.newPassword),
    confirmPassword: !values.confirmPassword
      ? "Please confirm your new password"
      : values.confirmPassword !== values.newPassword
        ? "Passwords do not match"
        : null,
  });
}

export interface ProfileFormValues {
  username: string;
  displayName: string;
}

export type ProfileField = keyof ProfileFormValues;
export type ProfileFormErrors = FieldErrors<ProfileField>;

export function validateProfileForm(values: ProfileFormValues): ProfileFormErrors {
  return compact({
    username: validateUsername(values.username).error,
    displayName: validateDisplayName(values.displayName),
  });
}

export interface DeleteAccountFormValues {
  typedUsername: string;
  username: string;
  password: string;
  requiresPassword: boolean;
}

export type DeleteAccountField = "username" | "password";
export type DeleteAccountFormErrors = FieldErrors<DeleteAccountField>;

export function validateDeleteAccountForm(values: DeleteAccountFormValues): DeleteAccountFormErrors {
  return compact({
    username:
      values.typedUsername.trim().toLowerCase() !== values.username ? "Username does not match" : null,
    password: values.requiresPassword && !values.password ? "Password is required" : null,
  });
}

export type SurveyFamiliarity = "played" | "heard_not_played" | "never";

export interface SurveyFormValues {
  marioPartyFamiliarity: SurveyFamiliarity | "";
  is42Student: boolean | null;
  intraUsername: string;
}

export interface SurveyFormErrors {
  general?: string;
  intraUsername?: string;
}

export function validateSurveyForm(values: SurveyFormValues): SurveyFormErrors {
  if (!values.marioPartyFamiliarity) {
    return { general: "Please answer the first question." };
  }

  if (values.is42Student === null) {
    return { general: "Please answer the second question." };
  }

  if (values.is42Student) {
    const intraUsername = values.intraUsername.trim();

    if (!intraUsername) {
      return {
        general: "Please enter your intra username.",
        intraUsername: "Intra username is required",
      };
    }

    if (intraUsername.length > 64) {
      return {
        general: "Intra username must be at most 64 characters.",
        intraUsername: "Intra username must be at most 64 characters",
      };
    }
  }

  return {};
}
