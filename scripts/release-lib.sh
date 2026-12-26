# Shared by the release scripts. Source it, do not run it.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

fail() {
    echo "$1" >&2
    exit 1
}

version="${1:-}"
build="${2:-}"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$build" =~ ^[1-9][0-9]*$ ]] || fail "Usage: $0 <version> <build>, such as 2.0.0 100"
[ -z "$(git status --porcelain)" ] || fail "There are uncommitted changes: a release is built from a commit"

# Every build made leaves a tag, so its number is never given out again: the stores refuse a
# repeated one, but only after the upload.
fresh() {
    local tag last=99
    git fetch --quiet --tags origin || fail "The tags of earlier builds could not be read from the server"
    for tag in $(git tag --list "$1/*"); do
        [ "${tag##*-}" -le "$last" ] || last="${tag##*-}"
    done
    [ "$build" -gt "$last" ] || fail "Build $build is taken: the next one is $((last + 1))"
}

made() {
    git tag "$1/$version-$build"
}

# Looks for the demo mode in what it is given. If that could not be read, it fails as well.
without_demo() {
    local found
    found="$(LC_ALL=C grep -acE "DemoLaunch|demoWatch|startFromWatchFace|demo-")" || [ "$found" = 0 ] || fail "The package could not be read"
    [ "$found" = 0 ] || fail "It carries the demo mode"
}

# Keys and passwords live outside the repository, in files of shell variables.
load() {
    [ -f "$1" ] || return 0
    set -a
    # shellcheck disable=SC1090
    . "$1"
    set +a
}

need() {
    local name
    for name in "$@"; do
        [ -n "${!name:-}" ] || fail "Missing $name (see docs/publicar.md)"
    done
}
