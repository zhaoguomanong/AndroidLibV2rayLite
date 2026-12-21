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

# v2ray-core v4/v5 的 Go import path 必须与 go.mod 的主版本一致。
# 源码默认按 v5 编写；切到 v4 时全局改为 v4，切回 v5 时再改回来。
case "${V2_MAIN_VERSION}" in
    v4)
        from="v5"
        to="v4"
        ;;
    v5)
        from="v4"
        to="v5"
        ;;
    *)
        echo "ERROR: unsupported v2ray-core main version: ${V2_MAIN_VERSION}" >&2
        exit 1
        ;;
esac

echo "rewrite Go imports: github.com/v2fly/v2ray-core/${from} -> github.com/v2fly/v2ray-core/${to}"
while IFS= read -r -d '' file; do
    sed -i "s#github\.com/v2fly/v2ray-core/${from}#github.com/v2fly/v2ray-core/${to}#g" "$file"
done < <(find . -type f -name '*.go' -not -path './.git/*' -print0)

if [[ -f "go.sum" ]]; then
    rm -f go.sum
fi
