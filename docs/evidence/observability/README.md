# Observability evidence (owner: Samhitha)

Grafana with live data from the full-stack run on Nov 30, 2026 (see `docs/evidence/ci/`). The
last hour holds the Playwright suite against staging, the k6 load and burst tests (`perf/`), the
firewall payload test (TC-SEC-01) and a few sign-ins made for the alert check below. Screenshots
were taken as `demo.dev` (Grafana admin) through the edge.

| File | Shows |
|---|---|
| `sensitive-data-access-live.png` | 9 salary reads, 1 export, 1 upload, 1 download from the Playwright run, each with user, target, resource and request ID |
| `security-overview-live.png` | Login failures and successes, 64 firewall blocks, about 147,000 rate-limit hits (the burst and the first search run), 10 account lockouts |
| `platform-health-live.png` | Services logging, 5xx share, edge response time, the search SLO (99.97% good, 96.9% of the error budget left) and recent errors |
| `alert-login-failures-firing.png` | "More than 5 login failures for one username in 5 minutes" firing for demo.employee2 (6 wrong passwords) and normal for demo.manager (1) |

Auditors see only the Audit folder: TC-E2E-05 checks that Grafana refuses them the Platform
dashboard, after `observability/scripts/apply-folder-permissions.sh` has been run.

## What this run fixed

| Problem | Fix |
|---|---|
| No login events reached Loki: Keycloak writes them as plain text, so the login panels were empty and the login-failure alert could never fire | Alloy turns each Keycloak `LOGIN` / `LOGIN_ERROR` event into a `LOGIN_SUCCESS` / `LOGIN_FAILURE` audit line with the Section 11.1 fields. Keycloak now also logs successful logins (`identity/compose.yaml`) |
| The firewall blocked the dashboards' queries (LogQL reads like shell and SQL to the rules) | Edge exception 1002, for the query text only, on the Grafana host |
| "Services logging" showed 130 (line counts, not services) | Counts services |
| "Recent errors" matched the word "error" in file names of successful requests | Matches real error levels only |
| Grafana couldn't reach Keycloak over HTTPS | Trusts `edge/certs/rootCA.pem` (`tls_client_ca`) |

**Not changed:** Grafana's "recently viewed" feature sends `PATCH` requests, which the edge doesn't
allow (rule 911100). It only affects that list, so the edge's method policy is left as it is.
