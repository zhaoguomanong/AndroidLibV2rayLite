#!/usr/bin/env bash

set -euo pipefail

if [[ -z "${V2RAY_VERSION:-}" || -z "${GO_VERSION:-}" ]]; then
    echo "ERROR: V2RAY_VERSION and GO_VERSION environment variables must be set" >&2
    exit 1
fi

if [[ "${V2RAY_VERSION}" != v* ]]; then
    echo "ERROR: V2RAY_VERSION must start with 'v' (e.g. v5.57.2)" >&2
    exit 1
fi

if [[ "${GO_VERSION}" == v* ]]; then
    echo "ERROR: GO_VERSION must not start with 'v' (e.g. 1.27.4)" >&2
    exit 1
fi

V2_MAIN_VERSION="${V2RAY_VERSION%%.*}"

echo "v2ray core version --->    ${V2RAY_VERSION}"
echo "v2ray main version --->    ${V2_MAIN_VERSION}"
echo "go version         --->    ${GO_VERSION}"

cat > go.mod <<EOF
module github.com/zhaoguomanong/AndroidLibV2rayLite

go ${GO_VERSION}

require (
	github.com/v2fly/v2ray-core/${V2_MAIN_VERSION} ${V2RAY_VERSION}
)

EOF

if [[ -f "go.sum" ]]; then
    rm -f go.sum
fi
