# The portal keeps tokens in memory and renews them with refresh tokens

- **Who:** Arthi
- **Date:** 2026-11-25
- **What:** oidc-client-ts stores the user in `InMemoryWebStorage`; renewal uses the refresh token
  (`automaticSilentRenew`), and the session-monitor iframe is off. A page reload signs in again
  silently through the Keycloak SSO session.
- **Why:** Section 4.3 requires tokens in memory only, so nothing script-readable survives in
  localStorage or sessionStorage. Avoiding hidden iframes lets the edge's Content-Security-Policy set
  `frame-src 'none'` and `frame-ancestors 'none'`.
