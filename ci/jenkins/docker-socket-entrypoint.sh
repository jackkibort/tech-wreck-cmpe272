#!/bin/sh
# Gives the jenkins user access to the host Docker socket and trusts the local certificate
# authority, then starts Jenkins as jenkins.
#
# The socket's group differs by host: "docker" (often gid 999) on Linux, root (gid 0) on Docker
# Desktop. Rather than hard-coding a gid, read it from the mounted socket and add jenkins to a
# group with that gid. Access to this socket is equivalent to root on the host; that trade-off
# is accepted for the single-machine proof of concept (Section 11.4, see /ci/README.md).
set -eu

SOCKET=/var/run/docker.sock

if [ -S "$SOCKET" ]; then
  gid=$(stat -c %g "$SOCKET")
  group=$(getent group "$gid" | cut -d: -f1 || true)
  if [ -z "$group" ]; then
    group=docker-host
    groupadd --gid "$gid" "$group"
  fi
  usermod -aG "$group" jenkins
fi

# Trust the local certificate authority (edge/CERTIFICATES.md), so the Keycloak sign-in can call
# https://auth.securehr.local. Imported on every start, since the JDK's store lives in the image.
CA=/etc/ssl/certs/securehr-root-ca.pem
if [ -f "$CA" ]; then
  keytool -delete -cacerts -storepass changeit -alias securehr-root-ca >/dev/null 2>&1 || true
  keytool -importcert -noprompt -cacerts -storepass changeit -alias securehr-root-ca -file "$CA" >/dev/null
fi

exec setpriv --reuid=jenkins --regid=jenkins --init-groups \
  env HOME=/var/jenkins_home /usr/bin/tini -- /usr/local/bin/jenkins.sh "$@"
