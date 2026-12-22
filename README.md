# AndroidLibV2rayLite

## GitHub Actions 自动编译

`.github/workflows/main.yml`（**Build-libv2ray-tun2socks-apk**）会同时编译并上传：

| 产物 | 内容 |
| --- | --- |
| `libv2ray.aar`、`libv2ray-sources.jar` | `gomobile bind -androidapi 16` 生成，`minSdkVersion=16` |
| `go.mod`、`go.sum` | 本次编译实际使用的模块依赖与校验和 |
| `libtun2socks.so.tgz` | arm64-v8a / armeabi-v7a / x86 / x86_64 的 `libtun2socks.so`，均按 16 KB page size 对齐 |
| `*.apk` | release APK（4 个 ABI + universal） |

最后会基于本次编译的库构建 release APK，versionName 会带上本次
Release tag（例如 `1.7.19-core-v5.57.2`）。APK 会上传到同一个 Release，
universal APK 同时作为 artifact 保存。

触发方式：

- 手动 **Run workflow**：可指定 v2ray-core 版本（留空则自动选择）；`release_tag` 可选
- push `master` / push `v*` tag / 手动未填 `release_tag`：尝试以本次选择的 v2ray-core 版本为 tag 发布；该 Release 已存在则跳过
- 手动填写 `release_tag`：以该 tag 发布；已存在则覆盖同名资产
- Pull Request：编译并上传 artifact；Release 规则与其它触发一致
- 定时任务：每 8 小时运行一次（00:36 / 08:36 / 16:36 UTC，北京时间 08:36 / 16:36 / 00:36），`v2ray_version` 为空时自动选择上游最新版本

> 定时任务使用默认分支上的 workflow；GitHub 的 cron 按 UTC 执行。
>
> 未填写 `release_tag` 时使用本次选择的 v2ray-core 版本作为 Release tag，即使由 `v*` git tag 触发也是如此。
> 自动模式只创建缺失的 Release，不修改已存在的；只有手动填写 `release_tag` 才会强制覆盖资产。
>
> 新建 Release 时的标记规则：只有 `release_tag` 完全等于本次编译的 `V2RAY_VERSION`，
> 且该版本不低于 v2fly/v2ray-core 当前最新版本（latest release 与最新 pre-release
> 中较高者）时，才作为正式版本标记为 latest release；其他情况视为非正式版本，
> 发布为 pre-release（不会成为 latest release）。

`v2ray_version` 留空时，会调用一次 GitHub API 获取 v2fly/v2ray-core 的
releases，从同一份响应中取 latest release 与最新 pre-release，按版本号取较高者
作为本次编译的 `V2RAY_VERSION`。

Go 版本**只由所选 v2ray-core tag 的 `go.mod` 决定**（`toolchain` 优先，否则
`go` 指令），不再受 x/mobile 影响。

`golang.org/x/mobile` 不使用 `@latest`，而是在上述 Go 版本下选**仍支持它的
最新版本**（其 `go.mod` 的 `go` 指令 <= GO_VERSION）：

1. 先查 `proxy.golang.org` 的 `@latest`；若它要求的 Go 不高于本次 Go 版本，
   直接使用（常见情况，无额外请求）。
2. 否则对 x/mobile 的 git 历史做一次约 1.5 MB 的 blobless clone，在改过
   `go.mod` 的提交中二分查找：取第一个把最低 Go 要求提高到 GO_VERSION 之上的
   提交，使用它的父提交；再通过 `proxy.golang.org` 解析成规范 pseudo-version。
3. 该版本会写入 `go.mod`/`go.sum`，随 artifact 一起上传。

构建时不再执行 `gomobile init`：它内部固定执行
`go install golang.org/x/mobile/cmd/gobind@latest`，会绕过上面固定的版本，
在旧 Go 下还会因解析最新 x/mobile 的 `go 1.26.0` 而报 `invalid go version`。
`gomobile bind` 只需要 `$GOPATH/pkg/gomobile` 目录存在且 PATH 中有固定版本的
`gobind`/`gomobile`（由 `fetchDep` 安装），Makefile 已按此处理。

x/mobile 解析全程不调用 GitHub REST API：正常路径只用 `proxy.golang.org`；
回看历史时使用 `go.googlesource.com`（失败则回退到 `github.com/golang/mobile`
的 git 协议，仍不是 REST API）。自动模式下 GitHub API 只在查询 v2ray-core
releases 时调用 1 次；手动指定 `v2ray_version` 时为 0 次。

例如 v2ray-core `v5.57.2` 的 `go.mod` 是 `go 1.26.11` + `toolchain go1.27.4`，
因此 Go 版本是 `1.27.4`；当时最新的 x/mobile 要求 Go 1.26.0，满足条件，直接
固定该最新版本。若换成较老的 v2ray-core（例如 Go 1.17），则会自动回退到
仍然支持 Go 1.17 的最后一个 x/mobile 版本。

> 以上适用于本仓库 `master` 分支（v2ray-core v5.x）。v4.x 请切换到本仓库的 `v4.x` 分支。

SDK 组件：

- `libv2ray` 任务：cmdline-tools `8512546`、`platforms;android-36`、
  `platforms;android-37.0`、`build-tools;37.0.0`；
- `tun2socks` 任务：cmdline-tools `12266719`、`platforms;android-37.0`、
  `build-tools;37.0.0`（实际只用 NDK 编译）；
- `libv2ray` / `tun2socks` 的 NDK 固定安装 `ndk;23.2.8568313`（r23c）到
  `$ANDROID_HOME/ndk/23.2.8568313`。

`apk` 任务只负责按 v2rayNG 1.7.19 自身要求准备基础环境并构建，其 Android
构建配置由 v2rayNG 仓库维护。

为保证 minSdk 16 不变，CI 使用仍支持 API 16 的 NDK 23（r23c），
因此 `Makefile`、`compile-tun2socks.sh`、`tun2socks.mk` 都不需要修改。

并发策略：`concurrency.group` 包含 `v2ray_version` 和 `release_tag`，
`cancel-in-progress: false`。因此同时手动触发不同 v2ray 版本可以并行运行；
相同的输入组合会排队等待而不是取消正在运行的任务。
同时跑不同版本时建议 `release_tag` 留空，各自使用对应版本作为 Release tag。

> 本地编译需显式设置 `GO_VERSION` 和 `V2RAY_VERSION`，例如
> `GO_VERSION=1.27.4 V2RAY_VERSION=v5.57.2 make all`。两者缺失会直接失败；
> `V2RAY_VERSION` 必须以 `v` 开头，`GO_VERSION` 不能带 `v` 前缀；
> `go.mod` 里的 go 版本直接使用 `GO_VERSION` 的值，不做补位或截断。
> tun2socks 仍用 `NDK_HOME=... ./compile-tun2socks.sh` 编译。
>
> `make all` 会根据 `GO_VERSION` 自动选择支持的 x/mobile 版本；可用
> `X_MOBILE_VERSION=...` 显式覆盖（版本不兼容时直接报错），或用
> `GO_VERSION=1.27.4 make resolveXMobile` 只查看解析结果。解析需要
> `curl`、`git` 和支持 `sort -V` 的 sort。
