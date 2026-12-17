export type EndpointNetworkClass = "local" | "lan" | "cloud";

function isPrivateIpv4(host: string): boolean {
  const parts = host.split(".");
  if (parts.length !== 4) return false;
  const nums = parts.map((p) => Number(p));
  if (nums.some((n) => !Number.isInteger(n) || n < 0 || n > 255)) return false;
  const [a, b] = nums;
  if (a === 10 || a === 127) return true;
  if (a === 192 && b === 168) return true;
  if (a === 172 && b !== undefined && b >= 16 && b <= 31) return true;
  if (a === 169 && b === 254) return true;
  return false;
}

export function classifyEndpointNetwork(endpoint: string): EndpointNetworkClass {
  const trimmed = endpoint.trim();
  if (!trimmed || trimmed.toLowerCase() === "local") return "local";

  let hostname = "";
  try {
    const parsed = new URL(trimmed.includes("://") ? trimmed : `http://${trimmed}`);
    hostname = parsed.hostname.toLowerCase().replace(/^\[|\]$/g, "");
  } catch {
    return "cloud";
  }

  if (
    hostname === "localhost" ||
    hostname === "127.0.0.1" ||
    hostname === "::1" ||
    hostname === "0.0.0.0"
  ) {
    return "local";
  }
  if (hostname.endsWith(".local") || isPrivateIpv4(hostname)) {
    return "lan";
  }
  return "cloud";
}

export function validateEndpointPrivacy(
  endpoint: string,
  privacyMode: string
): { allowed: boolean; network: EndpointNetworkClass; reason?: string } {
  const network = classifyEndpointNetwork(endpoint);
  if (privacyMode === "local_only" && network !== "local") {
    return {
      allowed: false,
      network,
      reason: `隐私模式 local_only 禁止访问非本机图片端点 (${endpoint})`
    };
  }
  if (privacyMode === "allow_lan" && network === "cloud") {
    return {
      allowed: false,
      network,
      reason: `隐私模式 allow_lan 禁止访问公网云端图片端点 (${endpoint})`
    };
  }
  return { allowed: true, network };
}
