import { API_URL } from "../api/client";
import { useRegistrationFlow } from "../auth/RegistrationFlowContext";

export default function GoogleButton() {
  const { clearFlow } = useRegistrationFlow();

  function handleClick() {
    // A Google signup uses the callback token instead of the email/password draft.
    clearFlow();
    window.location.assign(`${API_URL}/auth/google`);
  }

  return (
    <button
      type="button"
      onClick={handleClick}
      className="flex w-full items-center justify-center gap-3 rounded-xl border border-line-strong bg-white px-4 py-3 text-sm font-semibold text-slate-900 shadow-lg shadow-black/20 transition hover:bg-slate-100 focus:outline-none focus-visible:ring-2 focus-visible:ring-brand-400/70 focus-visible:ring-offset-2 focus-visible:ring-offset-canvas active:scale-[0.99]"
    >
      <img src="/assets/google.svg" alt="" aria-hidden="true" className="h-5 w-5" />
      Continue with Google
    </button>
  );
}
