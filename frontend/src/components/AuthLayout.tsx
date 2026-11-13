import type { ReactNode } from "react";
import Brand from "./ui/Brand";

export default function AuthLayout({ children }: { children: ReactNode }) {
  return (
    <div className="flex w-full flex-1 items-center justify-center px-4 py-10 sm:py-14">
      <div className="w-full max-w-md">
        <div className="mb-8 flex justify-center">
          <Brand />
        </div>

        {children}
      </div>
    </div>
  );
}
