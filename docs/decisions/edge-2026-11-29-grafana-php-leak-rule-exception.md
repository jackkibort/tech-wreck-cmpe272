# Grafana is exempt from one outbound firewall rule (953100)

- **Who:** Arthi
- **Date:** 2026-11-29
- **What:** Exception 1001 in `edge/modsecurity/REQUEST-900-EXCLUSION-RULES-BEFORE-CRS.conf`
  removes CRS rule 953100 ("PHP Information Leakage") for requests to `grafana.*` and
  `staging.grafana.*` only.
- **Why:** The Phase 3 false-positive check on the full stack found that Grafana's pages contain
  the text `SQLConnect`, which rule 953100 reads as a leaked PHP error. Outbound rules run while
  the response is already being sent, so the block cut the page off part-way and Grafana never
  loaded after sign-in. SecureHR runs no PHP anywhere, so this rule can only misfire.
- **Alternatives considered:** turning off response body inspection for Grafana (removes every
  outbound check, not just this one), or removing all PHP rules for every host (wider than the
  problem). Both narrow the firewall more than needed.
- **Effect:** every other inbound and outbound rule still applies to Grafana, and 953100 still
  applies to every other host. Evidence: `docs/evidence/integration/`.
