#!/usr/bin/env bash
# Idempotently configures LLDAP via its GraphQL API (Section 0.4, 7.4):
#   1. Adds custom user attribute `emp_no` (INTEGER).
#   2. Creates the 5 directory groups (securehr-employees, securehr-managers,
#      securehr-hr-admins, securehr-auditors, securehr-devs).
#   3. Creates read-only bind account `ldap-bind` using the password from Vault
#      (secret/securehr/identity/ldap-bind).
#   4. Seeds the demo identities from database/README.md + a dev user, and writes their
#      generated passwords into Vault (secret/securehr/identity/demo-users).
#
# Usage:
#   LLDAP_ADMIN_PASSWORD=... VAULT_ADDR=http://127.0.0.1:8200 VAULT_TOKEN=... directory/scripts/seed-directory.sh
set -euo pipefail

: "${LLDAP_URL:=http://127.0.0.1:17170}"
: "${LLDAP_ADMIN_USERNAME:=admin}"
: "${LLDAP_ADMIN_PASSWORD:?Set LLDAP_ADMIN_PASSWORD}"
: "${VAULT_ADDR:=http://127.0.0.1:8200}"
: "${VAULT_TOKEN:?Set VAULT_TOKEN (root or secret-admin token)}"

export VAULT_ADDR VAULT_TOKEN

# Wait for LLDAP HTTP API
for _ in $(seq 1 30); do
  if curl -fsS "${LLDAP_URL}/health" >/dev/null 2>&1 || curl -s -o /dev/null "${LLDAP_URL}/auth/simple/login"; then
    break
  fi
  sleep 1
done

# Authenticate to LLDAP admin endpoint to obtain a bearer token
login_resp=$(curl -fsS -X POST "${LLDAP_URL}/auth/simple/login" \
  -H "Content-Type: application/json" \
  -d "{\"username\":\"${LLDAP_ADMIN_USERNAME}\",\"password\":\"${LLDAP_ADMIN_PASSWORD}\"}")

token=$(echo "$login_resp" | jq -r '.token')
[[ -n "$token" && "$token" != "null" ]] || { echo "Failed to authenticate to LLDAP" >&2; exit 1; }

gql() {
  local query="$1"
  local vars="{}"
  [[ $# -ge 2 && -n "$2" ]] && vars="$2"
  curl -fsS -X POST "${LLDAP_URL}/api/graphql" \
    -H "Authorization: Bearer ${token}" \
    -H "Content-Type: application/json" \
    -d "$(jq -nc --arg q "$query" --argjson v "$vars" '{query: $q, variables: $v}')"
}

# 1. Ensure custom user attribute `emp_no` (INTEGER) exists
schema_resp=$(gql 'query { schema { userSchema { attributes { name } } } }')
if ! echo "$schema_resp" | jq -e '.data.schema.userSchema.attributes[] | select(.name == "emp_no")' >/dev/null; then
  gql 'mutation { addUserAttribute(name: "emp_no", attributeType: INTEGER, isList: false, isVisible: true, isEditable: false) { ok } }' >/dev/null
  echo "Added custom user attribute: emp_no"
else
  echo "Exists  custom user attribute: emp_no"
fi

# 2. Ensure all 5 groups exist (Section 0.4)
groups_resp=$(gql 'query { groups { id displayName } }')
ensure_group() {
  local name="$1"
  if ! echo "$groups_resp" | jq -e --arg n "$name" '.data.groups[] | select(.displayName == $n)' >/dev/null; then
    gql 'mutation($name: String!) { createGroup(name: $name) { id displayName } }' \
      "$(jq -nc --arg name "$name" '{name: $name}')" >/dev/null
    echo "Created group: ${name}"
    groups_resp=$(gql 'query { groups { id displayName } }')
  else
    echo "Exists  group: ${name}"
  fi
}

for g in securehr-employees securehr-managers securehr-hr-admins securehr-auditors securehr-devs; do
  ensure_group "$g"
done

group_id_for() {
  echo "$groups_resp" | jq -r --arg n "$1" '.data.groups[] | select(.displayName == $n) | .id'
}

# Helper to create or update a user, set password, custom emp_no, and group memberships
users_resp=$(gql 'query { users { id groups { id displayName } } }')

upsert_user() {
  local id="$1" email="$2" first="$3" last="$4" emp_no="$5" password="$6"
  shift 6
  local target_groups=("$@")

  if ! echo "$users_resp" | jq -e --arg id "$id" '.data.users[] | select(.id == $id)' >/dev/null; then
    if [[ -n "$emp_no" ]]; then
      gql 'mutation($user: CreateUserInput!) { createUser(user: $user) { id } }' \
        "$(jq -nc --arg id "$id" --arg email "$email" --arg first "$first" --arg last "$last" --argjson emp "$emp_no" \
          '{user: {id: $id, email: $email, firstName: $first, lastName: $last, attributes: [{name: "emp_no", value: [($emp | tostring)]}]}}')" >/dev/null
    else
      gql 'mutation($user: CreateUserInput!) { createUser(user: $user) { id } }' \
        "$(jq -nc --arg id "$id" --arg email "$email" --arg first "$first" --arg last "$last" \
          '{user: {id: $id, email: $email, firstName: $first, lastName: $last}}')" >/dev/null
    fi
    echo "Created user: ${id}"
  else
    echo "Exists  user: ${id}"
  fi

  # Set user password using LLDAP's bundled CLI (registers OPAQUE password verifier)
  docker exec "${LLDAP_CONTAINER:-securehr-prod-ldap-1}" /app/lldap_set_password     --base-url "http://127.0.0.1:17170" --token "$token" --username "$id" --password "$password" >/dev/null

  # Refresh user groups and add any missing memberships
  users_resp=$(gql 'query { users { id groups { id displayName } } }')
  for grp in "${target_groups[@]}"; do
    gid=$(group_id_for "$grp")
    if ! echo "$users_resp" | jq -e --arg id "$id" --arg grp "$grp" \
      '.data.users[] | select(.id == $id) | .groups[] | select(.displayName == $grp)' >/dev/null; then
      gql 'mutation($user: String!, $group: Int!) { addUserToGroup(userId: $user, groupId: $group) { ok } }' \
        "$(jq -nc --arg user "$id" --argjson group "$gid" '{user: $user, group: $group}')" >/dev/null
      echo "  Added ${id} -> ${grp}"
    fi
  done
}

# 3. Read-only Keycloak bind user (password from Vault secret/securehr/identity/ldap-bind)
bind_pass=$(vault kv get -mount=secret -field=password securehr/identity/ldap-bind)
upsert_user "ldap-bind" "ldap-bind@securehr.local" "LDAP" "Bind" "" "$bind_pass" "lldap_strict_readonly"

# 4. Demo users (Section 7.4 + database/README.md)
pw_emp=$(openssl rand -hex 12)
pw_mgr=$(openssl rand -hex 12)
pw_emp2=$(openssl rand -hex 12)
pw_hr=$(openssl rand -hex 12)
pw_aud=$(openssl rand -hex 12)
pw_dev=$(openssl rand -hex 12)

upsert_user "demo.employee"  "demo.employee@securehr.local"  "Patricio" "Bridgland" "10012"  "$pw_emp"  "securehr-employees"
upsert_user "demo.manager"   "demo.manager@securehr.local"   "Leon"     "DasSarma"  "110567" "$pw_mgr"  "securehr-employees" "securehr-managers"
upsert_user "demo.employee2" "demo.employee2@securehr.local" "Uri"      "Lenart"    "10041"  "$pw_emp2" "securehr-employees"
upsert_user "demo.hradmin"   "demo.hradmin@securehr.local"   "Kyoichi"  "Maliniak"  "10005"  "$pw_hr"   "securehr-employees" "securehr-hr-admins"
upsert_user "demo.auditor"   "demo.auditor@securehr.local"   "Alex"     "Auditor"   ""       "$pw_aud"  "securehr-auditors"
upsert_user "demo.dev"       "demo.dev@securehr.local"       "Jack"     "Developer" ""       "$pw_dev"  "securehr-devs"

# Store demo credentials in Vault so E2E and operators can retrieve them without committing secrets
vault kv put -mount=secret securehr/identity/demo-users \
  demo_employee_password="$pw_emp" \
  demo_manager_password="$pw_mgr" \
  demo_employee2_password="$pw_emp2" \
  demo_hradmin_password="$pw_hr" \
  demo_auditor_password="$pw_aud" \
  demo_dev_password="$pw_dev" >/dev/null

echo "Stored demo user passwords in Vault at secret/securehr/identity/demo-users."
