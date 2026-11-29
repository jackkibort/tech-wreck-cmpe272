# /deploy/compose: root Compose file (owner: Arthi)

The root Compose file starts the whole SecureHR stack as one Compose project. It owns only the
shared networks and the list of area files; every service is defined in its owner's folder
(Section 14, "Compose split").

## Contents

| Path | Purpose |
|---|---|
| `compose.yaml` | Declares the shared networks and includes each area's `compose.yaml` |
| `../../.env.example` | Template for the git-ignored root `.env` (Section 0.9) |
| `compose.staging.yaml` | Staging override: staging's api and docs-api borrow production's mysql, vault, docs-db and keycloak |
| `reset-demo.sh` | Demo reset procedure (Section 13.3) |

## Included area files

| Area file | Services | Owner |
|---|---|---|
| `database/compose.yaml` | mysql | Sabari |
| `backend/compose.yaml` | api, api-migrate (profile `migrate`) | Sabari |
| `edge/compose.yaml` | edge | Arthi |
| `frontend/compose.yaml` | ui | Arthi |
| `secrets/compose.yaml` | vault | Jack |
| `directory/compose.yaml` | ldap | Jack |
| `identity/compose.yaml` | keycloak, keycloak-db | Jack |
| `docs-api/compose.yaml` | docs-api, docs-db | Jack |
| `ci/compose.yaml` | jenkins, smee | Samhitha |
| `observability/compose.yaml` | loki, alloy, grafana | Samhitha |

Every area with a Compose file is now included.

## Networks (Section 4.2)

| Network | Members |
|---|---|
| edge | edge, ui, api, docs-api, keycloak, grafana, jenkins, ldap (admin UI), smee |
| app | api, docs-api, keycloak, vault, jenkins |
| data | api, mysql, docs-api, docs-db, keycloak, keycloak-db |
| directory | keycloak, ldap |
| logs | alloy, loki, grafana |
| shared (`securehr-shared`) | production's mysql, vault, docs-db; staging's api, docs-api |

Area files repeat the network names they use; Compose merges them into one network per name.

## Staging (Section 11.3)

Staging (`securehr-staging`) runs its own edge, ui, api and docs-api and borrows production's
mysql, vault, docs-db and keycloak. Compose projects can't see each other's networks, so:

- **`securehr-shared`** is one network with a fixed Docker name, created by `securehr-prod`. Only
  the services staging borrows (mysql, vault, docs-db) and staging's api and docs-api join it.
  Production's api and docs-api must not: two services named `api` on one network would send
  production traffic to staging at random.
- **Keycloak through the host.** The APIs fetch token keys from `https://auth.securehr.local`
  (Section 0.5). Staging's edge serves only `staging.*` names, so `compose.staging.yaml` points
  that name at the host, where the production edge publishes 443 and forwards to keycloak.

Production must be running first (it creates `securehr-shared`):

```bash
docker compose -p securehr-staging --env-file .env -f deploy/compose/compose.yaml \
  -f edge/compose.staging.yaml -f deploy/compose/compose.staging.yaml up -d edge ui api docs-api
```

Stop staging before running `down` on production, or production can't remove the shared network.

## How to run

From the repository root:

```bash
cp .env.example .env      # then fill in the blank values
docker compose -p securehr-prod --env-file .env -f deploy/compose/compose.yaml up -d
```

`--env-file .env` matters: without it Compose looks for `.env` next to this file instead of at the
repository root. Starting everything also starts Jenkins, which needs its credential files in
`ci/secrets/` first (`ci/scripts/fetch-ci-secrets.sh`, see `ci/README.md`). Jenkins' own deploy
stages start only `edge`, `ui`, `api` and `docs-api`, so they never need those files.

Check the merged configuration without starting anything:

```bash
docker compose -p securehr-prod --env-file .env -f deploy/compose/compose.yaml config --quiet
```

## Design decisions

- **Include, not one big file.** Owners change their own area file without merge conflicts in a
  shared file (Section 20, "Merge conflicts").
- **Project name on the command line.** The same files serve `securehr-prod` and
  `securehr-staging` (Section 0.11), so the name is passed with `-p` rather than fixed in the file.

## Demo reset (Section 13.3)

Before a demo or rehearsal, restore the starting state (target: under 2 minutes):

```bash
deploy/compose/reset-demo.sh
```

It (1) clears Keycloak brute-force lockouts in the `securehr` realm, so demo.employee2 can log in
again after the lockout demo, and (2) restarts the edge, which empties the rate-limit counters.
Then restore the demo documents with the docs-api seed step described in `/docs-api/README.md`
(Jack), so the payslip and review deleted or uploaded during S4 are back to their seeded state.
