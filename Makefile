.DEFAULT_GOAL := all

asset:
	bash gen_assets.sh download

setVersion:
	bash set_v2ray_core_version.sh

fetchDep:
	go get -u golang.org/x/mobile@latest
	go install golang.org/x/mobile/cmd/...@latest
	go mod tidy

BuildMobile:
	gomobile init
	gomobile bind -v -androidapi 16 -ldflags='-s -w -extldflags=-Wl,-z,max-page-size=16384' github.com/zhaoguomanong/AndroidLibV2rayLite

all: asset setVersion fetchDep BuildMobile
	@echo DONE
