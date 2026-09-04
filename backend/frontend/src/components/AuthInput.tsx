interface AuthInputProps {
    id: string;
    label: string;
    type?: "text" | "email" | "password";
    placeholder?: string;
    onChange?: (event: any) => void;
}

export default function AuthInput({
    id,
    label,
    type = "text",
    placeholder,
    onChange,
}: AuthInputProps) {
    return (
        <div>
            <label
                htmlFor={id}
                className="mb-2 block text-sm font-medium text-slate-300"
            >
                {label}
            </label>

            <input
                id={id}
                name={id}
                type={type}
                placeholder={placeholder}
                onChange={onChange}
                className="w-full rounded-lg border border-slate-700 bg-slate-950 px-4 py-3 text-sm text-white outline-none transition placeholder:text-slate-600 focus:border-blue-500 focus:ring-2 focus:ring-blue-500/20"
            />
        </div>
    );
}

