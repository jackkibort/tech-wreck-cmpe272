# Evidence: /edge (NGINX + ModSecurity edge, Arthi)

Section 13.5 evidence for the edge: a blocked firewall request and the security headers, plus
the other edge acceptance checks (Section 15.3). Captured Nov 28, 2026; the three TC-SEC-01
captures were redone on the full stack on Nov 29, 2026.

## Setup used

- `securehr/edge` and `securehr/ui` images built from commit `c62dba9` (main plus the image
  package and redirect fixes), run with the real `edge/compose.yaml` on host ports 443 and 80.
- Certificates from `edge/scripts/make-certs.sh`. curl was pointed at that mkcert CA and at
  127.0.0.1 for the SecureHR names (the same effect as `mkcert -install` plus the hosts-file line in
  `edge/CERTIFICATES.md`).
- Nov 28: the identity stack (Keycloak, Vault) was not merged yet, so `api` and `docs-api` were
  stand-in containers that answer 401 without a token, as the real APIs do. Every check below
  concerns the edge itself; a 401 proves the request passed the firewall and reached the upstream.
- Nov 29: the TC-SEC-01 rows were captured again against the full stack (real Employee API,
  Document API and Keycloak), set up as in [`../integration/`](../integration/README.md).

## Results

| ID | Check | Evidence | Result |
|---|---|---|---|
| TC-SEC-01 | Every payload in `edge/waf-tests/payloads.tsv` blocked; normal traffic not blocked | [`TC-SEC-01-waf-test-all-payloads-blocked.png`](TC-SEC-01-waf-test-all-payloads-blocked.png) | 12/12 blocked (403); 4/4 normal requests pass; 0 failures |
| TC-SEC-01 | A blocked request: 403 with the JSON error body and all security headers | [`TC-SEC-01-waf-blocked-request.png`](TC-SEC-01-waf-blocked-request.png) | 403, `The request was blocked by the web application firewall.` |
| TC-SEC-01 | The block is logged as an audit event with the Section 11.1 fields | [`TC-SEC-01-waf-block-logged.png`](TC-SEC-01-waf-block-logged.png) | `log_type: audit`, `event_type: WAF_BLOCK`, `outcome: DENIED`, request ID |
| TC-SEC-02 | Security headers on the portal and API responses | [`TC-SEC-02-security-headers.png`](TC-SEC-02-security-headers.png) | HSTS, CSP, X-Frame-Options DENY, nosniff, Referrer-Policy, Permissions-Policy; no Server header |
| — | TLS 1.1 refused; HTTP redirects to HTTPS; forged Host gets no redirect; rate limit; 10 MB cap | [`edge-tls-redirect-rate-limit.png`](edge-tls-redirect-rate-limit.png) | handshake refused; 301; 421; 429 after the burst; 413 |
| — | Trivy image scan, Jenkins stage 10 gate (HIGH, CRITICAL) | [`trivy-image-scan-edge-ui.png`](trivy-image-scan-edge-ui.png) | `securehr/edge` 0, `securehr/ui` 0 |
| — | Semgrep with the Jenkins stage 4 rule sets, gate on ERROR | [`semgrep-frontend-edge.png`](semgrep-frontend-edge.png) | 0 findings |

Each screenshot is a PNG rendering of the real terminal output of the command shown at its top,
with the exit code and time; the `.txt` file with the same name holds the output as text.

**Regenerate** with the stack running (root README): `edge/scripts/waf-test.sh`,
`curl -sI https://securehr.local/`, and the commands shown in each image.

Sign-in for every role, Grafana SSO and the Phase 3 false-positive check through the firewall
are in [`../integration/`](../integration/README.md).
