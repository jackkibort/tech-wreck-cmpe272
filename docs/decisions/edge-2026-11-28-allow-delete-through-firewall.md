# DELETE is allowed through the firewall; PUT and PATCH are not

- **Who:** Arthi
- **Date:** 2026-11-28
- **What:** The edge sets `ALLOWED_METHODS="GET HEAD POST OPTIONS DELETE"` for the Core Rule Set.
- **Why:** CRS allows only GET, HEAD, POST and OPTIONS by default (rule 911100), which blocked
  `DELETE /api/documents/{id}` (Section 10.3). No SecureHR endpoint uses PUT or PATCH, so those stay
  blocked. This is a setting, not a rule exception.
