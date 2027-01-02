// Print the pairing code of Dojo, as displayed by its Maintenance Tool. It's run inside the nodejs container.

import { readFileSync } from "node:fs";

const api = "http://127.0.0.1:8080";

async function request(path, options) {
  const response = await fetch(api + path, { ...options, signal: AbortSignal.timeout(15000) });
  if (!response.ok) throw new Error(`Dojo answered ${response.status} to ${path}`);
  return response.json();
}

try {
  const login = await request("/auth/login", {
    method: "POST",
    body: new URLSearchParams({ apikey: process.env.NODE_ADMIN_KEY }),
  });
  const code = await request(`/${process.env.NODE_PREFIX_SUPPORT}/pairing`, {
    headers: { Authorization: `Bearer ${login.authorizations.access_token}` },
  });
  if (!code.pairing?.apikey) throw new Error("Dojo didn't return a pairing code");

  // Dojo doesn't include its own address, which is added by the Maintenance Tool
  const address = readFileSync("/var/lib/tor/hsv3dojo/hostname", "utf8").trim();
  code.pairing.url = `http://${address}${process.env.COMMON_BTC_NETWORK === "testnet" ? "/test/v2" : "/v2"}`;
  console.log(JSON.stringify(code));
} catch (error) {
  console.error(`The pairing code isn't available: ${error.message}`);
  process.exitCode = 1;
}
