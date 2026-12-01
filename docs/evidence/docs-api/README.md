# Evidence: /docs-api (Document API, Jack)

Section 13.5 evidence. Regenerate with `docs-api/scripts/collect-evidence.sh` (set `TESTCONTAINERS_RYUK_DISABLED=true` when running on rootless Podman).

| Item | Where | Result (Nov 29, 2026) |
|---|---|---|
| Unit test report (HTML) | [`unit-tests/index.html`](unit-tests/index.html) | 9 tests (`SecurityAndUserTest`, `DocumentServiceTest`), 100% passed |
| Integration test report (HTML, Testcontainers PostgreSQL 17.5) | [`integration-tests/index.html`](integration-tests/index.html) | 3 end-to-end lifecycle & RBAC tests (`DocumentApiIT`), 100% passed |
| Coverage report | [`coverage/index.html`](coverage/index.html) | 85% overall line coverage (340/399 lines); `service` 76% (95/125), `security` 89% (92/103) (gate: 70%) |
| Screenshot of the passing Maven run | `maven-verify.png` | Terminal screenshot of `./mvnw verify` ending in `BUILD SUCCESS` |

## Test Coverage Mapping (Section 13.2)

- **TC-DOC-01 / TC-DOC-02 (owner vs. non-owner payslip & review access, audited):** `DocumentServiceTest#downloadDocument_enforcesOwnerAndRoleVisibility`, `DocumentApiIT#fullLifecycle_uploadListDownloadDelete_enforcesRoleAndOwnerAccess`
- **TC-DOC-04 (non-HR upload rejected with 403, audited):** `DocumentServiceTest#uploadDocument_asNonAdmin_throwsAccessDenied`, `DocumentApiIT#fullLifecycle_uploadListDownloadDelete_enforcesRoleAndOwnerAccess`
- **TC-DOC-05 (non-PDF / magic-byte mismatch rejected):** `DocumentServiceTest#uploadPayslip_requiresOwnerEmpNo_andRejectsInvalidMagicBytes`
- **TC-DOC-06 (UUID storage keys, user filenames never used as paths):** `DocumentServiceTest#uploadPolicy_asHrAdmin_storesAndAudits`
- **Token & claim validation (`emp_no`, audience, realm roles):** `SecurityAndUserTest`, `DocumentApiIT#unauthenticatedAndAuditorRequests_areRejected`
