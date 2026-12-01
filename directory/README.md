# /directory: LLDAP Directory Server (owner: Jack)

LLDAP stands in for corporate Active Directory (`dc=securehr,dc=local`, Section 0.4). Keycloak federates users, groups, and the custom `emp_no` attribute from LLDAP in read-only mode.

## Contents

| Path | Purpose |
|---|---|
| `compose.yaml` | Area Compose file: `ldap` service on `directory` and `edge` networks, `ldap-data` volume |
| `compose.dev.yaml` | Developer override publishing `127.0.0.1:3890` and `127.0.0.1:17170` for seeding |
| `scripts/seed-directory.sh` | Creates `emp_no` schema attribute, 5 groups, `ldap-bind` user, and demo identities |

## Pinned versions

| Component | Version |
|---|---|
| LLDAP image | `lldap/lldap:v0.6.1` |

## How to run

```bash
docker compose -p securehr-prod --env-file .env -f directory/compose.yaml -f directory/compose.dev.yaml up -d
```

Seed the custom attribute, groups, read-only bind account, and demo users (requires Vault unsealed):

```bash
LLDAP_ADMIN_PASSWORD='<from .env>' \
VAULT_ADDR=http://127.0.0.1:8200 \
VAULT_TOKEN="$(jq -r '.root_token' secrets/.vault-init.json)" \
directory/scripts/seed-directory.sh
```

## How to verify

```bash
docker compose -p securehr-prod -f directory/compose.yaml ps
```

Confirm `ldap` is `healthy` and `https://directory.securehr.local` loads the LLDAP admin UI.

## Design decisions and patterns

- **Single source of truth (Identity Federation):** LLDAP holds all user accounts, group memberships (`securehr-employees`, `securehr-managers`, `securehr-hr-admins`, `securehr-auditors`, `securehr-devs`), and custom integer attribute `emp_no` (`docs/decisions/directory-2026-11-20-lldap-emp-no-schema-attribute.md`).
- **Least-privilege bind account:** Keycloak connects via a dedicated read-only service account (`ldap-bind`) whose password is generated at seed time and stored in Vault (`secret/securehr/identity/ldap-bind`).
