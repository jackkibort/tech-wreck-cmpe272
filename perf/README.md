# /perf: load and burst tests (owner: Samhitha)

k6 tests for two of the plan's targets (Sections 2 and 13):
- **G3:** directory search over the 300,000-employee dataset keeps its 95th-percentile response
  time **under 300 ms**, with the firewall on.
- **TC-SEC-03:** a burst of requests beyond the edge's per-IP limit gets **429** responses, and
  the API returns no 5xx.

## What's here

| Path | Purpose |
|---|---|
| `scenarios/search.js` | G3: three search mixes (name prefix, department, plain paging) at a steady 18 searches a second for 60 s; fails if any p95 ≥ 300 ms or any request isn't 200 |
| `scenarios/burst.js` | TC-SEC-03: 200 requests a second for 15 s from one address; fails if no 429 is seen or any 5xx is |
| `lib/auth.js` | Gets the access token once, in setup, so login time is never measured |
| `lib/summary.js` | Writes `results/<test>.json` (raw k6 summary) and `results/<test>.md` (the table for the report) |
| `run.sh` | Runs a test in the pinned k6 container against the running stack |
| `results/` | Saved results from the official runs |

The search mix is the same as the Employee API's own check (`backend/perf-check`), so the numbers
are comparable.

## How to run

You need the `securehr-prod` stack running with the full dataset imported, and `mkcert`
installed: k6 trusts the local certificate authority, so no certificate check is skipped.

Sign in as `demo.employee`. The test signs in the way the portal does: authorization code + PKCE
with the `securehr-portal` client. Use an account without MFA. Put the password, read from Vault,
in your shell for the run only:

```bash
read -rs SECUREHR_PASSWORD && export SECUREHR_PASSWORD
```

```bash
perf/run.sh search-edge      # G3 through the edge: TLS, firewall and rate limit on
```

```bash
perf/run.sh search-direct    # the same searches straight to api:8080: no edge, no firewall
```

```bash
perf/run.sh burst            # TC-SEC-03 against the edge
```

**Other options:**
- **`ACCESS_TOKEN` instead of a password:** if you already have a token, set `ACCESS_TOKEN` and
  the test skips the sign-in.
- **`DURATION`:** changes how long the search test runs (default `60s`).

**Running the search tests back to back:** the edge rate limit applies to the load test too. If
`search-edge` gets 429s, wait a minute between runs. If it still does, ask Arthi for the limit
and lower the virtual users in `scenarios/search.js`.

## Results

Official runs on Nov 30, 2026, on the full stack: the 300,024-employee dataset (imported and
verified), Keycloak sign-in as demo.employee, and the edge with the firewall on and its default
rate limits. One laptop ran the stack and k6.

| Run | Scenario | Requests | Median (ms) | p95 (ms) | G3 (< 300 ms) |
|---|---|---|---|---|---|
| Through the edge (firewall on) | name | 480 | 10.9 | 39.7 | pass |
| | department | 481 | 14.6 | 29.8 | pass |
| | directory | 121 | 9.9 | 13.1 | pass |
| Direct to the API (no firewall) | name | 480 | 9.8 | 37.0 | pass |
| | department | 481 | 14.5 | 31.5 | pass |
| | directory | 121 | 7.5 | 12.5 | pass |

Every response was a 200 (1,082 of 1,082 checks in each run). The edge, with TLS and the firewall,
adds about 1 to 3 ms.

**Burst (TC-SEC-03):** pass. 3,000 requests in 15 s from one address; 2,660 got 429 and none got a
5xx (`results/burst.md`).

Raw k6 summaries and tables are in `results/`.

### What the first official run changed

- **Steady load instead of back-to-back users.** The first version ran 12 users with no pause, about
  2,400 requests a second from one address, so 91% of requests got 429 from the edge's rate limit
  and the timings mostly measured rejections. A steady 18 searches a second stays under the
  default per-IP limit (20 a second), so the test measures search with the real firewall and rate
  limit on, and nothing has to be raised.
- **Sign-in uses the portal's address for the direct run too.** The direct run used
  `http://api:8080/` as the sign-in redirect, which Keycloak rejects for the portal client.
- **The access token is no longer saved.** The raw summary included what `setup()` returned, the
  access token; `lib/summary.js` now leaves it out.
- **The burst runs for 15 s as documented.** `run.sh` passed a 60 s default to every test.

## How the scripts were tested

On Nov 28, 2026, both scenarios ran against a mock API and a mock Keycloak login (test-only,
not in the repository):
- **Sign-in works:** the PKCE login got a token, which the search used.
- **Results are saved:** the tables and JSON files were written.
- **The burst gate works:** it counted 429s once the mock's limit was passed.
- **A failed login fails the run:** a wrong password stopped the run with a clear error, and the
  table showed FAIL.

## Design decisions

| Decision | Why |
|---|---|
| **Sign in as the portal does** (code + PKCE, `securehr-portal`) | No extra Keycloak client or password grant is needed, and the token is a real portal token with the real audiences and roles |
| **The token is fetched once, in setup** | Login cost isn't part of the search numbers |
| **Every request has a 5 s timeout** | A hung request counts as a failure instead of stretching the run |
| **"Firewall off" means straight to the API** | It needs no second edge configuration, and the gap between the two runs is the whole cost of the edge (TLS, firewall, rate limit) |
| **Secrets are passed by name** (`-e NAME`) | Docker reads them from your shell, so they never appear in the process list or a file |
| **No remote k6 libraries** | A test run never downloads code |

### Design patterns (Section 12.4)

| Pattern | Where |
|---|---|
| Factory function | `lib/summary.js`: `summaryWriter()` builds each scenario's `handleSummary`, so every test writes results the same way |
| Open model (arrival rate) | `scenarios/search.js`: requests start at a fixed rate whether or not earlier ones finished, so slow responses can't hide by lowering the load |

## Versions

| Component | Image |
|---|---|
| k6 | `grafana/k6:2.4.0` |
