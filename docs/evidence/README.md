# Test evidence

Screenshots and reports of passing test runs, one folder per area. This page maps every test
case in the catalogue (Section 13.2 of the plan) to the automated test that checks it and to the
evidence that it passed.

## Summary

| Area | Evidence | Result |
|---|---|---|
| Full pipeline (all suites, Jenkins build #7) | [ci/full-run-main-build-7-all-14-stages-pass.png](ci/full-run-main-build-7-all-14-stages-pass.png), [ci/full-run-test-results-175.png](ci/full-run-test-results-175.png) | 14 of 14 stages; 175 tests passed, 1 skipped (manual) |
| Employee API | [backend/](backend/README.md), [ci/main-test-results-88-passing.png](ci/main-test-results-88-passing.png) | 88 tests (26 unit, 62 integration) |
| Document API | [docs-api/](docs-api/README.md) | Unit and Testcontainers integration tests |
| Frontend | [frontend/](frontend/README.md) | Vitest suite |
| Edge and firewall | [edge/](edge/README.md) | 12 of 12 attack payloads blocked |
| End-to-end (Playwright, against staging) | [ci/full-run-playwright-report-staging.png](ci/full-run-playwright-report-staging.png), [integration/](integration/README.md) | 14 passed, 0 failed, 0 flaky |
| Security scans | [ci/full-run-zap-baseline-staging.png](ci/full-run-zap-baseline-staging.png), [edge/](edge/README.md) | ZAP: 0 high, 0 medium |
| Load (k6) | [../../perf/results/](../../perf/results) | Search p95 under 40 ms; burst returns 429 with 0 server errors |
| Monitoring and alerts | [observability/](observability/README.md) | Dashboards live; login-failure alert fires |
| Pipeline gates | [ci/](ci/README.md) | Fake secret and vulnerable dependency both stop the build |

## Test case catalogue

| ID | Test case | Automated test | Evidence |
|---|---|---|---|
| TC-AUTH-01 | Directory user signs in through SSO and reaches the portal | `e2e/tests/01-auth.spec.ts` | Playwright report |
| TC-AUTH-02 | HR Admin is asked for MFA | `e2e/tests/01-auth.spec.ts` | Playwright report |
| TC-AUTH-03 | One sign-in opens Jenkins and Grafana for a developer | `e2e/tests/01-auth.spec.ts` | Playwright report; [ci/README.md](ci/README.md) sign-in check |
| TC-AUTH-04 | Sign-out ends the session across apps | `e2e/tests/01-auth.spec.ts` | Playwright report |
| TC-API-01 | No token → 401 | `backend/.../security/TokenValidationIT.java` | [backend](backend/README.md) |
| TC-API-02 | Expired, forged or wrong-audience token → 401 | `backend/.../security/TokenValidationIT.java` | [backend](backend/README.md) |
| TC-API-03 | Employee reads own salary → 200 | `backend/.../controller/EmployeeAccessMatrixIT.java` | [backend](backend/README.md) |
| TC-API-04 | Employee reads another salary → 403, audited | `EmployeeAccessMatrixIT.java` | [backend](backend/README.md) |
| TC-API-05 | Manager reads an in-department employee → 200, no salary | `EmployeeAccessMatrixIT.java` | [backend](backend/README.md) |
| TC-API-06 | Manager reads an out-of-department employee → 403 | `EmployeeAccessMatrixIT.java` | [backend](backend/README.md) |
| TC-API-07 | HR Admin export → at most 10,000 rows, audited | `ExportIT.java`, `ExportServiceTest.java` | [backend](backend/README.md) |
| TC-API-08 | Auditor calls the API → 403 | `TokenValidationIT.java` | [backend](backend/README.md) |
| TC-API-09 | Page size above 100 → at most 100 rows | `EmployeeSearchIT.java` | [backend](backend/README.md) |
| TC-API-10 | Search by name, department, title and hire date | `EmployeeSearchIT.java` | [backend](backend/README.md) |
| TC-DOC-01 | Employee downloads own payslip → 200, audited | `DocumentServiceTest.downloadDocument_enforcesOwnerAndRoleVisibility`, `DocumentApiIT` | [docs-api](docs-api/README.md) |
| TC-DOC-02 | Employee downloads another payslip → 403 | same tests as TC-DOC-01 | [docs-api](docs-api/README.md) |
| TC-DOC-03 | Manager downloads an in-department review | Changed by design: reviews are visible to their owner and HR Admins only ([decision](../decisions/docs-api-2026-11-29-owner-and-hr-admin-access-policy.md)) | See "Known gaps" |
| TC-DOC-04 | Non-HR upload → 403 | `DocumentServiceTest.uploadDocument_asNonAdmin_throwsAccessDenied` | [docs-api](docs-api/README.md) |
| TC-DOC-05 | Non-PDF or file over 10 MB → rejected | `DocumentServiceTest.uploadPayslip_requiresOwnerEmpNo_andRejectsInvalidMagicBytes`, `tcDoc05_uploadOver10Mb_isRejected` | Jenkins test results |
| TC-DOC-06 | Stored file path never uses the uploaded name | `DocumentServiceTest.tcDoc06_storedPathUsesDocumentId_notUploadedName` | Jenkins test results |
| TC-UI-01 | UI hides salary and export controls from other roles | `frontend/src/**/Layout.test.tsx`, `DocumentsPage.test.tsx`, `ExportPage.test.tsx` | [frontend/TC-UI-01-02-vitest-passing.png](frontend/TC-UI-01-02-vitest-passing.png) |
| TC-UI-02 | UI handles 401, 403 and 429 | `frontend/src/shared/errors.test.ts` | [frontend/TC-UI-01-02-vitest-passing.png](frontend/TC-UI-01-02-vitest-passing.png) |
| TC-E2E-01 | Employee searches and opens own profile with salary chart | `e2e/tests/02-employee-journeys.spec.ts` | Playwright report |
| TC-E2E-02 | Manager views a team member with no salary | `e2e/tests/02-employee-journeys.spec.ts` | Playwright report |
| TC-E2E-03 | HR Admin uploads a payslip; the employee downloads it | `e2e/tests/03-hr-operations.spec.ts` | Playwright report |
| TC-E2E-04 | HR Admin exports a filtered CSV | `e2e/tests/03-hr-operations.spec.ts` | Playwright report |
| TC-E2E-05 | Auditor sees the events just generated | `e2e/tests/06-audit.spec.ts` | Playwright report; [observability](observability/README.md) |
| TC-E2E-06 | 5 wrong passwords lock the account | `e2e/tests/04-misuse.spec.ts` | Playwright report; [integration/reset-demo-clears-lockout.png](integration/reset-demo-clears-lockout.png) |
| TC-E2E-07 | Unlinked GitHub login gets no access | `e2e/tests/04-misuse.spec.ts` (skipped: manual) | Manual test, still to do |
| TC-SEC-01 | SQL injection, XSS and path traversal → blocked | `edge/scripts/waf-test.sh` | [edge/TC-SEC-01-waf-test-all-payloads-blocked.png](edge/TC-SEC-01-waf-test-all-payloads-blocked.png) |
| TC-SEC-02 | Security headers on every response | `e2e/tests/05-security-headers.spec.ts` | [edge/TC-SEC-02-security-headers.png](edge/TC-SEC-02-security-headers.png) |
| TC-SEC-03 | Burst past the limit → 429 | `perf/scenarios/burst.js` | [perf/results/burst.md](../../perf/results/burst.md) |
| TC-AUD-01 | N sensitive actions → exactly N audit events | `e2e/tests/06-audit.spec.ts` | Playwright report; [observability/sensitive-data-access-live.png](observability/sensitive-data-access-live.png) |
| TC-PIPE-01 | Commit with a fake secret fails at gitleaks | `ci/Jenkinsfile` stage 2 | [ci/TC-PIPE-01-gitleaks-blocked-pipeline.png](ci/TC-PIPE-01-gitleaks-blocked-pipeline.png) |
| TC-PIPE-02 | Vulnerable dependency fails at Trivy | `demo/vulnerable-dependency` branch, stage 8 | [ci/TC-PIPE-02-trivy-blocked-pipeline.png](ci/TC-PIPE-02-trivy-blocked-pipeline.png) |

"Playwright report" means
[ci/full-run-playwright-report-staging.png](ci/full-run-playwright-report-staging.png) (build #7)
and [integration/e2e-suite-full-stack.png](integration/e2e-suite-full-stack.png).

## Known gaps

- **TC-DOC-03:** changed by design on Nov 29
  ([decision record](../decisions/docs-api-2026-11-29-owner-and-hr-admin-access-policy.md)):
  the Document API decides access from the signed token alone, without calling the Employee API,
  so managers can't open their team's reviews. Adding it means a call to the Employee API to
  check the manager's department.
- **TC-E2E-07:** manual, because GitHub blocks automated sign-in. It needs the GitHub identity
  provider set up in Keycloak.
- **TC-DOC-05 (size) and TC-DOC-06** were added on Dec 1, after build #7; they pass locally and
  appear in the next Jenkins run's test results.
