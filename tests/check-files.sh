#!/bin/sh
# Checks that run without Windows: every .ps1 starts with a UTF-8 BOM (Windows PowerShell 5.1
# reads Korean text wrongly without it), every .bat is ASCII, and the files a build needs exist.
# The real tests (tests/*.Tests.ps1) need Windows; see
# https://rubidus-api.github.io/egg_cleaner/en/reference-tests.html
set -eu
cd "$(dirname "$0")/.."
rc=0
for f in $(find src tests -name '*.ps1'); do
  head -c3 "$f" | od -An -tx1 | grep -q 'ef bb bf' || { echo "check-files: $f has no UTF-8 BOM" >&2; rc=1; }
done
for f in *.bat; do
  if LC_ALL=C grep -q '[^ -~[:space:]]' "$f"; then echo "check-files: $f is not ASCII" >&2; rc=1; fi
done
for f in build.bat src/EggCleaner.ps1 src/EggCleaner.Core.ps1 launcher/EggCleanerGui.cs launcher/app.manifest LICENSE; do
  test -f "$f" || { echo "check-files: missing $f" >&2; rc=1; }
done
[ $rc = 0 ] && echo "check-files: ok"
exit $rc
