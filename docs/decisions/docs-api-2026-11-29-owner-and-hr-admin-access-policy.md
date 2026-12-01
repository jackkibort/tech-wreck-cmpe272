# Enforce owner and HR Admin access directly from JWT claims in docs-api

- **Who:** Jack
- **Date:** 2026-11-29
- **What:** `DocumentService` authorizes `POLICY` documents for `EMPLOYEE`, `MANAGER`, and `HR_ADMIN`, and restricts `PAYSLIP` and `REVIEW` documents to the owning `emp_no` (extracted from the validated JWT) or `HR_ADMIN`, without making a synchronous cross-service HTTP call to `api`.
- **Why:** Resolving access directly from the signed JWT's `emp_no` and `realm_access.roles` claims removes a runtime dependency on the Employee API for every document list and download request, eliminates cross-service token forwarding latency, and guarantees `AUDITOR` and non-owners receive immediate 403 responses with structured `ACCESS_DENIED` audit events.
