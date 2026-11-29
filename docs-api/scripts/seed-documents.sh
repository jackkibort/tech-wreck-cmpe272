#!/usr/bin/env bash
# Seeds initial demo documents (policies, payslips, and reviews) into the running docs-api
# as demo.hradmin using a token fetched from Keycloak and password read from Vault.
# Safe to re-run: deletes existing documents before uploading fresh copies.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/../.."

if [[ -f .env ]]; then
  set -a
  # shellcheck disable=SC1091
  source .env
  set +a
fi

EDGE_URL="${EDGE_URL:-[https://securehr.local](https://securehr.local)}"
KEYCLOAK_URL="${KEYCLOAK_URL:-[https://auth.securehr.local](https://auth.securehr.local)}"
REALM="${KEYCLOAK_REALM:-securehr}"
CLIENT_ID="${PORTAL_CLIENT_ID:-securehr-portal}"
VAULT_ADDR="${VAULT_ADDR:-[http://127.0.0.1:8200](http://127.0.0.1:8200)}"
VAULT_TOKEN="${VAULT_TOKEN:-}"
HRADMIN_USER="${HRADMIN_USER:-demo.hradmin}"

if [[ -z "${HRADMIN_PASSWORD:-}" ]]; then
  if [[ -z "${VAULT_TOKEN}" && -f secrets/.vault-init.json ]]; then
    VAULT_TOKEN="$(jq -r '.root_token' secrets/.vault-init.json)"
  fi
  : "${VAULT_TOKEN:?Set VAULT_TOKEN or HRADMIN_PASSWORD before running seed-documents.sh}"
  HRADMIN_PASSWORD="$(
    curl -fsS -H "X-Vault-Token: ${VAULT_TOKEN}" \
      "${VAULT_ADDR%/}/v1/secret/data/securehr/demo/${HRADMIN_USER}" \
      | jq -r '.data.data.password'
  )"
fi

TOKEN="$(
  curl -fsSk -X POST "${KEYCLOAK_URL%/}/realms/${REALM}/protocol/openid-connect/token" \
    -H "Content-Type: application/x-www-form-urlencoded" \
    --data-urlencode "grant_type=password" \
    --data-urlencode "client_id=${CLIENT_ID}" \
    --data-urlencode "username=${HRADMIN_USER}" \
    --data-urlencode "password=${HRADMIN_PASSWORD}" \
    | jq -r '.access_token'
)"

if [[ -z "${TOKEN}" || "${TOKEN}" == "null" ]]; then
  echo "Failed to obtain access token for ${HRADMIN_USER}" >&2
  exit 1
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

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
  curl -fsSk -H "Authorization: Bearer ${TOKEN}" "${EDGE_URL%/}/api/documents?size=100" \
    | jq -r '.content[].id'
)"
for doc_id in ${EXISTING_IDS}; do
  curl -fsSk -X DELETE -H "Authorization: Bearer ${TOKEN}" \
    "${EDGE_URL%/}/api/documents/${doc_id}" >/dev/null
done

upload_doc() {
  local file="$1" category="$2" title="$3" owner="${4:-}"
  local args=(
    -fsSk -X POST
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
make_pdf "${TMP_DIR}/payslip-10001.pdf" "Payslip Nov 2026 - Employee 10001"
make_pdf "${TMP_DIR}/review-10001.pdf" "Annual Performance Review 2026 - Employee 10001"
make_pdf "${TMP_DIR}/payslip-110567.pdf" "Payslip Nov 2026 - Manager 110567"

upload_doc "${TMP_DIR}/handbook.pdf" "POLICY" "Employee Handbook 2026"
upload_doc "${TMP_DIR}/security-policy.pdf" "POLICY" "Information Security Policy"
upload_doc "${TMP_DIR}/payslip-10001.pdf" "PAYSLIP" "November 2026 Payslip" "10001"
upload_doc "${TMP_DIR}/review-10001.pdf" "REVIEW" "2026 Annual Performance Review" "10001"
upload_doc "${TMP_DIR}/payslip-110567.pdf" "PAYSLIP" "November 2026 Payslip" "110567"

echo "Demo documents seeded successfully."
