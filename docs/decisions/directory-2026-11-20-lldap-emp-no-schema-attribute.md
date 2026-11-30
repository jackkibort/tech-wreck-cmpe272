# Store emp_no as a custom LLDAP integer schema attribute

- **Who:** Jack
- **Date:** 2026-11-20
- **What:** `directory/scripts/seed-directory.sh` registers a custom integer user attribute `emp_no` in LLDAP's GraphQL schema and populates it on each demo employee account. Keycloak maps that LDAP attribute directly into the numeric `emp_no` JWT claim.
- **Why:** Section 0.4 requires the directory to remain the single source of truth for users, groups, and `emp_no`, with Keycloak federating in read-only mode. Storing `emp_no` in LLDAP avoids duplicating employee numbers inside Keycloak's own database and ensures tokens always reflect directory state.
