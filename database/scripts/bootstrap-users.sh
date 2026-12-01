#!/usr/bin/env bash
# Creates (or rotates) the two least-privilege database users from Section 0.8:
#   securehr_app       SELECT only on employees, TLS required. Used by the running api.
#   securehr_migrator  schema changes only (indexes via Flyway, history in securehr_flyway).
#                      Never used by the running api.
#
# Users are created here rather than in a Flyway migration because user creation needs root
# and passwords must never be stored in migration history (see /docs/decisions).
#
# Vault is the source of truth for both passwords (Section 0.7): secrets/scripts/init-and-seed.sh
# seeds secret/securehr/api/db and secret/securehr/api/migrator, and this script sets the MySQL
# users to match. For each user the password is, in order:
#   1. SECUREHR_APP_DB_PASSWORD / SECUREHR_MIGRATOR_DB_PASSWORD from the caller's shell;
#   2. the value already in Vault;
#   3. a newly generated one.
# Whatever is used is written back to Vault when it did not come from there, so MySQL and Vault
# always agree and a re-run changes nothing. Vault is found like docs-api/scripts/bootstrap-db.sh
# does: VAULT_TOKEN, else the root token in secrets/.vault-init.json, at VAULT_ADDR (default
# http://127.0.0.1:8200, published by secrets/compose.dev.yaml). Without Vault, generated
# passwords are printed once and must be stored by the operator. Nothing is written to disk.

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

APP_USER="securehr_app"
MIGRATOR_USER="securehr_migrator"
FLYWAY_SCHEMA="securehr_flyway"
APP_SECRET_PATH="securehr/api/db"
MIGRATOR_SECRET_PATH="securehr/api/migrator"
VAULT_INIT_FILE="${REPO_ROOT}/secrets/.vault-init.json"

generate_password() {
  openssl rand -hex 24
}

# Passwords are embedded in SQL sent over stdin, so restrict them to a quote-free alphabet.
validate_password() {
  [[ "$1" =~ ^[A-Za-z0-9._~+=-]{16,}$ ]] || die "Passwords must be 16+ chars of [A-Za-z0-9._~+=-]"
}

user_sql() {
  local app_password="$1" migrator_password="$2"
  cat <<SQL
CREATE USER IF NOT EXISTS '${APP_USER}'@'%' IDENTIFIED BY '${app_password}' REQUIRE SSL;
ALTER USER '${APP_USER}'@'%' IDENTIFIED BY '${app_password}' REQUIRE SSL;
-- Revoke first so re-runs converge to exactly these grants (GRANT is additive).
REVOKE IF EXISTS ALL PRIVILEGES ON employees.* FROM '${APP_USER}'@'%';
GRANT SELECT ON employees.* TO '${APP_USER}'@'%';

CREATE USER IF NOT EXISTS '${MIGRATOR_USER}'@'%' IDENTIFIED BY '${migrator_password}' REQUIRE SSL;
ALTER USER '${MIGRATOR_USER}'@'%' IDENTIFIED BY '${migrator_password}' REQUIRE SSL;
-- Index changes only on the dataset; it can never write employee data.
REVOKE IF EXISTS ALL PRIVILEGES ON employees.* FROM '${MIGRATOR_USER}'@'%';
GRANT SELECT, ALTER, INDEX ON employees.* TO '${MIGRATOR_USER}'@'%';
-- Flyway's history table lives in its own schema so the original database gains no tables.
CREATE DATABASE IF NOT EXISTS ${FLYWAY_SCHEMA};
GRANT ALL PRIVILEGES ON ${FLYWAY_SCHEMA}.* TO '${MIGRATOR_USER}'@'%';
SQL
}

# Sets VAULT_ADDR and VAULT_TOKEN when Vault can be used; returns non-zero otherwise.
find_vault() {
  if [[ -z "${VAULT_TOKEN:-}" && -f "${VAULT_INIT_FILE}" ]]; then
    VAULT_TOKEN="$(sed -n 's/.*"root_token"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "${VAULT_INIT_FILE}")"
  fi
  [[ -n "${VAULT_TOKEN:-}" ]] || return 1
  # .env names Vault by its in-network address; from the host it is the published port.
  if [[ -z "${VAULT_ADDR:-}" || "${VAULT_ADDR}" == "http://vault:8200" ]]; then
    VAULT_ADDR="http://127.0.0.1:8200"
  fi
  # Shell redirection, not curl --output /dev/null: lib.sh disables Git Bash path conversion,
  # so Windows curl would treat /dev/null as a file path.
  curl --fail --silent --header "X-Vault-Token: ${VAULT_TOKEN}" \
    "${VAULT_ADDR%/}/v1/sys/health" >/dev/null || die "Vault token found but ${VAULT_ADDR} is not reachable"
}

# Prints the password stored at secret/<path>, or nothing if the secret does not exist.
vault_read_password() {
  local path="$1" body
  body="$(curl --silent --header "X-Vault-Token: ${VAULT_TOKEN}" \
    "${VAULT_ADDR%/}/v1/secret/data/${path}")" || die "Could not read secret/${path}"
  # Passwords use a quote-free alphabet (validate_password), so a strict match is enough.
  printf '%s' "${body}" | sed -n 's/.*"password"[[:space:]]*:[[:space:]]*"\([A-Za-z0-9._~+=-]*\)".*/\1/p'
}

vault_write_credentials() {
  local path="$1" username="$2" password="$3"
  curl --fail --silent --show-error \
    --header "X-Vault-Token: ${VAULT_TOKEN}" \
    --request POST \
    --data "{\"data\":{\"username\":\"${username}\",\"password\":\"${password}\"}}" \
    "${VAULT_ADDR%/}/v1/secret/data/${path}" >/dev/null
}

# Chooses one user's password (see the header) and keeps Vault in step. Sets REPLY_PASSWORD and
# REPLY_SOURCE (caller, vault or generated).
resolve_password() {
  local override="$1" path="$2" username="$3" stored=""
  if [[ "${use_vault}" == true ]]; then
    stored="$(vault_read_password "${path}")"
  fi
  if [[ -n "${override}" ]]; then
    REPLY_PASSWORD="${override}"; REPLY_SOURCE=caller
  elif [[ -n "${stored}" ]]; then
    REPLY_PASSWORD="${stored}"; REPLY_SOURCE=vault
  else
    REPLY_PASSWORD="$(generate_password)"; REPLY_SOURCE=generated
  fi
  validate_password "${REPLY_PASSWORD}"
  if [[ "${use_vault}" == true && "${REPLY_PASSWORD}" != "${stored}" ]]; then
    vault_write_credentials "${path}" "${username}" "${REPLY_PASSWORD}"
    log "Stored ${username} credentials in Vault at secret/${path}."
  elif [[ "${use_vault}" == true ]]; then
    log "Using ${username} password from Vault (secret/${path})."
  fi
}

main() {
  use_vault=false
  if find_vault; then
    use_vault=true
  else
    log "Vault not configured (no VAULT_TOKEN or secrets/.vault-init.json); passwords stay local."
  fi

  resolve_password "${SECUREHR_APP_DB_PASSWORD:-}" "${APP_SECRET_PATH}" "${APP_USER}"
  local app_password="${REPLY_PASSWORD}" app_source="${REPLY_SOURCE}"
  resolve_password "${SECUREHR_MIGRATOR_DB_PASSWORD:-}" "${MIGRATOR_SECRET_PATH}" "${MIGRATOR_USER}"
  local migrator_password="${REPLY_PASSWORD}" migrator_source="${REPLY_SOURCE}"

  compose up -d mysql
  wait_for_mysql
  user_sql "${app_password}" "${migrator_password}" | mysql_root
  log "Users ${APP_USER} and ${MIGRATOR_USER} created or rotated."

  if [[ "${use_vault}" == false ]]; then
    if [[ "${app_source}" == generated ]]; then
      log "Store this generated app password now; it is not shown again:"
      printf '%s password: %s\n' "${APP_USER}" "${app_password}" >&2
    fi
    if [[ "${migrator_source}" == generated ]]; then
      log "Store this generated migrator password now; it is not shown again:"
      printf '%s password: %s\n' "${MIGRATOR_USER}" "${migrator_password}" >&2
    fi
  fi
}

main "$@"
