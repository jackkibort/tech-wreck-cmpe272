# Validate uploads by file header magic bytes and store blobs under UUID keys

- **Who:** Jack
- **Date:** 2026-11-24
- **What:** `DocumentService` verifies uploaded files against both an extension allowlist (`.pdf`, `.png`, `.jpg`, `.jpeg`) and leading file magic bytes (`%PDF-`, PNG 8-byte signature, JPEG `FF D8 FF`), caps size at 10 MB, records a SHA-256 digest, and persists bytes on `docs-files-data` under a generated UUID filename while keeping the sanitized original filename only in PostgreSQL metadata.
- **Why:** Attackers can rename executables or scripts with a `.pdf` suffix or supply path-traversal sequences (`../`) in multipart filenames (Section 5.4, Section 10.1, TC-DOC-05, TC-DOC-06). Content-header inspection blocks spoofed extensions and UUID storage keys eliminate path traversal on disk.
