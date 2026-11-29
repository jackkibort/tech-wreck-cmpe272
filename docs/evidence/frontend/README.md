# Evidence: /frontend (portal, Arthi)

Section 13.5 evidence for the React portal. Captured Nov 28, 2026 from `main` at `18c546a`.

| Item | Where | Result |
|---|---|---|
| Screenshot of the passing Vitest run (TC-UI-01, TC-UI-02) | [`TC-UI-01-02-vitest-passing.png`](TC-UI-01-02-vitest-passing.png), full output in [`.txt`](TC-UI-01-02-vitest-passing.txt) | 14 files, 57 tests, all passed |
| JUnit results (what Jenkins stage 7 publishes) | [`vitest-junit.xml`](vitest-junit.xml) | 57 passed, 0 failed |
| Coverage report | [`coverage/index.html`](coverage/index.html) | 92% statements, 86% branches, 94% functions |
| Lint, format and scans | see [`../edge/README.md`](../edge/README.md) | ESLint 0 warnings; Semgrep 0 findings; Trivy image 0 HIGH/CRITICAL |

Test names start with their catalogue ID, so results trace to Section 13.2:

| ID | What is checked | Tests |
|---|---|---|
| TC-UI-01 | Salary, export, upload and delete controls hidden from roles without access; the salary request is never sent for them | `Layout.test.tsx`, `EmployeePage.test.tsx`, `ExportPage.test.tsx`, `DocumentsPage.test.tsx` |
| TC-UI-02 | 401 starts a new sign-in; 403 shows the API's message; 429 asks the user to wait and offers a retry | `errors.test.ts`, `EmployeePage.test.tsx`, `ExportPage.test.tsx`, `DocumentsPage.test.tsx` |

**Regenerate:** `cd frontend && npm ci && npx vitest run --reporter=verbose` (screenshot) and
`npm run test:coverage` (writes `frontend/coverage/`).

Screenshots are PNG renderings of the real terminal output of the command shown at the top of each
image, with its exit code and time; the `.txt` file next to each holds the same output as text. The
home-folder path is shortened to `~`.
