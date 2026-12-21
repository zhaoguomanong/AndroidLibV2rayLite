.DEFAULT_GOAL := all
SHELL := /bin/bash

# golang.org/x/mobile 不使用 @latest：按 GO_VERSION（由 v2ray-core 的 go.mod
# 决定）选择仍支持该 Go 版本的最新 x/mobile。CI 会把解析结果通过环境变量
# X_MOBILE_VERSION 传进来，避免在 make 里重复查询。
X_MOBILE_VERSION ?=

asset:
	bash gen_assets.sh download

setVersion:
	bash set_v2ray_core_version.sh

# 单独查看 GO_VERSION 对应的 x/mobile 版本（不修改文件）。
# 例如：GO_VERSION=1.27.4 make resolveXMobile
resolveXMobile:
	bash resolve_x_mobile_version.sh

fetchDep:
	@set -euo pipefail; \
	ver="$(X_MOBILE_VERSION)"; \
	if [[ -z "$$ver" ]]; then \
		ver="$$(bash resolve_x_mobile_version.sh | sed -n 's/^x_mobile_version=//p')"; \
	fi; \
	if [[ -z "$$ver" ]]; then \
		echo "ERROR: cannot resolve golang.org/x/mobile version (is GO_VERSION set?)" >&2; \
		exit 1; \
	fi; \
	echo "using golang.org/x/mobile@$$ver"; \
	go get "golang.org/x/mobile@$$ver"; \
	go install "golang.org/x/mobile/cmd/...@$$ver"; \
	go mod tidy

# 不执行 `gomobile init`：其内部写死了
#   go install golang.org/x/mobile/cmd/gobind@latest
# 会绕过上面固定的版本；老 Go（如 1.17）解析最新 x/mobile 的
# `go 1.26.0` 时会报 invalid go version。
# `gomobile bind` 自己会调用 buildEnvInit，只要求 $GOPATH/pkg/gomobile
# 目录存在，且 PATH 中有固定版本的 gobind/gomobile（fetchDep 已安装）。
BuildMobile:
	@set -euo pipefail; \
	gopath="$$(go env GOPATH)"; gopath="$${gopath%%:*}"; \
	bin_dir="$$(go env GOBIN)"; \
	if [[ -z "$$bin_dir" ]]; then bin_dir="$$gopath/bin"; fi; \
	if [[ ! -x "$$bin_dir/gomobile" || ! -x "$$bin_dir/gobind" ]]; then \
		echo "ERROR: gomobile/gobind not found in $$bin_dir; run 'make fetchDep' first" >&2; \
		exit 1; \
	fi; \
	mkdir -p "$$gopath/pkg/gomobile"; \
	export PATH="$$bin_dir:$$PATH"; \
	gomobile bind -v -androidapi 16 -ldflags='-s -w -extldflags=-Wl,-z,max-page-size=16384' github.com/zhaoguomanong/AndroidLibV2rayLite

all: asset setVersion fetchDep BuildMobile
	@echo DONE
