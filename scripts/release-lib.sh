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
    for tag in $(git tag --list "$1/*"); do
        [ "${tag##*-}" -le "$last" ] || last="${tag##*-}"
    done
    [ "$build" -gt "$last" ] || fail "Build $build is taken: the next one is $((last + 1))"
}

made() {
    git tag "$1/$version-$build"
}

# Reads everything it is given: stopping at the first match would break the pipe, and with
# pipefail that reads as no match.
has() {
    [ "$(LC_ALL=C grep -acE "$1" || true)" -gt 0 ]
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
