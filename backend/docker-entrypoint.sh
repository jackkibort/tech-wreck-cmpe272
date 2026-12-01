#!/bin/sh
# Starts the Employee API. When the local certificate authority is mounted (backend/compose.yaml
# mounts edge/certs/rootCA.pem here), it is added to a copy of the JVM trust store so the API can
# fetch Keycloak's signing keys from https://auth.<domain>. Same approach as docs-api.
#
# A mounted CA that cannot be imported stops the container: starting without it would make every
# request fail with 401 and hide the cause. Without the mount (tests, perf-check) the default
# trust store is used.
set -eu

CA_FILE=/etc/ssl/certs/securehr-root-ca.pem
TRUST_STORE=/tmp/cacerts

if [ -d "$CA_FILE" ]; then
  # Docker creates an empty directory when the mounted host file does not exist.
  echo "ERROR: $CA_FILE is a directory: edge/certs/rootCA.pem is missing." \
    "Create it first (edge/CERTIFICATES.md), then delete the empty edge/certs/rootCA.pem folder." >&2
  exit 1
fi

if [ -e "$CA_FILE" ]; then
  # The root filesystem is read-only; /tmp is a tmpfs (backend/compose.yaml).
  cp "$JAVA_HOME/lib/security/cacerts" "$TRUST_STORE"
  chmod 600 "$TRUST_STORE"
  if ! keytool -importcert -noprompt -trustcacerts -alias securehr-root-ca \
      -file "$CA_FILE" -keystore "$TRUST_STORE" -storepass changeit >/dev/null 2>&1; then
    echo "ERROR: cannot import the CA certificate at $CA_FILE (is edge/certs/rootCA.pem valid?)" >&2
    exit 1
  fi
  echo "Trusting the local CA from $CA_FILE" >&2
  set -- -Djavax.net.ssl.trustStore="$TRUST_STORE" -Djavax.net.ssl.trustStorePassword=changeit "$@"
fi

exec java "$@" -XX:MaxRAMPercentage=75 org.springframework.boot.loader.launch.JarLauncher
