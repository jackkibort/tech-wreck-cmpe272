# Evidence: full-stack integration (Arthi)

The whole SecureHR stack running through the edge with every area merged. It covers the Phase 3
integration checks in Section 15.3 (sign-in for every role, the firewall false-positive check,
the demo reset against real Keycloak) and a run of the team's Playwright suite in `/e2e`.

Captured Nov 29, 2026, on a stack built from scratch (empty volumes) by following the root README
step by step, on `main` at `dd8f7da` (Jack's fixes #44 and #45) plus this branch.

## Setup used

- Root Compose file, project `securehr-prod`: edge, ui, api, docs-api, docs-db, mysql, vault,
  ldap, keycloak, keycloak-db, loki, alloy, grafana. Jenkins was not started: its image needs
  Docker BuildKit, which this test machine lacks.
- Jack's scripts ran unmodified, including `seed-directory.sh` under macOS's built-in Bash 3.2,
  `bootstrap-db.sh` and `seed-documents.sh`.
- Certificates from `edge/scripts/make-certs.sh` with `mkcert -install` done, and both hosts-file
  lines from `edge/CERTIFICATES.md` (IPv4 and IPv6).
- Sign-ins use the portal's real flow: authorization code with PKCE through
  `https://auth.securehr.local`, the Keycloak form, and OTP for HR Admin and Auditor. The test
  scripts print claims and status codes only, never tokens or passwords.

## Results

| Check | Evidence | Result |
|---|---|---|
| Sign-in through the edge for every demo role, then API calls with the token | [`full-stack-signin-each-role.png`](full-stack-signin-each-role.png) | All 5 sign in. MFA only for HR Admin and Auditor. Roles, `emp_no` and both API audiences are in the token. Status codes match the Section 10.2 matrix. Auditor gets 403 everywhere, and health endpoints are not reachable from outside. |
| Document flows through the edge | [`full-stack-documents-through-edge.png`](full-stack-documents-through-edge.png) | HR upload 201; disguised non-PDF 400; employee upload/delete 403; owner download 200; other employee 403; HR delete 204; seeded demo documents listed |
| Grafana single sign-on through the edge | [`full-stack-grafana-sso-through-edge.png`](full-stack-grafana-sso-through-edge.png) | demo.auditor signs in with OTP and sees the three audit dashboards |
| Keycloak administration is not public | [`keycloak-admin-not-public.png`](keycloak-admin-not-public.png) | `/admin/…` and `/realms/master/…` 404 through the edge; the securehr realm still works |
| Firewall false-positive check (Phase 3) | [`full-stack-no-firewall-false-positives.png`](full-stack-no-firewall-false-positives.png) | Every block was a TC-SEC-01 test payload; 0 blocks of real sign-in, portal, document or Grafana traffic |
| Demo reset against real Keycloak | [`reset-demo-clears-lockout.png`](reset-demo-clears-lockout.png) | 5 wrong passwords lock demo.employee2; `reset-demo.sh` clears it; sign-in works again |
| TC-SEC-01 on the full stack | [`../edge/`](../edge/README.md) | 12/12 payloads blocked; normal requests reach the real APIs (401 without a token) |
| Playwright suite (`/e2e`) in a real browser | [`e2e-suite-full-stack.png`](e2e-suite-full-stack.png) | 7 pass, 2 skipped, 6 fail. Every failure is in the test code (table below), not the app |

## What the full-stack runs found and fixed (edge and portal)

| Problem | Fix | Where |
|---|---|---|
| A CRS outbound rule cut Grafana's pages off mid-response | Exception 1001 (rule 953100, Grafana only) | `docs/decisions/edge-2026-11-29-grafana-php-leak-rule-exception.md` |
| Keycloak admin console and master realm were reachable through the edge | 404 for `/admin/` and `/realms/master/` | `docs/decisions/edge-2026-11-29-keycloak-admin-off-public-edge.md` |
| Opening a portal link directly (or reloading) landed on the directory, not the page asked for | The page travels through Keycloak in `url_state` and is restored after sign-in (same-site paths only) | `frontend/src/main.tsx`, `auth/oidcConfig.ts` |
| `X-Content-Type-Options`, `X-Frame-Options` and HSTS sent twice on API responses (TC-SEC-02) | The edge hides the upstream copies | `edge/templates/includes/` |
| Two fields labelled "Category" on the Documents page | The list filter is "Filter by type" | `frontend/src/documents/DocumentsPage.tsx` |
| A full e2e run from one machine hits the 10/min login limit | `EDGE_SENSITIVE_RATE` can be raised for test runs; the demo default is unchanged | `edge/compose.yaml` |
| Every `.local` lookup on macOS took 5 s (Bonjour waits for IPv6) | `::1` hosts line | `edge/CERTIFICATES.md` |
| Shell variables exported during setup override `.env` (APIs couldn't reach Vault; Grafana used an old client secret) | Start the stack from a new terminal | Root README, step 6 |

## Playwright failures, all in `/e2e` (owner: Samhitha)

| Test | Cause | Suggested change |
|---|---|---|
| TC-E2E-04, TC-AUD-01 | Each signs in demo.hradmin with the same one-time code the previous test just used; Keycloak refuses a reused code ("Invalid authenticator code") | In `support/login.ts`, wait for the next 30-second window when the current code was already used |
| TC-E2E-05 | Follows from TC-AUD-01: no `SALARY_READ` events were generated | Passes once TC-AUD-01 does |
| TC-E2E-01 | Several employees are called Bridgland; the test clicks the first match (29217), not demo.employee (10012) | Click the row for emp_no 10012, or search by first name too |
| TC-E2E-03 | Upload works, but `getByRole('cell', { name: title })` also matches the actions cell, whose buttons are named "Download <title>" | Add `exact: true` |
| TC-AUTH-04 | After "Sign out" the portal is still redirecting through Keycloak when the test calls `page.goto('/')`, so the navigation is aborted | Wait for the Keycloak sign-in page (or `waitForURL`) before navigating |

The run used `EDGE_SENSITIVE_RATE=60r/m` so the suite's many sign-ins weren't rate limited; every
other capture above used the default 10/min.

## Local workarounds still used

Two problems on `main` belong to other areas. They were worked around in the local test
environment only, not committed, and were reported to their owners.

| Area (owner) | Problem on `main` | Local workaround |
|---|---|---|
| `backend` (Sabari) | `backend/mvnw` is committed without the executable bit, so the image build fails on a clean checkout | Built with `sh ./mvnw` |
| `backend` (Sabari), `observability` (Samhitha) | The api and Grafana don't trust the mkcert CA, so fetching Keycloak's keys / exchanging the code over HTTPS fails | Mounted the CA (Java truststore; `GF_AUTH_GENERIC_OAUTH_TLS_CLIENT_CA` for Grafana) |

The Java images were built with Docker's legacy builder (this machine has no BuildKit), using the
same Dockerfiles without the Maven cache mount.

**Regenerate:** set the stack up as in the root README, then run `edge/scripts/waf-test.sh`, the
Playwright suite (`/e2e`), and check the edge log for `WAF_BLOCK` events.
