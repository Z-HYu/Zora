const REDACTED = "[REDACTED]";

const SECRET_KEY = /^(api[_-]?key|token|pairingSecret|privateKey|password|secret)$/i;

const STRING_PATTERNS: RegExp[] = [
  /sk-[A-Za-z0-9]{8,}/g,
  /Bearer\s+[A-Za-z0-9._\-+=/]+/gi,
  /-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z ]*PRIVATE KEY-----/g
];

export function redactText(input: string): string {
  let out = input;
  for (const pattern of STRING_PATTERNS) {
    out = out.replace(pattern, REDACTED);
  }
  return out;
}

export function redactValue<T>(value: T): T {
  if (value === null || value === undefined) return value;
  if (typeof value === "string") {
    return redactText(value) as T;
  }
  if (Array.isArray(value)) {
    return value.map((item) => redactValue(item)) as T;
  }
  if (typeof value === "object") {
    const out: Record<string, unknown> = {};
    for (const [key, child] of Object.entries(value as Record<string, unknown>)) {
      if (SECRET_KEY.test(key) && typeof child === "string") {
        out[key] = REDACTED;
      } else {
        out[key] = redactValue(child);
      }
    }
    return out as T;
  }
  return value;
}
