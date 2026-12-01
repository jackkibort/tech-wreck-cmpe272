# /secrets: HashiCorp Vault (owner: Jack)

Vault stores all runtime credentials, OIDC client secrets, and the LDAP bind account so no secret ever appears in Git, Compose files, images, or logs (Section 0.7).

## Contents

| Path | Purpose |
|---|---|
| `compose.yaml` | Area Compose file: `vault` service on the internal `app` network, `vault-data` volume |
| `compose.dev.yaml` | Developer override publishing `127.0.0.1:8200` for running `init-and-seed.sh` |
| `config/vault.hcl` | File storage backend (`/vault/file`), HTTP listener on `8200` (internal network only) |
| `policies/securehr-api.hcl` | Read-only access to `secret/data/securehr/api/*` |
| `policies/securehr-docs.hcl` | Read-only access to `secret/data/securehr/docs/*` |
| `scripts/init-and-seed.sh` | Idempotently initializes, unseals, configures AppRoles, and seeds required paths |

## Pinned versions

| Component | Version |
|---|---|
| Vault image | `hashicorp/vault:1.20.4` |

## How to run

```bash
docker compose -p securehr-prod -f secrets/compose.yaml -f secrets/compose.dev.yaml up -d
VAULT_ADDR=http://127.0.0.1:8200 secrets/scripts/init-and-seed.sh
```

After a container restart, re-run `secrets/scripts/init-and-seed.sh` to unseal Vault using the key stored in the git-ignored `secrets/.vault-init.json`.

## How to verify

```bash
VAULT_ADDR=http://127.0.0.1:8200 vault status
```

Confirm `Initialized: true`, `Sealed: false`, and `API_VAULT_ROLE_ID` / `DOCS_VAULT_ROLE_ID` in `.env` authenticate only to their own secret subtrees.

## Secret paths (Section 0.7)

| Path | Keys | Reader |
|---|---|---|
| `secret/securehr/api/db` | `username`, `password` | `securehr-api` AppRole |
| `secret/securehr/api/migrator` | `username`, `password` | Operator (`api-migrate`) |
| `secret/securehr/docs/db` | `username`, `password` | `securehr-docs` AppRole |
| `secret/securehr/docs/db-staging` | `username`, `password` | `securehr-docs` AppRole |
| `secret/securehr/docs/migrator` | `username`, `password` | Operator (`docs-migrate`) |
| `secret/securehr/identity/ldap-bind` | `username`, `password` | Keycloak LDAP federation setup |
| `secret/securehr/clients/jenkins` | `client_secret` | Jenkins OIDC config |
| `secret/securehr/clients/grafana` | `client_secret` | Grafana OIDC config |
| `secret/securehr/clients/github-idp` | `client_id`, `client_secret` | Keycloak GitHub broker |
| `secret/securehr/ci` | `github_username`, `github_token`, `e2e_env` | `ci/scripts/fetch-ci-secrets.sh` |

## Design decisions and patterns

- **Least-privilege AppRole isolation:** Each API authenticates with its own `role_id` and `secret_id` and is restricted by HCL policy to its own KV v2 prefix (`docs/decisions/secrets-2026-11-22-vault-approle-least-privilege.md`).
- **Fail-closed secret delivery:** Both Spring Boot services use `spring-cloud-starter-vault-config` with `fail-fast: true` and no fallback database credentials.
