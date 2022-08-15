#!/usr/bin/env bash

source _V2RAY_VERSION_


GO_MOD_TEMPLATE=$(cat << EOF
module github.com/zhaoguomanong/AndroidLibV2rayLite

go "\$go_version"

require (
	github.com/v2fly/v2ray-core/"\$main_version" "\$v2ray_core_version"
)

EOF
)


GO_VER="${go_version}"
if [[ -n "${GO_VERSION}" ]]; then
    GO_VER_1ST=$(echo "${GO_VERSION}" | cut -d '.' -f1)
    GO_VER_2ND=$(echo "${GO_VERSION}" | cut -d '.' -f2)
    GO_VER="${GO_VER_1ST}.${GO_VER_2ND}"
fi
V2_VER="${v2ray_version}"
if [[ -n "${V2RAY_VERSION}" ]]; then
    V2_VER="${V2RAY_VERSION}"
fi
V2_MAIN_VERSION=$(echo "${V2_VER}" | cut -d '.' -f1)


echo "v2ray core version --->    ${V2_VER}"
echo "v2ray main version --->    ${V2_MAIN_VERSION}"
echo "go version         --->    ${GO_VER}"


GO_MOD=$(echo "${GO_MOD_TEMPLATE}" \
    | sed "s+\"\$go_version\"+${GO_VER}+g" \
    | sed "s+\"\$v2ray_core_version\"+${V2_VER}+g" \
    | sed "s+\"\$main_version\"+${V2_MAIN_VERSION}+g")
echo "${GO_MOD}" > go.mod
if [[ -f "go.sum" ]]; then
    rm -f go.sum
fi
