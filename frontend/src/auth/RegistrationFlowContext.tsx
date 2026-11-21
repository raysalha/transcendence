import { createContext, useContext, useMemo, useState, type ReactNode } from "react";

export interface PendingRegistration {
  displayName: string;
  username: string;
  email: string;
  password: string;
}

interface RegistrationFlowContextValue {
  pendingRegistration: PendingRegistration | null;
  startRegistration: (payload: PendingRegistration) => void;
  clearFlow: () => void;
}

const RegistrationFlowContext = createContext<RegistrationFlowContextValue | null>(null);

export function RegistrationFlowProvider({ children }: { children: ReactNode }) {
  const [pendingRegistration, setPendingRegistration] = useState<PendingRegistration | null>(null);

  const value = useMemo<RegistrationFlowContextValue>(
    () => ({
      pendingRegistration,
      startRegistration: (payload) => setPendingRegistration(payload),
      clearFlow: () => setPendingRegistration(null),
    }),
    [pendingRegistration]
  );

  return <RegistrationFlowContext.Provider value={value}>{children}</RegistrationFlowContext.Provider>;
}

export function useRegistrationFlow(): RegistrationFlowContextValue {
  const context = useContext(RegistrationFlowContext);

  if (!context) {
    throw new Error("useRegistrationFlow must be used inside RegistrationFlowProvider");
  }

  return context;
}
