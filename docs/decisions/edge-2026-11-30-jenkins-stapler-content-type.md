# Jenkins page calls may use Jenkins' own content type (exception 1003)

- **Who:** Samhitha (reviewed by Arthi, edge owner)
- **Date:** 2026-11-30
- **What:** Exception 1003 in `edge/modsecurity/REQUEST-900-EXCLUSION-RULES-BEFORE-CRS.conf`
  skips CRS rule 920420 (request content type not allowed) and parses the body as JSON, for
  `POST /$stapler/bound/...` with `Content-Type: application/x-stapler-method-invocation` on
  `ci.*` and `staging.ci.*` only.
- **Why:** Found in the full-stack Jenkins run. Jenkins pages call server methods this way, for
  example to load the build-trend charts (tests, coverage, scan warnings), and the firewall
  rejected the content type, so the charts never loaded.
- **Why it's safe:** the body is a JSON array of arguments. Parsing it as JSON means every other
  rule still inspects it, and only the content-type check is skipped. Jenkins also requires
  sign-in through Keycloak, as a SECUREHR_DEV user, for any of these calls.
- **Alternatives considered:** adding the type to the allowed list for every host (wider than the
  problem), or removing rule 920420 for Jenkins (would also skip body inspection).
- **Checked:** the chart call reaches Jenkins. An SQL injection or a command injection inside the
  JSON body, the same content type on another Jenkins path, and on the portal host are all still
  blocked (403).
