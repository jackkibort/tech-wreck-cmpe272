#!/usr/bin/env bash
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

EDGE_URL="${EDGE_URL:-https://securehr.local}"
KEYCLOAK_URL="${KEYCLOAK_URL:-https://auth.securehr.local}"
KEYCLOAK_ADMIN_URL="${KEYCLOAK_ADMIN_URL:-${KEYCLOAK_URL}}"
REALM="${KEYCLOAK_REALM:-securehr}"
CLIENT_ID="${PORTAL_CLIENT_ID:-securehr-portal}"
VAULT_ADDR="${VAULT_ADDR:-http://127.0.0.1:8200}"
VAULT_TOKEN="${VAULT_TOKEN:-}"
HRADMIN_USER="${HRADMIN_USER:-demo.hradmin}"

CURL_TLS_ARGS=(-k)
if [[ -f edge/certs/rootCA.pem ]]; then
  CURL_TLS_ARGS=(--cacert edge/certs/rootCA.pem)
fi
if [[ -n "${CURL_EXTRA_ARGS:-}" ]]; then
  read -r -a _extra_curl_args <<< "${CURL_EXTRA_ARGS}"
  CURL_TLS_ARGS+=("${_extra_curl_args[@]}")
fi

if [[ -z "${HRADMIN_PASSWORD:-}" ]]; then
  if [[ -z "${VAULT_TOKEN}" && -f secrets/.vault-init.json ]]; then
    VAULT_TOKEN="$(jq -r '.root_token' secrets/.vault-init.json)"
  fi
  : "${VAULT_TOKEN:?Set VAULT_TOKEN or HRADMIN_PASSWORD before running seed-documents.sh}"
  HRADMIN_PASSWORD="$(
    curl -fsS -H "X-Vault-Token: ${VAULT_TOKEN}" \
      "${VAULT_ADDR%/}/v1/secret/data/securehr/identity/demo-users" \
      | jq -r '.data.data.demo_hradmin_password'
  )"
fi

[[ -n "${HRADMIN_PASSWORD}" && "${HRADMIN_PASSWORD}" != "null" ]] || {
  echo "Failed to resolve password for ${HRADMIN_USER}" >&2
  exit 1
}

: "${KEYCLOAK_ADMIN_USERNAME:?KEYCLOAK_ADMIN_USERNAME must be set in .env}"
: "${KEYCLOAK_ADMIN_PASSWORD:?KEYCLOAK_ADMIN_PASSWORD must be set in .env}"

ADMIN_TOKEN="$(
  curl -fsS "${CURL_TLS_ARGS[@]}" -X POST "${KEYCLOAK_ADMIN_URL%/}/realms/master/protocol/openid-connect/token" \
    -d "client_id=admin-cli" \
    -d "grant_type=password" \
    -d "username=${KEYCLOAK_ADMIN_USERNAME}" \
    -d "password=${KEYCLOAK_ADMIN_PASSWORD}" \
    | jq -r '.access_token'
)"

CLIENT_JSON="$(
  curl -fsS "${CURL_TLS_ARGS[@]}" -H "Authorization: Bearer ${ADMIN_TOKEN}" \
    "${KEYCLOAK_ADMIN_URL%/}/admin/realms/${REALM}/clients?clientId=${CLIENT_ID}" \
    | jq '.[0]'
)"
CLIENT_UUID="$(echo "${CLIENT_JSON}" | jq -r '.id')"
ORIG_DIRECT_GRANTS="$(echo "${CLIENT_JSON}" | jq -r '.directAccessGrantsEnabled')"

restore_client() {
  if [[ "${ORIG_DIRECT_GRANTS}" != "true" && -n "${CLIENT_UUID}" && "${CLIENT_UUID}" != "null" ]]; then
    curl -fsS "${CURL_TLS_ARGS[@]}" -X PUT \
      -H "Authorization: Bearer ${ADMIN_TOKEN}" \
      -H "Content-Type: application/json" \
      -d "$(echo "${CLIENT_JSON}" | jq '.directAccessGrantsEnabled = false')" \
      "${KEYCLOAK_ADMIN_URL%/}/admin/realms/${REALM}/clients/${CLIENT_UUID}" >/dev/null || true
  fi
}
trap restore_client EXIT

if [[ "${ORIG_DIRECT_GRANTS}" != "true" ]]; then
  curl -fsS "${CURL_TLS_ARGS[@]}" -X PUT \
    -H "Authorization: Bearer ${ADMIN_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "$(echo "${CLIENT_JSON}" | jq '.directAccessGrantsEnabled = true')" \
    "${KEYCLOAK_ADMIN_URL%/}/admin/realms/${REALM}/clients/${CLIENT_UUID}" >/dev/null
fi

# Once demo.hradmin has set up MFA, Keycloak also wants a current one-time code: pass it as
# HRADMIN_OTP (the 6 digits from the authenticator app), for example
#   HRADMIN_OTP=123456 docs-api/scripts/seed-documents.sh
OTP_ARGS=()
if [[ -n "${HRADMIN_OTP:-}" ]]; then
  OTP_ARGS=(--data-urlencode "otp=${HRADMIN_OTP}")
fi

TOKEN="$(
  curl -fsS "${CURL_TLS_ARGS[@]}" -X POST "${KEYCLOAK_URL%/}/realms/${REALM}/protocol/openid-connect/token" \
    -H "Content-Type: application/x-www-form-urlencoded" \
    --data-urlencode "grant_type=password" \
    --data-urlencode "client_id=${CLIENT_ID}" \
    --data-urlencode "username=${HRADMIN_USER}" \
    --data-urlencode "password=${HRADMIN_PASSWORD}" \
    ${OTP_ARGS[@]+"${OTP_ARGS[@]}"} \
    | jq -r '.access_token'
)"

restore_client

if [[ -z "${TOKEN}" || "${TOKEN}" == "null" ]]; then
  echo "Failed to obtain access token for ${HRADMIN_USER}." >&2
  echo "If ${HRADMIN_USER} has set up MFA, rerun with HRADMIN_OTP=<current 6-digit code>." >&2
  exit 1
fi

TMP_DIR="$(mktemp -d)"
trap 'restore_client; rm -rf "${TMP_DIR}"' EXIT

make_pdf() {
  local path="$1" text="$2"
  cat <<PDF> "${path}"
%PDF-1.4
1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj
2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj
3 0 obj << /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R >> endobj
4 0 obj << /Length ${#text} >> stream
BT /F1 12 Tf 72 720 Td (${text}) Tj ET
endstream endobj
xref
0 5
0000000000 65535 f 
0000000009 00000 n 
0000000058 00000 n 
0000000115 00000 n 
0000000202 00000 n 
trailer << /Size 5 /Root 1 0 R >>
startxref
290
%%EOF
PDF
}

EXISTING_IDS="$(
  curl -fsS "${CURL_TLS_ARGS[@]}" -H "Authorization: Bearer ${TOKEN}" "${EDGE_URL%/}/api/documents?size=100" \
    | jq -r '.content[].id'
)"
for doc_id in ${EXISTING_IDS}; do
  curl -fsS "${CURL_TLS_ARGS[@]}" -X DELETE -H "Authorization: Bearer ${TOKEN}" \
    "${EDGE_URL%/}/api/documents/${doc_id}" >/dev/null
done

upload_doc() {
  local file="$1" category="$2" title="$3" owner="${4:-}"
  local args=(
    -fsS "${CURL_TLS_ARGS[@]}" -X POST
    -H "Authorization: Bearer ${TOKEN}"
    -F "file=@${file};type=application/pdf"
    -F "category=${category}"
    -F "title=${title}"
  )
  if [[ -n "${owner}" ]]; then
    args+=(-F "ownerEmpNo=${owner}")
  fi
  curl "${args[@]}" "${EDGE_URL%/}/api/documents" >/dev/null
  echo "Seeded [${category}] ${title}${owner:+ (emp_no=${owner})}"
}

make_pdf "${TMP_DIR}/handbook.pdf" "SecureHR Employee Handbook 2026"
make_pdf "${TMP_DIR}/security-policy.pdf" "SecureHR Acceptable Use and Data Security Policy"
make_pdf "${TMP_DIR}/payslip-10012.pdf" "Payslip Nov 2026 - Employee 10012"
make_pdf "${TMP_DIR}/review-10012.pdf" "Annual Performance Review 2026 - Employee 10012"
make_pdf "${TMP_DIR}/payslip-110567.pdf" "Payslip Nov 2026 - Manager 110567"

upload_doc "${TMP_DIR}/handbook.pdf" "POLICY" "Employee Handbook 2026"
upload_doc "${TMP_DIR}/security-policy.pdf" "POLICY" "Information Security Policy"
upload_doc "${TMP_DIR}/payslip-10012.pdf" "PAYSLIP" "November 2026 Payslip" "10012"
upload_doc "${TMP_DIR}/review-10012.pdf" "REVIEW" "2026 Annual Performance Review" "10012"
upload_doc "${TMP_DIR}/payslip-110567.pdf" "PAYSLIP" "November 2026 Payslip" "110567"

echo "Demo documents seeded successfully."
