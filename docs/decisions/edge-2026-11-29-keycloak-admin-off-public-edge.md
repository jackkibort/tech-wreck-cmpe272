# Keycloak administration is not reachable through the edge

- **Who:** Arthi
- **Date:** 2026-11-29
- **What:** On `auth.securehr.local` (and `staging.auth...`) the edge answers 404 for `/admin/`
  (the admin console and admin REST API) and `/realms/master/` (the realm that holds only Keycloak
  administrators). Everything under `/realms/securehr/` is unchanged.
- **Why:** The full-stack run showed the admin console loading through the edge, so anyone who can
  reach the edge could try administrator passwords against the master realm. No user flow needs
  either path: sign-in, MFA, Grafana and Jenkins use only `/realms/securehr/`.
- **How operators reach them:** the local admin port from `identity/compose.dev.yaml`
  (`127.0.0.1` only), as `identity/scripts/configure-identity.sh` already does, or
  `docker compose exec keycloak` as `deploy/compose/reset-demo.sh` does. `seed-documents.sh` takes
  `KEYCLOAK_ADMIN_URL` for this.
