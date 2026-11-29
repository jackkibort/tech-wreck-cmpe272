# /directory: LLDAP Directory Server (owner: Jack)

LLDAP stands in for corporate Active Directory (`dc=securehr,dc=local`, Section 0.4). Keycloak
federates users, groups, and the custom `emp_no` attribute from LLDAP in read-only mode.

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

    # 1. Start LLDAP (requires LLDAP_ADMIN_PASSWORD and LLDAP_JWT_SECRET in .env or environment)
    docker compose -p securehr-prod --env-file .env -f directory/compose.yaml -f directory/compose.dev.yaml up -d

    # 2. Seed custom attribute, groups, bind account, and demo users (requires Vault unsealed)
    LLDAP_ADMIN_PASSWORD='<from .env>' \
    VAULT_ADDR=http://127.0.0.1:8200 \
    VAULT_TOKEN="$(jq -r '.root_token' secrets/.vault-init.json)" \
    directory/scripts/seed-directory.sh
