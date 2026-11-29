# The edge and ui images upgrade Alpine packages at build time

- **Who:** Arthi
- **Date:** 2026-11-28
- **What:** Both Dockerfiles run `apk upgrade --no-cache` on top of their pinned base images.
- **Why:** The pinned base images carried Alpine packages with published fixes (7 HIGH in the edge
  image; 19 HIGH and 1 CRITICAL in the ui image), which fail the Trivy image gate (Section 11.2,
  stage 10). Upgrading keeps the pinned base tag and picks up only security updates. The trade-off is
  that two builds of the same commit can differ in patch versions; the image scan runs on every build.
