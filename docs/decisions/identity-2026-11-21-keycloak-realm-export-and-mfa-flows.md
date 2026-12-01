# Custom browser flow with role-conditional OTP subflows and sanitized realm export

- **Who:** Jack
- **Date:** 2026-11-21
- **What:** Keycloak imports `identity/realm/securehr-realm.json` (with secrets stripped) on initial boot, using a custom `securehr-browser` authentication flow where `securehr-mfa-hr` and `securehr-mfa-auditor` run as conditional OTP subflows after password authentication. `identity/scripts/configure-identity.sh` injects Vault secrets and re-exports the sanitized realm JSON.
- **Why:** Copying the built-in browser flow leaves a default `Browser - Conditional OTP` step active, which prompted MFA users twice. Nesting explicit role-conditioned subflows with ordered priorities enforces single-prompt TOTP MFA for `HR_ADMIN` and `AUDITOR` (Section 0.5) while keeping the realm reproducible without committing secrets (Section 8.3).
