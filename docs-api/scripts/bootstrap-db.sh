#!/usr/bin/env bash
# Idempotently creates the staging database (securehr_docs_staging) and the least-privilege
# PostgreSQL roles (docs_app and docs_app_staging) using the passwords stored in Vault
# (secret/securehr/docs/db and secret/securehr/docs/db-staging).
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/../.."

_caller_vault_addr="${VAULT_ADDR:-}"
ENV_FILE="${ENV_FILE:-.env}"
if [[ -f "${ENV_FILE}" ]]; then
  set -a
  source "${ENV_FILE}"
  set +a
fi
if [[ -n "${_caller_vault_addr}" ]]; then
  VAULT_ADDR="${_caller_vault_addr}"
elif [[ "${VAULT_ADDR:-}" == "http://vault:8200" ]]; then
  VAULT_ADDR="http://127.0.0.1:8200"
fi

PROJECT="${COMPOSE_PROJECT_NAME:-securehr-prod}"
VAULT_ADDR="${VAULT_ADDR:-http://127.0.0.1:8200}"
VAULT_TOKEN="${VAULT_TOKEN:-}"

if [[ -z "${VAULT_TOKEN}" && -f secrets/.vault-init.json ]]; then
  VAULT_TOKEN="$(jq -r '.root_token' secrets/.vault-init.json)"
fi
: "${VAULT_TOKEN:?Set VAULT_TOKEN before running bootstrap-db.sh}"

read_vault_pw() {
  local path="$1"
  curl -fsS -H "X-Vault-Token: ${VAULT_TOKEN}" \
    "${VAULT_ADDR%/}/v1/secret/data/${path}" | jq -r '.data.data.password'
}

DOCS_APP_PASSWORD="${DOCS_APP_PASSWORD:-$(read_vault_pw securehr/docs/db)}"
DOCS_APP_STAGING_PASSWORD="${DOCS_APP_STAGING_PASSWORD:-$(read_vault_pw securehr/docs/db-staging)}"

[[ -n "${DOCS_APP_PASSWORD}" && "${DOCS_APP_PASSWORD}" != "null" ]] || { echo "Missing password at secret/securehr/docs/db" >&2; exit 1; }
[[ -n "${DOCS_APP_STAGING_PASSWORD}" && "${DOCS_APP_STAGING_PASSWORD}" != "null" ]] || { echo "Missing password at secret/securehr/docs/db-staging" >&2; exit 1; }

compose() {
  docker compose -p "${PROJECT}" --env-file "${ENV_FILE}" -f deploy/compose/compose.yaml "$@"
}

compose up -d docs-db
for _ in $(seq 1 30); do
  if compose exec -T docs-db pg_isready -U securehr_docs -d securehr_docs >/dev/null 2>&1; then
    break
  fi
  sleep 1
done

compose exec -T docs-db psql -v ON_ERROR_STOP=1 -U securehr_docs -d securehr_docs \
  -v app_pw="${DOCS_APP_PASSWORD}" \
  -v staging_pw="${DOCS_APP_STAGING_PASSWORD}" <<'SQL'
SELECT 'CREATE DATABASE securehr_docs_staging OWNER securehr_docs'
WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = 'securehr_docs_staging')\gexec

SELECT format(
  CASE WHEN EXISTS (SELECT FROM pg_roles WHERE rolname = 'docs_app')
    THEN 'ALTER ROLE docs_app WITH LOGIN PASSWORD %L'
    ELSE 'CREATE ROLE docs_app LOGIN PASSWORD %L'
  END,
  :'app_pw'
)\gexec

SELECT format(
  CASE WHEN EXISTS (SELECT FROM pg_roles WHERE rolname = 'docs_app_staging')
    THEN 'ALTER ROLE docs_app_staging WITH LOGIN PASSWORD %L'
    ELSE 'CREATE ROLE docs_app_staging LOGIN PASSWORD %L'
  END,
  :'staging_pw'
)\gexec

GRANT CONNECT ON DATABASE securehr_docs TO docs_app;
GRANT CONNECT ON DATABASE securehr_docs_staging TO docs_app_staging;
SQL

for db_role in "securehr_docs:docs_app" "securehr_docs_staging:docs_app_staging"; do
  db="${db_role%%:*}"
  role="${db_role##*:}"
  compose exec -T docs-db psql -v ON_ERROR_STOP=1 -U securehr_docs -d "${db}" <<SQL
GRANT USAGE, CREATE ON SCHEMA public TO ${role};
GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA public TO ${role};
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public TO ${role};
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL PRIVILEGES ON TABLES TO ${role};
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL PRIVILEGES ON SEQUENCES TO ${role};
SQL
done

echo "Configured docs-db roles (docs_app, docs_app_staging) and databases (securehr_docs, securehr_docs_staging)."
