import { useState } from "react";
import { changePassword, logout } from "../api/auth";
import { useAuth } from "../auth/AuthContext";
import { useNavigate } from "react-router-dom";
import Alert from "../components/ui/Alert";
import Button from "../components/ui/Button";
import { Card, CardHeader } from "../components/ui/Card";
import Input from "../components/ui/Input";
import { PageContainer, PageHeader } from "../components/ui/Page";
import {
  validateChangePasswordForm,
  validateCurrentPassword,
  validateNewPassword,
  type ChangePasswordField,
  type ChangePasswordFormErrors,
} from "../lib/validation";

export default function ChangePassword() {
  const auth = useAuth();
  const navigate = useNavigate();

  const [currentPassword, setCurrentPassword] = useState("");
  const [newPassword, setNewPassword] = useState("");
  const [confirmPassword, setConfirmPassword] = useState("");
  const [fieldErrors, setFieldErrors] = useState<ChangePasswordFormErrors>({});

  const [error, setError] = useState("");
  const [success, setSuccess] = useState("");

  const isGoogleOnly = !auth.user?.hasPassword && auth.user?.hasGoogle;

  function clearFieldError(field: ChangePasswordField) {
    setFieldErrors((current) => ({ ...current, [field]: undefined }));
  }

  async function handleSubmit(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();

    setError("");
    setSuccess("");

    const nextErrors = validateChangePasswordForm({
      currentPassword,
      newPassword,
      confirmPassword,
      requiresCurrentPassword: !isGoogleOnly,
    });

    setFieldErrors(nextErrors);

    if (Object.keys(nextErrors).length > 0) return;

    try {
      const result = await changePassword(
        isGoogleOnly ? undefined : currentPassword,
        newPassword,
        auth.accessToken ?? "",
      );

      setCurrentPassword("");
      setNewPassword("");
      setConfirmPassword("");
      setSuccess(result.message);
      await logout(auth.accessToken);
      auth.logout();
      navigate("/login");
    } catch (error) {
      setError(error instanceof Error ? error.message : "Could not update your password");
    }
  }

  return (
    <PageContainer width="4xl">
      <PageHeader
        backTo="/settings"
        backLabel="Back to settings"
        eyebrow="Security"
        title={isGoogleOnly ? "Set a password" : "Change password"}
        description={
          isGoogleOnly
            ? "Set a password so you can also sign in with your email."
            : "Update your password to keep your account secure."
        }
      />

      <div className="grid gap-6 lg:grid-cols-[1fr_18rem] lg:items-start">
        <Card padding="lg">
          <form onSubmit={handleSubmit} className="space-y-5" noValidate>
            {!isGoogleOnly && (
              <Input
                id="currentPassword"
                label="Current password"
                type="password"
                value={currentPassword}
                error={fieldErrors.currentPassword}
                onChange={(event) => {
                  setCurrentPassword(event.target.value);
                  clearFieldError("currentPassword");
                }}
                onBlur={() =>
                  setFieldErrors((current) => ({
                    ...current,
                    currentPassword: validateCurrentPassword(currentPassword) ?? undefined,
                  }))
                }
                placeholder="Enter your current password"
                autoComplete="current-password"
              />
            )}

            <Input
              id="newPassword"
              label="New password"
              type="password"
              value={newPassword}
              error={fieldErrors.newPassword}
              onChange={(event) => {
                setNewPassword(event.target.value);
                setFieldErrors((current) => ({
                  ...current,
                  newPassword: undefined,
                  confirmPassword: undefined,
                }));
              }}
              onBlur={() =>
                setFieldErrors((current) => ({
                  ...current,
                  newPassword: validateNewPassword(newPassword) ?? undefined,
                }))
              }
              placeholder="At least 8 characters"
              autoComplete="new-password"
              maxLength={128}
            />

            <Input
              id="confirmPassword"
              label="Confirm new password"
              type="password"
              value={confirmPassword}
              error={fieldErrors.confirmPassword}
              onChange={(event) => {
                setConfirmPassword(event.target.value);
                clearFieldError("confirmPassword");
              }}
              onBlur={() =>
                setFieldErrors((current) => ({
                  ...current,
                  confirmPassword: !confirmPassword
                    ? "Please confirm your new password"
                    : confirmPassword !== newPassword
                      ? "Passwords do not match"
                      : undefined,
                }))
              }
              placeholder="Repeat your new password"
              autoComplete="new-password"
              maxLength={128}
            />

            {error && <Alert variant="danger">{error}</Alert>}
            {success && <Alert variant="success">{success}</Alert>}

            <Button type="submit" size="lg" fullWidth>
              {isGoogleOnly ? "Set password" : "Change password"}
            </Button>
          </form>
        </Card>

        <Card>
          <CardHeader title="Password tips" description="A strong password keeps your party safe." />
          <ul className="mt-4 space-y-3 text-sm text-ink-muted">
            <li className="flex gap-2">
              <span className="text-emerald-400">✓</span> At least 8 characters
            </li>
            <li className="flex gap-2">
              <span className="text-emerald-400">✓</span> Use a password you don't use elsewhere
            </li>
            <li className="flex gap-2">
              <span className="text-emerald-400">✓</span> Consider enabling two-factor authentication
            </li>
          </ul>
        </Card>
      </div>
    </PageContainer>
  );
}
