interface AuthHeaderProps {
    title: string;
    subtitle: string;
}

export default function AuthHeader({ title, subtitle }: AuthHeaderProps) {
    return (
        <div className="mb-8 text-center">
            <div className="mx-auto mb-4 flex h-12 w-12 items-center justify-center rounded-xl bg-blue-600 shadow-lg shadow-blue-600/20">
                <span className="text-xl font-bold">42</span>
            </div>

            <h1 className="text-3xl font-bold tracking-tight">{title}</h1>

            <p className="mt-2 text-sm text-slate-400">{subtitle}</p>
        </div>
    );
}

