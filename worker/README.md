# AVl-T Connect color advisor (Cloudflare Worker)

A small proxy between the app and Gemini. **The Gemini API key lives only here, as an encrypted Worker secret.** It is never in the app, the repo, `wrangler.toml` or any config file.

What it enforces:
- Callers must send a valid **Firebase ID token** for project `avl-t-connect` (the app signs in anonymously, so users never log in).
- Only a whitelist of fields is accepted (room, daylight, up to 3 moods, optional notes ≤ 200 chars). The prompt is built here, so the endpoint can't be used as a general AI proxy.
- Bodies over 2 KB are rejected. Optional per-user limit of 30 requests/day (KV).
- Errors are generic. Upstream error text and the key are never returned.

## Deploy

```sh
cd worker
npm install
npx wrangler login

# optional but recommended: per-user daily limit
npx wrangler kv namespace create RATE_KV
#   -> paste the printed id into the [[kv_namespaces]] block in wrangler.toml and uncomment it

# store the key as an encrypted secret (you will be prompted to paste it; it is not echoed)
npx wrangler secret put GEMINI_API_KEY

npx wrangler deploy
```

`deploy` prints a URL like `https://avl-t-connect-advisor.<your-subdomain>.workers.dev`.
Put `…/suggest` in `AVl-T Connect/Services/ColorAdvisor.swift` (`AdvisorConfig.endpoint`).
Until that is set, the app uses its built-in offline ideas, so nothing breaks.

## Tests

```sh
npm test                                  # offline: auth, input, output, rate limit, key-leak checks
GEMINI_API_KEY=... npm test               # also makes one live call (key read from the environment only)
```

## Rotating the key
`npx wrangler secret put GEMINI_API_KEY` again with the new key. No app update is needed.
