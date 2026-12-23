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
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$build" =~ ^[0-9]+$ ]] || fail "Usage: $0 <version> <build>, such as 2.0.0 100"
[ -z "$(git status --porcelain)" ] || fail "There are uncommitted changes: a release is built from a commit"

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
