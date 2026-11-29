#!/usr/bin/env bash
# Idempotently configures the `securehr` realm in Keycloak via its Admin REST API (Section 0.5),
# injecting runtime secrets from Vault and exporting a sanitized realm JSON with no secrets.
set -euo pipefail

: "${KEYCLOAK_URL:=http://127.0.0.1:8081}"
: "${KEYCLOAK_ADMIN_USERNAME:?Set KEYCLOAK_ADMIN_USERNAME}"
: "${KEYCLOAK_ADMIN_PASSWORD:?Set KEYCLOAK_ADMIN_PASSWORD}"
: "${SECUREHR_DOMAIN:=securehr.local}"
: "${VAULT_ADDR:=http://127.0.0.1:8200}"
: "${VAULT_TOKEN:?Set VAULT_TOKEN}"

export VAULT_ADDR VAULT_TOKEN

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
realm_file="$(cd "${script_dir}/.." && pwd)/realm/securehr-realm.json"

# Wait for Keycloak
for _ in $(seq 1 45); do
  if curl -fsS "${KEYCLOAK_URL}/realms/master" >/dev/null 2>&1; then
    break
  fi
  sleep 2
done

admin_token() {
  curl -fsS -X POST "${KEYCLOAK_URL}/realms/master/protocol/openid-connect/token" \
    -d "client_id=admin-cli" \
    -d "grant_type=password" \
    -d "username=${KEYCLOAK_ADMIN_USERNAME}" \
    -d "password=${KEYCLOAK_ADMIN_PASSWORD}" | jq -r '.access_token'
}

TOKEN=$(admin_token)
[[ -n "$TOKEN" && "$TOKEN" != "null" ]] || { echo "Failed to get Keycloak admin token" >&2; exit 1; }

kc() {
  local method="$1" path="$2" body="${3:-}" resp code out
  if [[ -n "$body" ]]; then
    resp=$(curl -sS -w '\n%{http_code}' -X "$method" "${KEYCLOAK_URL}/admin${path}" \
      -H "Authorization: Bearer ${TOKEN}" \
      -H "Content-Type: application/json" \
      -d "$body")
  else
    resp=$(curl -sS -w '\n%{http_code}' -X "$method" "${KEYCLOAK_URL}/admin${path}" \
      -H "Authorization: Bearer ${TOKEN}")
  fi
  code=$(echo "$resp" | tail -n1)
  out=$(echo "$resp" | sed '$d')
  if [[ "$code" -ge 400 ]]; then
    echo "Keycloak ${method} ${path} failed (${code}): ${out}" >&2
    return 1
  fi
  printf '%s' "$out"
}

# 1. Create or update `securehr` realm (Section 0.5, 8.3)
realm_payload=$(jq -nc '{
  realm: "securehr",
  displayName: "SecureHR",
  enabled: true,
  loginTheme: "keycloak.v2",
  sslRequired: "external",
  registrationAllowed: false,
  resetPasswordAllowed: false,
  rememberMe: false,
  accessTokenLifespan: 300,
  ssoSessionIdleTimeout: 1800,
  ssoSessionMaxLifespan: 28800,
  bruteForceProtected: true,
  permanentLockout: false,
  failureFactor: 5,
  waitIncrementSeconds: 60,
  maxFailureWaitSeconds: 900,
  eventsEnabled: true,
  eventsListeners: ["jboss-logging"],
  adminEventsEnabled: true,
  adminEventsDetailsEnabled: true
}')

if curl -fsS -H "Authorization: Bearer ${TOKEN}" "${KEYCLOAK_URL}/admin/realms/securehr" >/dev/null 2>&1; then
  kc PUT "/realms/securehr" "$realm_payload" >/dev/null
  echo "Updated realm: securehr"
else
  kc POST "/realms" "$realm_payload" >/dev/null
  echo "Created realm: securehr"
fi

# 2. Ensure realm roles exist (Section 0.5)
for role in EMPLOYEE MANAGER HR_ADMIN AUDITOR SECUREHR_DEV; do
  if ! curl -fsS -H "Authorization: Bearer ${TOKEN}" "${KEYCLOAK_URL}/admin/realms/securehr/roles/${role}" >/dev/null 2>&1; then
    kc POST "/realms/securehr/roles" "$(jq -nc --arg n "$role" '{name: $n}')" >/dev/null
    echo "Created role: ${role}"
  fi
done

# 3. Ensure `realm_access.roles` is included in userinfo + ID token + access token (required by Grafana & Jenkins)
roles_scope_id=$(kc GET "/realms/securehr/client-scopes" | jq -r '.[] | select(.name == "roles") | .id')
realm_roles_mapper=$(kc GET "/realms/securehr/client-scopes/${roles_scope_id}/protocol-mappers/models" | jq '.[] | select(.name == "realm roles")')
if [[ -n "$realm_roles_mapper" ]]; then
  mapper_id=$(echo "$realm_roles_mapper" | jq -r '.id')
  updated_mapper=$(echo "$realm_roles_mapper" | jq '.config["userinfo.token.claim"] = "true" | .config["id.token.claim"] = "true" | .config["access.token.claim"] = "true"')
  kc PUT "/realms/securehr/client-scopes/${roles_scope_id}/protocol-mappers/models/${mapper_id}" "$updated_mapper" >/dev/null
fi

# 4. Create `securehr-claims` client scope for emp_no + audiences (securehr-api, securehr-docs)
scopes_json=$(kc GET "/realms/securehr/client-scopes")
claims_scope_id=$(echo "$scopes_json" | jq -r '.[] | select(.name == "securehr-claims") | .id')
if [[ -z "$claims_scope_id" ]]; then
  kc POST "/realms/securehr/client-scopes" "$(jq -nc '{
    name: "securehr-claims",
    description: "Maps numeric emp_no and API audiences (securehr-api, securehr-docs)",
    protocol: "openid-connect",
    attributes: {"include.in.token.scope": "false", "display.on.consent.screen": "false"}
  }')" >/dev/null
  claims_scope_id=$(kc GET "/realms/securehr/client-scopes" | jq -r '.[] | select(.name == "securehr-claims") | .id')
fi

ensure_scope_mapper() {
  local name="$1" payload="$2"
  local existing_id
  existing_id=$(kc GET "/realms/securehr/client-scopes/${claims_scope_id}/protocol-mappers/models" | jq -r --arg n "$name" '.[] | select(.name == $n) | .id')
  if [[ -z "$existing_id" ]]; then
    kc POST "/realms/securehr/client-scopes/${claims_scope_id}/protocol-mappers/models" "$payload" >/dev/null
  else
    kc PUT "/realms/securehr/client-scopes/${claims_scope_id}/protocol-mappers/models/${existing_id}" \
      "$(echo "$payload" | jq --arg id "$existing_id" '. + {id: $id}')" >/dev/null
  fi
}

ensure_scope_mapper "emp_no" "$(jq -nc '{
  name: "emp_no",
  protocol: "openid-connect",
  protocolMapper: "oidc-usermodel-attribute-mapper",
  config: {
    "user.attribute": "emp_no",
    "claim.name": "emp_no",
    "jsonType.label": "int",
    "id.token.claim": "true",
    "access.token.claim": "true",
    "userinfo.token.claim": "true"
  }
}')"

for aud in securehr-api securehr-docs; do
  ensure_scope_mapper "audience-${aud}" "$(jq -nc --arg aud "$aud" '{
    name: ("audience-" + $aud),
    protocol: "openid-connect",
    protocolMapper: "oidc-audience-mapper",
    config: {
      "included.custom.audience": $aud,
      "id.token.claim": "false",
      "access.token.claim": "true"
    }
  }')"
done

# 5. Configure read-only LDAP User Federation (Section 0.4, 0.5)
bind_pass=$(vault kv get -mount=secret -field=password securehr/identity/ldap-bind)
realm_id=$(kc GET "/realms/securehr" | jq -r '.id')

components=$(kc GET "/realms/securehr/components?parent=${realm_id}&type=org.keycloak.storage.UserStorageProvider")
ldap_id=$(echo "$components" | jq -r '.[] | select(.name == "lldap") | .id')

ldap_payload=$(jq -nc --arg pid "$realm_id" --arg bp "$bind_pass" '{
  name: "lldap",
  providerId: "ldap",
  providerType: "org.keycloak.storage.UserStorageProvider",
  parentId: $pid,
  config: {
    enabled: ["true"],
    priority: ["0"],
    editMode: ["READ_ONLY"],
    syncRegistrations: ["false"],
    vendor: ["other"],
    usernameLDAPAttribute: ["uid"],
    rdnLDAPAttribute: ["uid"],
    uuidLDAPAttribute: ["uid"],
    userObjectClasses: ["person"],
    connectionUrl: ["ldap://ldap:3890"],
    usersDn: ["ou=people,dc=securehr,dc=local"],
    authType: ["simple"],
    bindDn: ["uid=ldap-bind,ou=people,dc=securehr,dc=local"],
    bindCredential: [$bp],
    searchScope: ["1"],
    useTruststoreSpi: ["always"],
    connectionPooling: ["true"],
    pagination: ["false"],
    importEnabled: ["true"],
    batchSizeForSync: ["1000"],
    fullSyncPeriod: ["-1"],
    changedSyncPeriod: ["-1"]
  }
}')

if [[ -z "$ldap_id" ]]; then
  kc POST "/realms/securehr/components" "$ldap_payload" >/dev/null
  ldap_id=$(kc GET "/realms/securehr/components?parent=${realm_id}&type=org.keycloak.storage.UserStorageProvider" | jq -r '.[] | select(.name == "lldap") | .id')
  echo "Created LDAP federation provider: lldap"
else
  kc PUT "/realms/securehr/components/${ldap_id}" "$ldap_payload" >/dev/null
  echo "Updated LDAP federation provider: lldap"
fi

ldap_mappers=$(kc GET "/realms/securehr/components?parent=${ldap_id}&type=org.keycloak.storage.ldap.mappers.LDAPStorageMapper")
emp_mapper_id=$(echo "$ldap_mappers" | jq -r '.[] | select(.name == "emp_no") | .id')
emp_mapper_payload=$(jq -nc --arg pid "$ldap_id" '{
  name: "emp_no",
  providerId: "user-attribute-ldap-mapper",
  providerType: "org.keycloak.storage.ldap.mappers.LDAPStorageMapper",
  parentId: $pid,
  config: {
    "ldap.attribute": ["emp_no"],
    "user.model.attribute": ["emp_no"],
    "read.only": ["true"],
    "always.read.value.from.ldap": ["true"],
    "is.mandatory.in.ldap": ["false"]
  }
}')
if [[ -z "$emp_mapper_id" ]]; then
  kc POST "/realms/securehr/components" "$emp_mapper_payload" >/dev/null
else
  kc PUT "/realms/securehr/components/${emp_mapper_id}" "$emp_mapper_payload" >/dev/null
fi

grp_mapper_id=$(echo "$ldap_mappers" | jq -r '.[] | select(.name == "groups") | .id')
grp_mapper_payload=$(jq -nc --arg pid "$ldap_id" '{
  name: "groups",
  providerId: "group-ldap-mapper",
  providerType: "org.keycloak.storage.ldap.mappers.LDAPStorageMapper",
  parentId: $pid,
  config: {
    "groups.dn": ["ou=groups,dc=securehr,dc=local"],
    "group.name.ldap.attribute": ["cn"],
    "group.object.classes": ["groupOfUniqueNames"],
    "membership.ldap.attribute": ["uniqueMember"],
    "membership.attribute.type": ["DN"],
    "membership.user.ldap.attribute": ["uid"],
    "mode": ["READ_ONLY"],
    "user.roles.retrieve.strategy": ["LOAD_GROUPS_BY_MEMBER_ATTRIBUTE"],
    "preserve.group.inheritance": ["false"],
    "drop.non.existing.groups.during.sync": ["true"]
  }
}')
if [[ -z "$grp_mapper_id" ]]; then
  kc POST "/realms/securehr/components" "$grp_mapper_payload" >/dev/null
else
  kc PUT "/realms/securehr/components/${grp_mapper_id}" "$grp_mapper_payload" >/dev/null
fi

# Trigger LDAP user & group sync, then bind directory groups to realm roles (Section 0.5)
kc POST "/realms/securehr/user-storage/${ldap_id}/sync?action=triggerFullSync" >/dev/null
sleep 2
grp_mapper_id=$(kc GET "/realms/securehr/components?parent=${ldap_id}&type=org.keycloak.storage.ldap.mappers.LDAPStorageMapper" | jq -r '.[] | select(.name == "groups") | .id')

kc_groups=$(kc GET "/realms/securehr/groups")
kc_roles=$(kc GET "/realms/securehr/roles")

map_group_role() {
  local gname="$1" rname="$2"
  local gid role_obj
  gid=$(echo "$kc_groups" | jq -r --arg g "$gname" '.[] | select(.name == $g) | .id')
  role_obj=$(echo "$kc_roles" | jq -c --arg r "$rname" '[.[] | select(.name == $r)]')
  if [[ -n "$gid" && "$role_obj" != "[]" ]]; then
    kc POST "/realms/securehr/groups/${gid}/role-mappings/realm" "$role_obj" >/dev/null
    echo "Mapped group ${gname} -> role ${rname}"
  fi
}

map_group_role "securehr-employees" "EMPLOYEE"
map_group_role "securehr-managers"  "MANAGER"
map_group_role "securehr-hr-admins" "HR_ADMIN"
map_group_role "securehr-auditors"  "AUDITOR"
map_group_role "securehr-devs"      "SECUREHR_DEV"

# 6. Configure OIDC Clients (Section 0.5)
upsert_client() {
  local client_id="$1" payload="$2" add_claims="$3"
  local existing_uuid
  existing_uuid=$(kc GET "/realms/securehr/clients?clientId=${client_id}" | jq -r '.[0].id // empty')
  if [[ -z "$existing_uuid" ]]; then
    kc POST "/realms/securehr/clients" "$payload" >/dev/null
    existing_uuid=$(kc GET "/realms/securehr/clients?clientId=${client_id}" | jq -r '.[0].id')
    echo "Created client: ${client_id}"
  else
    kc PUT "/realms/securehr/clients/${existing_uuid}" "$payload" >/dev/null
    echo "Updated client: ${client_id}"
  fi
  if [[ "$add_claims" == "true" ]]; then
    kc PUT "/realms/securehr/clients/${existing_uuid}/default-client-scopes/${claims_scope_id}" >/dev/null || true
  fi
}

jenkins_secret=$(vault kv get -mount=secret -field=client_secret securehr/clients/jenkins)
grafana_secret=$(vault kv get -mount=secret -field=client_secret securehr/clients/grafana)

# securehr-portal (public + PKCE S256)
upsert_client "securehr-portal" "$(jq -nc --arg d "$SECUREHR_DOMAIN" '{
  clientId: "securehr-portal",
  name: "SecureHR Portal",
  enabled: true,
  protocol: "openid-connect",
  publicClient: true,
  standardFlowEnabled: true,
  implicitFlowEnabled: false,
  directAccessGrantsEnabled: false,
  serviceAccountsEnabled: false,
  redirectUris: [("https://" + $d + "/*"), ("https://staging." + $d + ":8443/*")],
  webOrigins: [("https://" + $d), ("https://staging." + $d + ":8443")],
  attributes: {
    "pkce.code.challenge.method": "S256",
    "post.logout.redirect.uris": ("https://" + $d + "/*##https://staging." + $d + ":8443/*")
  }
}')" "true"

# Audience-only clients (no login flow)
for aud_client in securehr-api securehr-docs; do
  upsert_client "$aud_client" "$(jq -nc --arg cid "$aud_client" '{
    clientId: $cid,
    enabled: true,
    protocol: "openid-connect",
    bearerOnly: true,
    publicClient: false,
    standardFlowEnabled: false,
    directAccessGrantsEnabled: false
  }')" "false"
done

# jenkins (confidential + PKCE S256)
upsert_client "jenkins" "$(jq -nc --arg d "$SECUREHR_DOMAIN" --arg sec "$jenkins_secret" '{
  clientId: "jenkins",
  name: "SecureHR Jenkins",
  enabled: true,
  protocol: "openid-connect",
  publicClient: false,
  secret: $sec,
  standardFlowEnabled: true,
  directAccessGrantsEnabled: false,
  redirectUris: [("https://ci." + $d + "/*"), ("https://staging.ci." + $d + ":8443/*")],
  webOrigins: [("https://ci." + $d), ("https://staging.ci." + $d + ":8443")],
  attributes: {
    "pkce.code.challenge.method": "S256",
    "post.logout.redirect.uris": ("https://ci." + $d + "/*##https://staging.ci." + $d + ":8443/*")
  }
}')" "false"

# grafana (confidential + PKCE S256)
upsert_client "grafana" "$(jq -nc --arg d "$SECUREHR_DOMAIN" --arg sec "$grafana_secret" '{
  clientId: "grafana",
  name: "SecureHR Grafana",
  enabled: true,
  protocol: "openid-connect",
  publicClient: false,
  secret: $sec,
  standardFlowEnabled: true,
  directAccessGrantsEnabled: false,
  redirectUris: [("https://grafana." + $d + "/*"), ("https://staging.grafana." + $d + ":8443/*")],
  webOrigins: [("https://grafana." + $d), ("https://staging.grafana." + $d + ":8443")],
  attributes: {
    "pkce.code.challenge.method": "S256",
    "post.logout.redirect.uris": ("https://grafana." + $d + "/*##https://staging.grafana." + $d + ":8443/*")
  }
}')" "false"

# 7. Conditional OTP MFA for HR_ADMIN and AUDITOR (Section 0.5, 8.3)
flows=$(kc GET "/realms/securehr/authentication/flows")
if ! echo "$flows" | jq -e '.[] | select(.alias == "securehr-browser")' >/dev/null; then
  kc POST "/realms/securehr/authentication/flows/browser/copy" '{"newName":"securehr-browser"}' >/dev/null

  # Add conditional subflow for HR_ADMIN OTP
  kc POST "/realms/securehr/authentication/flows/securehr-browser/executions/flow" \
    '{"alias":"securehr-mfa-hr","type":"basic-flow","provider":"registration-page-form","description":"Conditional OTP for HR_ADMIN"}' >/dev/null
  execs=$(kc GET "/realms/securehr/authentication/flows/securehr-browser/executions")
  hr_sub_id=$(echo "$execs" | jq -r '.[] | select(.displayName == "securehr-mfa-hr") | .id')
  kc PUT "/realms/securehr/authentication/flows/securehr-browser/executions" \
    "$(jq -nc --arg id "$hr_sub_id" '{id: $id, requirement: "CONDITIONAL"}')" >/dev/null
  kc POST "/realms/securehr/authentication/flows/securehr-mfa-hr/executions/execution" \
    '{"provider":"conditional-user-role"}' >/dev/null
  kc POST "/realms/securehr/authentication/flows/securehr-mfa-hr/executions/execution" \
    '{"provider":"auth-otp-form"}' >/dev/null
  hr_execs=$(kc GET "/realms/securehr/authentication/flows/securehr-mfa-hr/executions")
  hr_cond_id=$(echo "$hr_execs" | jq -r '.[] | select(.providerId == "conditional-user-role") | .id')
  hr_otp_id=$(echo "$hr_execs" | jq -r '.[] | select(.providerId == "auth-otp-form") | .id')
  kc PUT "/realms/securehr/authentication/flows/securehr-mfa-hr/executions" \
    "$(jq -nc --arg id "$hr_cond_id" '{id: $id, requirement: "REQUIRED"}')" >/dev/null
  kc PUT "/realms/securehr/authentication/flows/securehr-mfa-hr/executions" \
    "$(jq -nc --arg id "$hr_otp_id" '{id: $id, requirement: "REQUIRED"}')" >/dev/null
  kc POST "/realms/securehr/authentication/executions/${hr_cond_id}/config" \
    '{"alias":"hr-admin-role-cond","config":{"condUserRole":"HR_ADMIN","negate":"false"}}' >/dev/null

  # Add conditional subflow for AUDITOR OTP
  kc POST "/realms/securehr/authentication/flows/securehr-browser/executions/flow" \
    '{"alias":"securehr-mfa-auditor","type":"basic-flow","provider":"registration-page-form","description":"Conditional OTP for AUDITOR"}' >/dev/null
  execs=$(kc GET "/realms/securehr/authentication/flows/securehr-browser/executions")
  aud_sub_id=$(echo "$execs" | jq -r '.[] | select(.displayName == "securehr-mfa-auditor") | .id')
  kc PUT "/realms/securehr/authentication/flows/securehr-browser/executions" \
    "$(jq -nc --arg id "$aud_sub_id" '{id: $id, requirement: "CONDITIONAL"}')" >/dev/null
  kc POST "/realms/securehr/authentication/flows/securehr-mfa-auditor/executions/execution" \
    '{"provider":"conditional-user-role"}' >/dev/null
  kc POST "/realms/securehr/authentication/flows/securehr-mfa-auditor/executions/execution" \
    '{"provider":"auth-otp-form"}' >/dev/null
  aud_execs=$(kc GET "/realms/securehr/authentication/flows/securehr-mfa-auditor/executions")
  aud_cond_id=$(echo "$aud_execs" | jq -r '.[] | select(.providerId == "conditional-user-role") | .id')
  aud_otp_id=$(echo "$aud_execs" | jq -r '.[] | select(.providerId == "auth-otp-form") | .id')
  kc PUT "/realms/securehr/authentication/flows/securehr-mfa-auditor/executions" \
    "$(jq -nc --arg id "$aud_cond_id" '{id: $id, requirement: "REQUIRED"}')" >/dev/null
  kc PUT "/realms/securehr/authentication/flows/securehr-mfa-auditor/executions" \
    "$(jq -nc --arg id "$aud_otp_id" '{id: $id, requirement: "REQUIRED"}')" >/dev/null
  kc POST "/realms/securehr/authentication/executions/${aud_cond_id}/config" \
    '{"alias":"auditor-role-cond","config":{"condUserRole":"AUDITOR","negate":"false"}}' >/dev/null

  # Bind securehr-browser flow to realm
  current_realm=$(kc GET "/realms/securehr")
  kc PUT "/realms/securehr" "$(echo "$current_realm" | jq '.browserFlow = "securehr-browser"')" >/dev/null
  echo "Configured conditional OTP MFA flow: securehr-browser"
fi

# 8. Configure GitHub Identity Provider with mandatory directory account linking (Section 0.5)
if ! echo "$flows" | jq -e '.[] | select(.alias == "securehr-first-broker-login")' >/dev/null; then
  kc POST "/realms/securehr/authentication/flows/first%20broker%20login/copy" \
    '{"newName":"securehr-first-broker-login"}' >/dev/null
  fb_execs=$(kc GET "/realms/securehr/authentication/flows/securehr-first-broker-login/executions")
  # Disable auto-creation of unlinked users so unlinked GitHub accounts get no access/roles
  create_id=$(echo "$fb_execs" | jq -r '.[] | select(.providerId == "idp-create-user-if-unique") | .id // empty')
  if [[ -n "$create_id" ]]; then
    kc PUT "/realms/securehr/authentication/flows/securehr-first-broker-login/executions" \
      "$(jq -nc --arg id "$create_id" '{id: $id, requirement: "DISABLED"}')" >/dev/null
  fi
  echo "Configured account-linking broker flow: securehr-first-broker-login"
fi

gh_client_id=$(vault kv get -mount=secret -field=client_id securehr/clients/github-idp)
gh_client_secret=$(vault kv get -mount=secret -field=client_secret securehr/clients/github-idp)

gh_idp_payload=$(jq -nc --arg cid "$gh_client_id" --arg csec "$gh_client_secret" '{
  alias: "github",
  displayName: "GitHub",
  providerId: "github",
  enabled: true,
  trustEmail: false,
  storeToken: false,
  linkOnly: false,
  firstBrokerLoginFlowAlias: "securehr-first-broker-login",
  config: {
    clientId: $cid,
    clientSecret: $csec,
    defaultScope: "read:user user:email"
  }
}')

if curl -fsS -H "Authorization: Bearer ${TOKEN}" "${KEYCLOAK_URL}/admin/realms/securehr/identity-provider/instances/github" >/dev/null 2>&1; then
  kc PUT "/realms/securehr/identity-provider/instances/github" "$gh_idp_payload" >/dev/null
  echo "Updated GitHub identity provider."
else
  kc POST "/realms/securehr/identity-provider/instances" "$gh_idp_payload" >/dev/null
  echo "Created GitHub identity provider."
fi

# 9. Export sanitized realm JSON (with secrets masked by Keycloak) for --import-realm reproducibility
kc POST "/realms/securehr/partial-export?exportClients=true&exportGroupsAndRoles=true" \
  | jq 'del(.users)' > "$realm_file"
echo "Exported sanitized realm configuration to ${realm_file}."
