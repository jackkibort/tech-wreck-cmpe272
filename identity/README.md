# /identity: Keycloak SSO & Identity Provider (owner: Jack)

Keycloak (`realm: securehr`) federates users and groups from LLDAP (Section 0.4), enforces conditional OTP MFA for `HR_ADMIN` and `AUDITOR`, provides GitHub identity brokering with mandatory directory account linking, and issues OIDC tokens to the portal, APIs, Jenkins, and Grafana (Section 0.5).

## Contents

| Path | Purpose |
|---|---|
| `compose.yaml` | Area Compose file: `keycloak` and `keycloak-db` services |
| `compose.dev.yaml` | Developer override publishing `127.0.0.1:8081` for bootstrapping and local token checks |
| `realm/securehr-realm.json` | Sanitized realm export (secrets removed) imported automatically on first boot |
| `scripts/configure-identity.sh` | Configures realm, LDAP mappers, MFA, clients, and GitHub IdP using Vault secrets, then exports the sanitized realm JSON |

## Pinned versions

| Component | Version |
|---|---|
| Keycloak image | `quay.io/keycloak/keycloak:26.1.4` |
| PostgreSQL image | `postgres:16.8-alpine` |

## How to run

```bash
docker compose -p securehr-prod --env-file .env -f identity/compose.yaml -f identity/compose.dev.yaml up -d
```

Apply runtime secrets from Vault (LDAP bind, client secrets, GitHub IdP) and verify configuration:

```bash
set -a; source .env; set +a
VAULT_ADDR=http://127.0.0.1:8200 \
VAULT_TOKEN="$(jq -r '.root_token' secrets/.vault-init.json)" \
identity/scripts/configure-identity.sh
```

## How to verify

```bash
curl -sk https://auth.securehr.local/realms/securehr/.well-known/openid-configuration | jq -r '.issuer'
```

Confirm the issuer returns `https://auth.securehr.local/realms/securehr`, `demo.hradmin` and `demo.auditor` require TOTP setup on first login, and 5 failed password attempts lock `demo.employee2`.

## Design decisions and patterns

- **Identity Brokering & Federation (Section 12.4):** Keycloak acts as the central OIDC identity broker over read-only LDAP user federation and GitHub OAuth brokering (`first-broker-login` requires linking to an existing directory account).
- **Role-conditional MFA & sanitized realm-as-code:** `securehr-browser` runs ordered conditional OTP subflows for `HR_ADMIN` and `AUDITOR`, while `configure-identity.sh` exports `securehr-realm.json` with secret fields stripped (`docs/decisions/identity-2026-11-21-keycloak-realm-export-and-mfa-flows.md`).
