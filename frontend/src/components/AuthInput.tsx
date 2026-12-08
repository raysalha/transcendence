import Input, { type InputProps } from "./ui/Input";

interface AuthInputProps extends Omit<InputProps, "id"> {
  id: string;
}

export default function AuthInput({ id, ...props }: AuthInputProps) {
  return <Input id={id} name={props.name ?? id} {...props} />;
}
