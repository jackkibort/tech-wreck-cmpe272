#!/usr/bin/env sh
set -eu
docs_api=$(cd "$(dirname "$0")/.." && pwd)
out="$docs_api/../docs/evidence/docs-api"
report_plugin=org.apache.maven.plugins:maven-surefire-report-plugin:3.5.6

cd "$docs_api"
./mvnw -B clean verify
./mvnw -B -q "$report_plugin:report-only" "$report_plugin:failsafe-report-only" -DlinkXRef=false

rm -rf "$out/unit-tests" "$out/integration-tests" "$out/coverage"
mkdir -p "$out/unit-tests" "$out/integration-tests"
cp target/reports/surefire.html "$out/unit-tests/index.html"
cp target/reports/failsafe.html "$out/integration-tests/index.html"
for d in unit-tests integration-tests; do
  cp -r target/reports/css target/reports/images "$out/$d/" 2>/dev/null || true
done
cp -r target/site/jacoco "$out/coverage"
echo "Evidence written to docs/evidence/docs-api"
