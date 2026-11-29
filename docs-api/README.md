# SecureHR Document API (`/docs-api`)

Spring Boot 3.5 (Java 21) service providing role-restricted document storage and retrieval
under `/api/documents`, backed by PostgreSQL 17 (`docs-db`) over TLS and a mounted volume
for binary files.

## Endpoints (`api-spec/documents-api.yaml`)

| Method | Path | Allowed Roles | Description |
|---|---|---|---|
| `GET` | `/api/documents` | `EMPLOYEE`, `MANAGER`, `HR_ADMIN` | List visible documents (`POLICY` for all portal roles; `PAYSLIP`/`REVIEW` for owner or `HR_ADMIN`) |
| `POST` | `/api/documents` | `HR_ADMIN` | Upload PDF, PNG, or JPEG up to 10 MB (`multipart/form-data`) |
| `GET` | `/api/documents/{id}/content` | `EMPLOYEE`, `MANAGER`, `HR_ADMIN` | Download document binary stream (owner or `HR_ADMIN` for `PAYSLIP`/`REVIEW`) |
| `DELETE` | `/api/documents/{id}` | `HR_ADMIN` | Delete metadata and stored file |
| `GET` | `/api/documents/health` | Internal only | Liveness check (blocked at NGINX edge) |

Every upload (`DOC_UPLOAD`), download (`DOC_DOWNLOAD`), deletion (`DOC_DELETE`), and denial
(`ACCESS_DENIED`) emits a structured JSON audit line on `stdout`.

## Local development

Start `docs-db` and `docs-api` locally with published localhost ports (`5433` and `8082`):

```bash
docker compose --env-file ../.env -f compose.yaml -f compose.dev.yaml up -d --build
```

Database credentials (`secret/securehr/docs/db`) are read from HashiCorp Vault via AppRole at
startup (`DOCS_VAULT_ROLE_ID` and `DOCS_VAULT_SECRET_ID`). Before starting `docs-api` for the
first time, create the application database logins and staging database:

```bash
docs-api/scripts/bootstrap-db.sh
```

## Demo document seed & reset

To seed (or restore after `deploy/compose/reset-demo.sh`) the initial demo policies, payslips,
and performance reviews:

```bash
docs-api/scripts/seed-documents.sh
```

The script fetches `demo.hradmin`'s password from Vault (or uses `HRADMIN_PASSWORD` if exported),
authenticates against Keycloak, clears existing documents, and uploads sample PDFs.

## Running tests and lint gates

```bash
cd docs-api
./mvnw spotless:check checkstyle:check
./mvnw verify
```

`./mvnw verify` runs unit tests, Testcontainers PostgreSQL integration tests (`DocumentApiIT`),
and enforces the 70% JaCoCo line-coverage gate on the `service` and `security` packages.
