#!/usr/bin/env bash
#
# test-prechecks.sh - runs release::prechecks against a throwaway repository
#
# Copyright (c) 2026 Mihai Bojin, https://MihaiBojin.com/
#
# Licensed under the Apache License, Version 2.0
#   http://www.apache.org/licenses/LICENSE-2.0
#

set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../" && pwd -P)"
readonly DIR

WORK="$(mktemp -d)"
readonly WORK
trap 'rm -rf "$WORK"' EXIT

git init --quiet --bare "$WORK/remote"
git init --quiet --initial-branch main "$WORK/repo"
cd "$WORK/repo"
git remote add origin "$WORK/remote"
git -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false \
  commit --quiet --allow-empty --message one
for tag in v3.0.0 app/v1.2.0 other/v9.0.0 nested/app/v8.0.0; do
  git -c tag.gpgsign=false tag "$tag"
done
git push --quiet origin main --tags

# expect <status> <text the output has to contain> <arguments...>
expect() {
  local want="$1" text="$2" out status=0
  shift 2
  out="$(bash "$DIR/dist/releasetools.bash" release::prechecks "$@" 2>&1)" || status=$?
  if [ "$status" -ne "$want" ] || [[ "$out" != *"$text"* ]]; then
    echo "FAILED: release::prechecks $*" >&2
    echo "  wanted exit $want and '$text', got exit $status and:" >&2
    echo "$out" >&2
    exit 1
  fi
}

# Without a prefix, only v<version> tags count.
expect 0 "3.0.0 -> 3.0.1, and v3.0.1 is free." 3.0.1 --branch main
expect 1 "tag 'v3.0.0' already exists" 3.0.0
expect 1 "the newest release is 3.0.0" 2.0.0

# With one, only that project's tags do.
expect 0 "1.2.0 -> 1.2.1, and app/v1.2.1 is free." 1.2.1 --tag-prefix app/ --branch main
expect 0 "1.2.0 -> 3.0.0, and app/v3.0.0 is free." 3.0.0 --tag-prefix app/
expect 1 "tag 'app/v1.2.0' already exists" 1.2.0 --tag-prefix app/
expect 1 "the newest release is 1.2.0" 1.1.0 --tag-prefix app/
expect 0 "0.0.0 -> 0.1.0, and new/v0.1.0 is free." 0.1.0 --tag-prefix new/
expect 0 "3.0.0 -> 3.0.1, and v3.0.1 is free." 3.0.1 --tag-prefix ""

# A pattern would match other projects' tags.
expect 1 "is not a valid tag name" 1.2.1 --tag-prefix 'a*/'
expect 1 "--tag-prefix needs a value" 1.2.1 --tag-prefix

echo "release::prechecks behaves as documented."
