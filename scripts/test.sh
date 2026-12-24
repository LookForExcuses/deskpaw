#!/bin/sh
set -e
cd "$(dirname "$0")/.."
mkdir -p dist
swiftc -parse-as-library DeskPawCore.swift tests/run_tests.swift -o dist/deskpaw_tests
./dist/deskpaw_tests
rm -f dist/deskpaw_tests
node --check web/app.js
for f in web/api/*.mjs; do
  node --check "$f"
done
echo "DeskPaw test suite & web JS checks passed."
