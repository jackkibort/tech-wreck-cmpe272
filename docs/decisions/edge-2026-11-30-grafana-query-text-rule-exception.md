# Grafana's query text is exempt from the Core Rule Set (exception 1002)

- **Who:** Samhitha (reviewed by Arthi, edge owner)
- **Date:** 2026-11-30
- **What:** Exception 1002 in `edge/modsecurity/REQUEST-900-EXCLUSION-RULES-BEFORE-CRS.conf`
  stops the Core Rule Set inspecting `queries[n].expr` in `POST /api/ds/query` on `grafana.*` and
  `staging.grafana.*` only.
- **Why:** Found in the full-stack Jenkins run. Every Grafana panel loads its data through
  `/api/ds/query`, and LogQL looks like shell and SQL to the rules: `| json | event_type=~"...|EXPORT|..."`
  and `unwrap request_time` match Unix command injection (932235), and the SLO error-budget query
  matches SQL injection (942100). The firewall blocked those requests, so the Sensitive Data Access
  panels and the Platform latency and SLO panels showed no data, and TC-E2E-05 failed.
- **Why it's safe:** Grafana sends this text read-only to Loki, never to a shell or a SQL database,
  and only for a user signed in through Keycloak. Every other field of the request, every other
  Grafana path and every other host is still inspected.
- **Alternatives considered:** rewriting the queries so the rules don't match (tried: works for
  `EXPORT` by reordering, not for `unwrap request_time` or the SLO query, and any new panel can
  trip it again), or removing rules 932235 and 942100 for Grafana (wider than the problem).
- **Checked:** all 26 dashboard queries reach Grafana. An SQL injection in the same request's
  `from` field, a command injection in `refId`, the same text on another Grafana path, and the
  same text on the portal host are all still blocked (403). TC-SEC-01 (`edge/scripts/waf-test.sh`):
  12/12 payloads blocked, normal traffic not blocked.
