#!/usr/bin/env bash
#
# Resolve the newest golang.org/x/mobile version that supports a given Go
# version, i.e. whose go.mod "go" directive is <= GO_VERSION.
#
# Rationale:
#   The build Go version is fixed solely by v2ray-core's go.mod. gomobile is
#   built from golang.org/x/mobile, which only publishes pseudo-versions and
#   whose go.mod minimum keeps moving forward. We therefore take the newest
#   x/mobile commit whose go.mod still accepts that Go version.
#
# GitHub API usage: none. Resolution uses:
#   1. proxy.golang.org: latest version, canonical version for a commit, and
#      go.mod contents (plain module proxy, no API rate limit).
#   2. A blobless git clone of golang.org/x/mobile (~1.5 MB) only when the
#      latest version is too new. History and go.mod files are read locally;
#      missing blobs are fetched on demand from go.googlesource.com (git
#      protocol), with the github.com mirror as fallback. Neither is the
#      GitHub REST API.
#
# Environment:
#   GO_VERSION           required, the build Go version, e.g. 1.27.4
#   X_MOBILE_VERSION     optional pin; skips resolution (still validated)
#   X_MOBILE_GIT_URL     optional clone URL override (testing)
#   X_MOBILE_GIT_MIRROR  optional clone fallback URL
#   GITHUB_OUTPUT/GITHUB_ENV optional; CI writes the values there too
#
# stdout (key=value):
#   x_mobile_version, x_mobile_go
#
set -euo pipefail

PROXY="https://proxy.golang.org"
MOBILE_GIT_URL="${X_MOBILE_GIT_URL:-https://go.googlesource.com/mobile}"
MOBILE_GIT_MIRROR="${X_MOBILE_GIT_MIRROR:-https://github.com/golang/mobile}"

log() {
    printf '%s\n' "$*" >&2
}

die() {
    log "ERROR: $*"
    exit 1
}

emit() {
    printf '%s=%s\n' "$1" "$2"
    if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
        printf '%s=%s\n' "$1" "$2" >>"$GITHUB_OUTPUT"
    fi
}

emit_env() {
    if [[ -n "${GITHUB_ENV:-}" ]]; then
        printf '%s=%s\n' "$1" "$2" >>"$GITHUB_ENV"
    fi
}

fetch() {
    curl -fsSL --retry 3 --retry-delay 2 --max-time 60 "$1"
}

# version_gt A B -> true when A > B, comparing dotted numeric versions.
version_gt() {
    [[ "$1" != "$2" ]] || return 1
    [[ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -1)" == "$1" ]]
}

# version_line <go.mod contents> -> the go directive value.
version_line() {
    printf '%s\n' "$1" | awk '$1 == "go" { print $2; exit }'
}

# json_version <single-line JSON> -> .Version
json_version() {
    printf '%s' "$1" \
        | sed -n 's/.*"Version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p'
}

# proxy_mod_go <version> -> go directive of that x/mobile version.
proxy_mod_go() {
    local mod
    mod=$(fetch "${PROXY}/golang.org/x/mobile/@v/$1.mod") || return 1
    version_line "$mod"
}

# proxy_commit_version <commit> -> canonical pseudo-version.
proxy_commit_version() {
    local info
    info=$(fetch "${PROXY}/golang.org/x/mobile/@v/${1:0:12}.info") || return 1
    json_version "$info"
}

GO_VERSION="${GO_VERSION:-}"
[[ -n "$GO_VERSION" ]] || die "GO_VERSION is required (e.g. 1.27.4)"
[[ "$GO_VERSION" != v* ]] || die "GO_VERSION must not start with 'v' (e.g. 1.27.4)"
log "GO version from v2ray-core: ${GO_VERSION}"

chosen_version=""
chosen_go=""

# ---- Explicit pin: validate and keep it ------------------------------------
if [[ -n "${X_MOBILE_VERSION:-}" ]]; then
    chosen_version="$X_MOBILE_VERSION"
    if ! chosen_go=$(proxy_mod_go "$chosen_version"); then
        die "failed to read go.mod of pinned golang.org/x/mobile@${chosen_version}"
    fi
    if version_gt "$chosen_go" "$GO_VERSION"; then
        die "golang.org/x/mobile@${chosen_version} requires Go >= ${chosen_go}, which is newer than GO_VERSION ${GO_VERSION}"
    fi
    log "using pinned golang.org/x/mobile@${chosen_version}"
fi

# ---- Fast path: is the newest x/mobile already supported? -----------------
if [[ -z "$chosen_version" ]]; then
    latest_info=$(fetch "${PROXY}/golang.org/x/mobile/@latest") \
        || die "failed to query golang.org/x/mobile@latest from proxy.golang.org"
    latest_version=$(json_version "$latest_info")
    [[ -n "$latest_version" ]] || die "cannot parse golang.org/x/mobile@latest"

    if ! latest_go=$(proxy_mod_go "$latest_version"); then
        die "failed to read go.mod of golang.org/x/mobile@${latest_version}"
    fi
    log "latest golang.org/x/mobile: ${latest_version} (requires Go >= ${latest_go})"

    if ! version_gt "$latest_go" "$GO_VERSION"; then
        chosen_version="$latest_version"
        chosen_go="$latest_go"
    fi
fi

# ---- Slow path: walk x/mobile history for the newest compatible commit ----
if [[ -z "$chosen_version" ]]; then
    log "latest x/mobile requires Go > ${GO_VERSION}; resolving from history"
    command -v git >/dev/null 2>&1 || die "git is required to search x/mobile history"

    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    repo="$tmp/mobile.git"

    if git clone --quiet --bare --filter=blob:none --single-branch \
        --branch master "$MOBILE_GIT_URL" "$repo" 2>/dev/null; then
        log "cloned x/mobile history from ${MOBILE_GIT_URL}"
    elif git clone --quiet --bare --filter=blob:none --single-branch \
        --branch master "$MOBILE_GIT_MIRROR" "$repo" 2>/dev/null; then
        log "cloned x/mobile history from ${MOBILE_GIT_MIRROR}"
    else
        die "failed to clone golang.org/x/mobile history"
    fi

    # Commits that touched go.mod, newest first. The go directive is
    # non-decreasing over this history, so the versions that are "too new"
    # form a prefix and can be found with a binary search.
    mapfile -t go_mod_commits < <(git -C "$repo" log --format=%H refs/heads/master -- go.mod)
    ((${#go_mod_commits[@]} > 0)) || die "x/mobile go.mod history is empty"

    go_at() {
        git -C "$repo" show "$1:go.mod" 2>/dev/null | awk '$1 == "go" { print $2; exit }'
    }

    chosen_commit=""
    newest_go=$(go_at "${go_mod_commits[0]}")
    [[ -n "$newest_go" ]] || die "cannot read go.mod at x/mobile HEAD"

    if ! version_gt "$newest_go" "$GO_VERSION"; then
        latest_version=$(proxy_commit_version "$(git -C "$repo" rev-parse refs/heads/master)") \
            || die "failed to resolve x/mobile HEAD version via proxy.golang.org"
        chosen_version="$latest_version"
        chosen_go="$newest_go"
    else
        lo=0
        hi=$((${#go_mod_commits[@]} - 1))
        boundary=-1
        while ((lo <= hi)); do
            mid=$(((lo + hi) / 2))
            mid_go=$(go_at "${go_mod_commits[mid]}")
            [[ -n "$mid_go" ]] || die "cannot read go.mod at ${go_mod_commits[mid]}"
            if version_gt "$mid_go" "$GO_VERSION"; then
                boundary=$mid
                lo=$((mid + 1))
            else
                hi=$((mid - 1))
            fi
        done

        ((boundary >= 0)) || die "internal error: no incompatible go.mod commit found"
        if ((boundary == ${#go_mod_commits[@]} - 1)); then
            die "no golang.org/x/mobile version supports Go ${GO_VERSION}"
        fi

        # This commit is the oldest one that raised the requirement above
        # GO_VERSION. Its parent is the newest commit that still supports it.
        chosen_commit=$(git -C "$repo" rev-parse "${go_mod_commits[boundary]}^") \
            || die "cannot find the parent of ${go_mod_commits[boundary]}"
        chosen_go=$(go_at "$chosen_commit")
        [[ -n "$chosen_go" ]] || die "cannot read go.mod at ${chosen_commit}"
        chosen_version=$(proxy_commit_version "$chosen_commit") \
            || die "failed to resolve x/mobile commit ${chosen_commit} via proxy.golang.org"
    fi
fi

[[ -n "$chosen_version" && -n "$chosen_go" ]] || die "failed to resolve a golang.org/x/mobile version"

# Final sanity check: never hand out a version that needs a newer Go.
version_gt "$chosen_go" "$GO_VERSION" \
    && die "resolved golang.org/x/mobile@${chosen_version} requires Go >= ${chosen_go} > ${GO_VERSION}"

log "chosen golang.org/x/mobile: ${chosen_version} (requires Go >= ${chosen_go}, build Go ${GO_VERSION})"

emit "x_mobile_version" "$chosen_version"
emit "x_mobile_go" "$chosen_go"
emit_env "X_MOBILE_VERSION" "$chosen_version"
