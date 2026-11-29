# The edge overwrites X-Forwarded-For and validates X-Request-ID

- **Who:** Arthi
- **Date:** 2026-11-25
- **What:** The edge sets `X-Forwarded-For` to the client address instead of appending to it, and
  keeps an incoming `X-Request-ID` only if it matches `[A-Za-z0-9._-]{8,64}` (otherwise it
  generates one).
- **Why:** The edge is the first hop, so any `X-Forwarded-For` a client sends is forged; appending
  would let an attacker choose the `source_ip` written to audit events. Unchecked request IDs would
  let a client inject text into every downstream log line.
