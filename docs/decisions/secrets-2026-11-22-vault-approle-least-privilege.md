# Authenticate APIs to Vault with dedicated per-service AppRoles and path policies

- **Who:** Jack
- **Date:** 2026-11-22
- **What:** Vault uses file storage (`secrets/config/vault.hcl`) on the internal `app` network and defines two AppRoles (`securehr-api` and `securehr-docs`) bound to separate read-only policies (`secret/data/securehr/api/*` and `secret/data/securehr/docs/*`). Both Spring Boot APIs load database credentials via `spring-cloud-starter-vault-config` with `fail-fast: true`.
- **Why:** Section 0.7 and Section 8.5 forbid storing database credentials or client secrets in Git, Compose files, or images, and require each API to read only its own secret subtree. Failing fast ensures neither API starts with empty or fallback credentials if Vault is sealed or misconfigured.
