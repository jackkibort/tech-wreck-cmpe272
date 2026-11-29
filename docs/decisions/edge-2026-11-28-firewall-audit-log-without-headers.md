# The firewall audit log records rule matches only, without headers or bodies

- **Who:** Arthi
- **Date:** 2026-11-28
- **What:** ModSecurity's audit log keeps only parts A, H and Z (record header and matched-rule
  messages) and writes a record only for rule matches and 5xx responses. Firewall blocks and rate
  limits are reported as `WAF_BLOCK` / `RATE_LIMITED` lines in the edge's own JSON access log.
- **Why:** With the image defaults, every 401/403 the APIs returned produced a record containing
  the request headers, including the bearer token, which then reached Loki. Section 0.10 forbids
  logging tokens. Found while testing the edge in Docker.
