import type { ChangeEvent } from "react";
import Input from "./ui/Input";

interface AuthInputProps {
  id: string;
  label: string;
  type?: "text" | "email" | "password";
  placeholder?: string;
  autoComplete?: string;
  onChange?: (event: ChangeEvent<HTMLInputElement>) => void;
}

export default function AuthInput({ id, label, type = "text", placeholder, autoComplete, onChange }: AuthInputProps) {
  return (
    <Input
      id={id}
      name={id}
      label={label}
      type={type}
      placeholder={placeholder}
      autoComplete={autoComplete}
      onChange={onChange}
    />
  );
}
