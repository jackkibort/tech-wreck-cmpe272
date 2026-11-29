#!/usr/bin/env bash
# TC-SEC-01: sends every payload in edge/waf-tests/payloads.tsv to the edge and checks that the
# firewall answers 403. Also checks that one normal search is NOT blocked (no false positive).
#
# Usage: edge/scripts/waf-test.sh [base-url]     (default https://securehr.local)
# Exit code 0 only when every payload is blocked and the normal request passes the firewall.
set -euo pipefail

BASE_URL="${1:-https://securehr.local}"
PAYLOADS="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/waf-tests/payloads.tsv"
failures=0

while IFS=$'\t' read -r id method path; do
  [[ -z "${id}" || "${id}" == \#* ]] && continue
  status="$(curl -s -o /dev/null -w '%{http_code}' -X "${method}" -H "X-Request-ID: tc-sec-01-${id}" "${BASE_URL}${path}")"
  if [[ "${status}" == "403" ]]; then
    printf 'PASS  %-8s blocked (403)\n' "${id}"
  else
    printf 'FAIL  %-8s got %s, expected 403\n' "${id}" "${status}"
    failures=$((failures + 1))
  fi
done < "${PAYLOADS}"

# Normal portal traffic must pass the firewall (no false positives). Without a token the APIs
# answer 401, which proves the request reached them; only a 403 here is a firewall block.
expect_not_blocked() {
  local id="$1" method="$2" path="$3"
  local status
  status="$(curl -s -o /dev/null -w '%{http_code}' -X "${method}" "${BASE_URL}${path}")"
  if [[ "${status}" == "403" ]]; then
    printf 'FAIL  %-8s %s %s was blocked (false positive)\n' "${id}" "${method}" "${path}"
    failures=$((failures + 1))
  else
    printf 'PASS  %-8s not blocked (%s)\n' "${id}" "${status}"
  fi
}

expect_not_blocked NORMAL-1 GET "/api/employees?q=Bridgland&deptNo=d005"
expect_not_blocked NORMAL-2 GET "/api/employees?q=O%27Brien&title=Senior%20Engineer&hiredFrom=1990-01-01"
# The portal's runtime settings file (CRS 930130 blocks the name config.json).
expect_not_blocked NORMAL-3 GET "/portal.json"
# HR Admin document delete (CRS allows only GET/HEAD/POST/OPTIONS by default).
expect_not_blocked NORMAL-4 DELETE "/api/documents/3f1c2b9e-1111-4c4c-8888-aaaaaaaaaaaa"

echo "${failures} failure(s)"
[[ "${failures}" -eq 0 ]]
