# The edge listens on 443 and 80 inside its container

- **Who:** Arthi
- **Date:** 2026-11-25
- **What:** The edge container listens on 443/80 (not the image's default 8443/8080). The Compose
  file sets the namespaced sysctl `net.ipv4.ip_unprivileged_port_start=0` for this container only,
  and the Dockerfile removes the image's low-port check. The edge also carries the public hostnames
  as network aliases.
- **Why:** The APIs fetch Keycloak's signing keys from `https://auth.securehr.local`, the same
  issuer URL the browser sees (Section 0.5). Inside Docker that name resolves to the edge, so the
  edge must answer on 443 there too. NGINX still runs as a non-root user with every capability
  dropped.
