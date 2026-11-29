# Staging borrows production services through one shared network

- **Who:** Arthi
- **Date:** 2026-11-28
- **What:** A network with the fixed name `securehr-shared`, created by `securehr-prod`, joined only by
  the services staging borrows (mysql, vault, docs-db) and by staging's api and docs-api
  (`deploy/compose/compose.staging.yaml`). Staging reaches Keycloak through the host, where the
  production edge publishes 443.
- **Why:** Section 11.3 has staging share production's data, secrets and identity services, but
  each Compose project gets its own networks, so staging's api could not find mysql or vault.
  Sharing every network instead would put two services named `api` on one network, and Docker would
  send production traffic to either. Tested with both projects running: staging's api reached
  production's mysql; production's edge sent 20 of 20 requests to production's api and staging's edge
  20 of 20 to staging's.
