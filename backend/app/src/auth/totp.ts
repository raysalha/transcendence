import { generateSecret, generateURI } from "otplib";

export function createTotpSecret() {
  return generateSecret();
}

export function createTotpUri(secret: string, email: string) {
  return generateURI({
    issuer: "Todo App",
    label: email,
    secret,
  });
}
