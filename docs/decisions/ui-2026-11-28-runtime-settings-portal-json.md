# The portal reads its runtime settings from /portal.json

- **Who:** Arthi
- **Date:** 2026-11-28
- **What:** The ui container writes the public issuer URL and client ID to `/portal.json` at start-up,
  and the app loads it before signing in. It was first named `/config.json`.
- **Why:** One image must run in both securehr-prod and securehr-staging (Section 11.3), so the
  settings can't be baked in at build time. The firewall's restricted-file rule (CRS 930130) blocks
  any request for `config.json`, which stopped the portal from loading through the edge; renaming the
  file keeps that rule in force.
