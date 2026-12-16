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

`v2ray_version` 留空时，会查询 v2fly/v2ray-core 的 latest release 与最新
pre-release，按版本号取较高者作为本次编译的 `V2RAY_VERSION`。

Go 版本不写死，而是根据所选的 v2ray-core tag 自动解析：

1. 读取该 tag 的 `go.mod`：优先用 `toolchain` 指令，没有则用 `go` 指令。
2. 读取 `golang.org/x/mobile@latest` 的 `go.mod` 最低 Go 要求。
3. 取两者的较大值作为实际构建 Go 版本（保证 v2ray-core 和 gomobile 都能编译）。

例如 v2ray-core `v5.57.2` 的 `go.mod` 是 `go 1.26.11` + `toolchain go1.27.4`，
最终使用 Go `1.27.4`。

> 以上适用于本仓库 `master` 分支（v2ray-core v5.x）。v4.x 请切换到本仓库的 `v4.x` 分支。

SDK 组件（`libv2ray` / `tun2socks` 任务）：

- cmdline-tools `8512546`、`platforms;android-33`、`build-tools;33.0.0`；
- NDK 固定安装 `ndk;22.1.7171670`（r22b）到 `$ANDROID_HOME/ndk/22.1.7171670`，
  不再依赖无版本号的 `ndk-bundle`。

`apk` 任务只负责按 v2rayNG 1.7.19 自身要求准备基础环境并构建，其 Android
构建配置由 v2rayNG 仓库维护。

为保证 minSdk 16 不变，CI 使用仍支持 API 16 的 NDK 22（NDK r26+ 最低只支持 API 21），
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
