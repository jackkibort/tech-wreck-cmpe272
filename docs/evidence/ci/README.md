# CI evidence (owner: Samhitha)

Screenshots of the Jenkins pipeline (Section 13.5 of the implementation plan). File names start
with the test case ID where there is one.

## How these were made

- **When:** Nov 28, 2026.
- **Jenkins:** a local controller built from `/ci`: the same image, plugins and `ci/Jenkinsfile`
  as the real one.
- **Two test-only differences:**
  - **Sign-in:** a local login instead of Keycloak, since the Keycloak realm isn't on `main` yet.
  - **Source:** a multibranch job over a local copy of the repository instead of GitHub, since
    the GitHub token isn't in Vault yet.
- **Branches built:**
  - `main` at commit `9e99636`, plus the two pipeline fixes in this pull request.
  - `demo/vulnerable-dependency`.
  - `test/tc-pipe-01`, a branch with one commit adding a fake AWS key. It exists only in that
    local copy and was never pushed.

## What each screenshot shows

| File | Shows |
|---|---|
| `TC-PIPE-01-gitleaks-blocked-pipeline.png` | The fake-key branch fails at **stage 2 (Secrets scan)**: gitleaks reports 2 findings (the key ID and secret), and nothing after stage 2 runs |
| `TC-PIPE-01-gitleaks-blocked-console.png` | The console log of that build, with gitleaks' redacted output |
| `TC-PIPE-02-trivy-blocked-pipeline.png` | `demo/vulnerable-dependency` passes stages 1–7, then fails at **stage 8 (Dependency scan)** on `lodash` 4.17.20: CVE-2021-23337 (HIGH, fixed in 4.17.21) |
| `TC-PIPE-02-trivy-blocked-findings.png` | The Trivy findings published on that build (2 high, both with fixes) |
| `main-test-results-88-passing.png` | `main`: all 88 Employee API tests pass in Jenkins (26 unit, 62 integration with Testcontainers) |
| `main-coverage.png` | The JaCoCo coverage published from the same build |
| `main-stages-1-8-pass-stage-9-blocked-by-mvnw.png` | `main` passes stages 1–8 and stops at **stage 9 (Build images)**: `backend/mvnw` isn't executable in Git, so the API image can't build from a clean checkout |
| `jenkins-branches.png` | The multibranch job with each branch's result |

## Jenkins and Grafana sign-in through the edge (Nov 29, 2026)

Checked on `main` at `c667d33` plus this pull request: Vault, LLDAP, Keycloak (seeded and
configured with the team's scripts), the edge, Jenkins and Grafana, driven by Playwright in a
container on the edge network as `demo.dev` (`securehr-devs`).

| Check | Result |
|---|---|
| `https://ci.securehr.local` sends the browser to Keycloak, and the code exchange back in Jenkins works | Signed in as demo.dev. Jenkins now trusts `edge/certs/rootCA.pem` |
| Build Now, approving an `input` step (as in stage 14), reading the console, deleting a job | All pass through the firewall. The build finishes `SUCCESS` after approval |
| Grafana sign-in with the same Keycloak session | demo.dev signs in as Grafana server admin. Grafana now trusts the CA (`tls_client_ca`) |
| Signing out of Jenkins | Opening Jenkins again shows the Keycloak sign-in form |
| TC-AUTH-03 (`e2e/tests/01-auth.spec.ts`) | Passes |
| Firewall blocks during these flows | 0 |

The firewall does block requests whose body is pipeline code: creating a job by posting its XML,
saving a pipeline script in a job's configure page, and that page's script check. This is
expected: jobs come from configuration as code (`ci/jenkins/casc/jobs.yaml`) and pipelines from
`ci/Jenkinsfile`, never from the web UI.

## Full pipeline on the full stack (Nov 30, 2026)

The whole stack set up from scratch, following the root README: dataset imported and verified,
Vault, LLDAP, Keycloak, both databases, all images built, and Jenkins signing in through Keycloak.
Jenkins built `main` at `c4f78d4` plus the fixes in this pull request (and Jack's open PR #47 for
the docs-api test setup), from a local copy of the repository since the GitHub token isn't in
Vault yet.

**Build #7 passed all 14 stages**, including staging deploy, Playwright and ZAP against staging,
and promotion to production after `demo.dev` approved it.

| File | Shows |
|---|---|
| `full-run-main-build-7-all-14-stages-pass.png` | Build #7: success, approved by demo.dev; no gitleaks, Semgrep or Trivy warnings; coverage 94.8% (Employee API) and 85.8% (Document API) |
| `full-run-test-results-175.png` | 175 tests, all passing (1 skipped: TC-E2E-07, manual): Java unit and integration, frontend and Playwright |
| `full-run-playwright-report-staging.png` | Stage 12 against staging: 14 passed, 0 failed, 0 flaky, 1 skipped |
| `full-run-zap-baseline-staging.png` | Stage 13 against staging: 0 high, 0 medium, 3 low, 5 informational |
| `full-run-stage-14-approval.png` | Stage 14 waiting for a developer to promote the build |
| `full-run-build-history-and-trends.png` | Builds #1–#6 failing on the problems below, #7 green; test, coverage and scan trends |

### What builds #1–#6 found

Each failing build found a real problem, fixed in this pull request unless noted.

| Build | Stopped at | Problem | Fix |
|---|---|---|---|
| #1 | 2. Secrets scan | gitleaks read the database URL `keycloak-db:5432/keycloak` in `identity/compose.yaml` as a key | Allowlist for JDBC URLs with no user or password; real credentials in a URL are still caught (checked) |
| #2 | 6. Document API tests | Integration test needed Vault settings | Jack's open PR #47 (merged into the local copy only) |
| #3 | 8. Dependency scan | PostgreSQL driver 42.7.11: CVE-2026-54291 (HIGH) | `docs-api` driver 42.7.12 |
| #4 | 10. Image scan | docs-api image: two Spring Framework 6.2.19 CVEs with no Spring Boot 3 fix | `docs-api/.trivyignore.yaml`, same entries and reasons as the api's |
| #5 | 12. End-to-end tests | Staging docs-api used production's database login and failed to start; the firewall blocked Grafana's dashboard queries; sign-ins hit the login rate limit | `DOCS_VAULT_DB_PATH` for staging; edge exception 1002; `EDGE_SENSITIVE_RATE=60r/m` for the test run only (as `edge/compose.yaml` allows) |
| #6 | 12. End-to-end tests | After a failed test, Playwright's new worker reused a one-time code; the Platform folder was open to auditors because `apply-folder-permissions.sh` hadn't been run | Used codes are kept in a file; ran the script (a setup step) |

Also found after build #7: Jenkins' trend charts were blocked by the firewall (edge exception
1003). Right after a promotion, Jenkins sign-in fails for about 30 seconds because Java caches the
old edge container's address; it recovers on its own.

## Still to do

| Evidence | Waiting on |
|---|---|
| Jenkins building from GitHub, with a status check on pull requests | Jack: GitHub token in Vault, smee channel, branch protection on `main` |
| TC-E2E-07 (unlinked GitHub login) | Manual test, needs the GitHub identity provider set up |

## Bugs these runs found, fixed in the same pull request

**Secrets scan failing unrelated branches.** gitleaks scanned every branch the checkout fetched,
so the fake key on `test/tc-pipe-01` failed `main` and the demo branch at stage 2 too. The scan is
now limited to the history of the commit being built (`--log-opts=HEAD`): all of `main`'s 30
commits are still scanned.

**Trivy crash with builds running at the same time.** Two builds shared the Trivy database while
one of them was updating it, and Trivy crashed. Updates now take an exclusive lock and scans a
shared one. Verified by running `main` and the demo branch side by side.
