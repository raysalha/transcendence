import { Link } from "react-router-dom";

interface AuthFooterProps {
    text: string;
    linkText: string;
    to: string;
}

export default function AuthFooter({ text, linkText, to }: AuthFooterProps) {
    return (
        <p className="mt-6 text-center text-sm text-slate-500">
            {text}{" "}
            <Link
                to={to}
                className="font-medium text-blue-400 hover:text-blue-300"
            >
                {linkText}
            </Link>
        </p>
    );
}

