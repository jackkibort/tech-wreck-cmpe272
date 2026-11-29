#!/usr/bin/env bash
# Initializes Vault (if uninitialized), unseals it, enables KV v2 + AppRole, creates least-privilege
# policies/AppRoles (Section 0.7), and seeds required paths with generated passwords where absent.
#
# Usage:
#   VAULT_ADDR=http://127.0.0.1:8200 secrets/scripts/init-and-seed.sh
#
# Unseal key and root token are stored in git-ignored secrets/.vault-init.json (mode 600).
set -euo pipefail

: "${VAULT_ADDR:=http://127.0.0.1:8200}"
export VAULT_ADDR

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
secrets_dir="$(cd "${script_dir}/.." && pwd)"
init_file="${secrets_dir}/.vault-init.json"

rand_pw() {
  openssl rand -hex 24
}

# Wait for Vault HTTP listener
for _ in $(seq 1 30); do
  code=$(curl -s -o /dev/null -w '%{http_code}' "${VAULT_ADDR}/v1/sys/health" || true)
  if [[ "$code" =~ ^(200|429|472|473|501|503)$ ]]; then
    break
  fi
  sleep 1
done

initialized=$(curl -s "${VAULT_ADDR}/v1/sys/init" | jq -r '.initialized')
if [[ "$initialized" != "true" ]]; then
  (umask 077 && vault operator init -key-shares=1 -key-threshold=1 -format=json > "$init_file")
  echo "Initialized Vault; keys saved to ${init_file} (git-ignored)."
fi

[[ -f "$init_file" ]] || { echo "Vault is initialized but ${init_file} is missing." >&2; exit 1; }

unseal_key=$(jq -r '.unseal_keys_b64[0]' "$init_file")
root_token=$(jq -r '.root_token' "$init_file")

sealed=$(curl -s "${VAULT_ADDR}/v1/sys/seal-status" | jq -r '.sealed')
if [[ "$sealed" == "true" ]]; then
  vault operator unseal "$unseal_key" >/dev/null
  echo "Vault unsealed."
fi

export VAULT_TOKEN="$root_token"

# Enable KV v2 at secret/ if not present
if ! vault secrets list -format=json | jq -e 'has("secret/")' >/dev/null; then
  vault secrets enable -path=secret -version=2 kv >/dev/null
  echo "Enabled KV v2 at secret/."
fi

# Enable AppRole auth if not present
if ! vault auth list -format=json | jq -e 'has("approle/")' >/dev/null; then
  vault auth enable approle >/dev/null
  echo "Enabled AppRole auth."
fi

# Policies & AppRoles (Section 0.7)
vault policy write securehr-api "${secrets_dir}/policies/securehr-api.hcl" >/dev/null
vault policy write securehr-docs "${secrets_dir}/policies/securehr-docs.hcl" >/dev/null

vault write auth/approle/role/securehr-api \
  token_policies="securehr-api" \
  token_ttl="1h" \
  token_max_ttl="4h" >/dev/null

vault write auth/approle/role/securehr-docs \
  token_policies="securehr-docs" \
  token_ttl="1h" \
  token_max_ttl="4h" >/dev/null

# Helper: write secret only if it does not already exist (idempotent)
seed_if_missing() {
  local path="$1"
  shift
  if ! vault kv get -mount=secret "$path" >/dev/null 2>&1; then
    vault kv put -mount=secret "$path" "$@" >/dev/null
    echo "Seeded secret/${path}"
  else
    echo "Exists  secret/${path} (kept)"
  fi
}

# Database credentials (Section 0.7, 0.8)
seed_if_missing "securehr/api/db" username="securehr_app" password="$(rand_pw)"
seed_if_missing "securehr/api/migrator" username="securehr_migrator" password="$(rand_pw)"
seed_if_missing "securehr/docs/db" username="docs_app" password="$(rand_pw)"
seed_if_missing "securehr/docs/db-staging" username="docs_app_staging" password="$(rand_pw)"
seed_if_missing "securehr/docs/migrator" username="docs_migrator" password="$(rand_pw)"

# LDAP bind & OIDC client secrets (Section 0.7)
seed_if_missing "securehr/identity/ldap-bind" username="ldap-bind" password="$(rand_pw)"
seed_if_missing "securehr/clients/jenkins" client_secret="$(rand_pw)"
seed_if_missing "securehr/clients/grafana" client_secret="$(rand_pw)"
seed_if_missing "securehr/clients/github-idp" client_id="REPLACE_WITH_GITHUB_CLIENT_ID" client_secret="REPLACE_WITH_GITHUB_CLIENT_SECRET"

# CI secrets expected by ci/scripts/fetch-ci-secrets.sh
seed_if_missing "securehr/ci" \
  github_username="REPLACE_WITH_GITHUB_USER" \
  github_token="REPLACE_WITH_GITHUB_PAT" \
  e2e_env="E2E_TARGET=staging"

api_role_id=$(vault read -field=role_id auth/approle/role/securehr-api/role-id)
api_secret_id=$(vault write -f -field=secret_id auth/approle/role/securehr-api/secret-id)
docs_role_id=$(vault read -field=role_id auth/approle/role/securehr-docs/role-id)
docs_secret_id=$(vault write -f -field=secret_id auth/approle/role/securehr-docs/secret-id)

cat <<EOF

--- AppRole Credentials (add to git-ignored root .env) ---
API_VAULT_ROLE_ID=${api_role_id}
API_VAULT_SECRET_ID=${api_secret_id}
DOCS_VAULT_ROLE_ID=${docs_role_id}
DOCS_VAULT_SECRET_ID=${docs_secret_id}
EOF
