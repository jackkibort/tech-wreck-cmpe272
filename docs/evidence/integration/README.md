# Evidence: full-stack integration (Arthi)

The first run of the whole SecureHR stack through the edge after Jack's identity, secrets and
Document API work was merged. It covers the Phase 3 integration checks in Section 15.3: sign-in
for every role, the firewall false-positive check, and the demo reset against real Keycloak.
Captured Nov 29, 2026.

## Setup used

- `main` at `8da3e38` plus this change. The stack was started with the root Compose file
  (`deploy/compose/compose.yaml`, project `securehr-prod`) and set up in the order in the root
  README: Vault, LLDAP, Keycloak, MySQL import, database users, search indexes.
- Running: edge, ui, api, docs-api, docs-db, mysql, vault, ldap, keycloak, keycloak-db, loki,
  alloy, grafana. Jenkins was not started: its image needs Docker BuildKit, which this test
  machine lacked.
- Certificates from `edge/scripts/make-certs.sh` with a throwaway mkcert CA. The test scripts
  pointed at that CA and at 127.0.0.1 for the SecureHR names (the same effect as `mkcert -install`
  plus the hosts-file line in `edge/CERTIFICATES.md`).
- Sign-ins use the portal's real flow: authorization code with PKCE through
  `https://auth.securehr.local`, the Keycloak login form, and OTP setup and entry for HR Admin and
  Auditor. The test scripts print claims and status codes only, never tokens or passwords.

## Results

| Check | Evidence | Result |
|---|---|---|
| Sign-in through the edge for every demo role, then API calls with the token | [`full-stack-signin-each-role.png`](full-stack-signin-each-role.png) | All 5 sign in. MFA only for HR Admin and Auditor. Roles, `emp_no` and both API audiences are in the token. Status codes match the Section 10.2 matrix. Auditor gets 403 everywhere, and health endpoints are not reachable from outside. |
| Document flows through the edge | [`full-stack-documents-through-edge.png`](full-stack-documents-through-edge.png) | HR upload 201; disguised non-PDF 400; employee upload/delete 403; owner download 200; other employee 403; HR delete 204 |
| Grafana single sign-on through the edge | [`full-stack-grafana-sso-through-edge.png`](full-stack-grafana-sso-through-edge.png) | demo.auditor signs in with OTP and sees the three audit dashboards |
| Firewall false-positive check (Phase 3) | [`full-stack-no-firewall-false-positives.png`](full-stack-no-firewall-false-positives.png) | Every block was a TC-SEC-01 test payload; 0 blocks of real sign-in, portal, document or Grafana traffic |
| Demo reset against real Keycloak | [`reset-demo-clears-lockout.png`](reset-demo-clears-lockout.png) | 5 wrong passwords lock demo.employee2; `reset-demo.sh` clears it; sign-in works again |
| TC-SEC-01 on the full stack | [`../edge/`](../edge/README.md) | 12/12 payloads blocked; normal requests reach the real APIs (401 without a token) |

The false-positive check found one real problem: a CRS outbound rule cut Grafana's pages off
mid-response. It is fixed by exception 1001 (see
`docs/decisions/edge-2026-11-29-grafana-php-leak-rule-exception.md`), and every check above was
run with that fix.

## Local workarounds used for this run

The run needed these changes, made only in the local test environment and not committed, because
the merged code doesn't work yet without them. Each one was reported to its owner.

| Area (owner) | Problem on `main` | Local workaround |
|---|---|---|
| `identity` (Jack) | The `securehr-browser` flow puts the role MFA subflows at the top level, ahead of the username/password form, with the role condition after the OTP form. Keycloak ignores the login alternatives, so nobody can sign in. The copied stock "Conditional OTP" step also asks MFA users for a second OTP. | Rebuilt the flow in the running Keycloak: role subflows inside "forms" after the password form, condition first, stock Conditional OTP disabled |
| `docs-api` (Jack) | `docs-db` crash-loops: `postgres:17.5-alpine` has no `openssl` for the startup certificate command | Ran `docs-db` on `postgres:17.5` (Debian) |
| `docs-api` (Jack) | No step creates the `docs_app` database login that Vault gives docs-api | Created it by hand with the Vault password |
| `docs-api` (Jack) | `V1` migration makes `sha256` `CHAR(64)`; the entity expects `VARCHAR(64)`, so `ddl-auto: validate` stops startup | Altered the column in the running database |
| `docs-api` (Jack) | The actuator base path `/api/documents` makes `GET /api/documents` return the actuator index instead of the list | `MANAGEMENT_ENDPOINTS_WEB_DISCOVERY_ENABLED=false` |
| `backend`, `docs-api` (Sabari, Jack), `observability` (Samhitha) | The APIs and Grafana don't trust the mkcert CA, so fetching Keycloak's keys / exchanging the code over HTTPS fails | Mounted the CA (Java truststore; `GF_AUTH_GENERIC_OAUTH_TLS_CLIENT_CA` for Grafana) |
| `backend` (Sabari) | `backend/mvnw` is committed without the executable bit, so the image build fails on a clean checkout | Built with `sh ./mvnw` |
| `directory` (Jack) | `seed-directory.sh` fails under macOS's built-in Bash 3.2 (`"${2:-{\}}"` keeps the backslash) | Ran a copy with that default written another way |

`docs-api/scripts/seed-documents.sh` was not used: its default URLs contain Markdown link text,
it uses the password grant (turned off on the portal client) and it reads demo passwords from a
Vault path the directory seed doesn't write. The document checks upload their own files instead.

**Regenerate** once the fixes above are on `main`: start the stack as in the root README, then
sign in to the portal as each demo user and check the edge log for `WAF_BLOCK` events.
