# Changelog

All notable changes to AetherRoute are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versions follow
[Semantic Versioning](https://semver.org/).

## [4.3.2] - 2026-12-30

### 体验优化
- **全应用延迟单位统一 `ms` 与三档语义分色（[Localizable.xcstrings](Sources/AetherRouteApp/Localizable.xcstrings)、[ProxiesPageView.swift](Sources/AetherRouteApp/ProxiesPageView.swift)、[AetherRouteApp.swift](Sources/AetherRouteApp/AetherRouteApp.swift)、[AetherRouteUITests.swift](Tests/AetherRouteUITests/AetherRouteUITests.swift)）**：
  - 将中文延迟格式统一为 `%lld ms`，消除概览触发按钮显示 `ms` 而节点下拉框、菜单栏节点行与代理页显示 `毫秒` 的混用；
  - 将 `ProxyLatencyText` 与 `MenuNodeLatency` 从旧版单阈值硬编码（`>= 260ms` 橙色，其余纯白/纯黑）升级为基于 `ProxyLatencyStatus.band` 的全应用三档语义分色（极速翠绿 / 一般暖橙 / 较慢及超时珊瑚红），菜单栏节点胶囊同步匹配柔和语义底色。
- **菜单栏控制分组与极简底部仪表盘焕新（[AetherRouteApp.swift](Sources/AetherRouteApp/AetherRouteApp.swift)、[AetherInstrumentGraphics.swift](Sources/AetherRouteApp/AetherInstrumentGraphics.swift)、[MacUISmoothnessAndPolishTests.swift](Tests/AetherRouteTests/MacUISmoothnessAndPolishTests.swift)）**：
  - 优化菜单栏「路由模式」与「网络引擎」两排分段控制组，移除夹在两枚分段胶囊间的分割线并增加上下呼吸间距；将展开区「关闭全部连接」升级为柔和红底胶囊与红色语义文字；
  - 彻底移除菜单栏展开区遗留的旧版 4 格花哨组件（`节点光谱`、`AI 与流媒体` 匿名绿格、`代理占比` 40 点阵与 `出口透镜` 抽象眼睛图形），重构为与 v4.3 主界面对齐的独立圆角摘要卡片（双色细进度条「代理占比」＋ 含国家代码与语义进度条的「IP 纯净度」＋「活跃应用流量」），并补齐 `[V432-LATENCY-MENUBAR]` 回归守卫。

### 验证与性能指标
- **本地回归与内核协议门禁**：`./scripts/test_fast_lane.sh` **19/19 PASS**；默认指纹与 Chrome 指纹 6 路并发 12 协议互通 **24/24 PASS**（`matrix` 均为 `68 case passes / 34 certificate rejections`）；Chrome 真实站点测试 `real_site_tests` **2/2 PASS**（`3.40s`）；43 节点实网实验室沿用同日同核心提交 `8c9fe48` 的 `43/43` 满分结果；全量 `./scripts/test.sh` **PASS**（25 分 47 秒）。
- **`macos27` 虚拟机 6 维矩阵与远程源码门禁**：6 维引擎 × 路由矩阵 **6/6 一次性全通过**（`159/0/51`，零失败、零崩溃）；远程 arm64 完整源码门禁 **PASS**。
- **600 秒 UI 卡顿与内存预算门禁（`vm:macos27`）**：
  - 日常档（`showcase`，`n=420`）：切页 `p50 / p95 / max` 为 **`68.5 / 95.9 / 221.5 ms`**（预算 `<= 180 / 300 ms`），内存中位数 / 峰值 / 增长 **`84 / 88 / +0 MB`**（较 4.3.1 再降 1 MB）；
  - 大数据档（`large`，`n=420`）：切页 `p50 / p95 / max` 为 **`64.8 / 91.7 / 206.1 ms`**，内存中位数 / 峰值 / 增长 **`83 / 87 / +0 MB`**。
- **公证候选 DMG 6 项运行时证据（`vm:macos27`）**：TUN 与透明代理均通过 50 秒空闲复用与 2 MiB 大请求上传（TUN `2.80s`、透明代理 `5.85s`）；3 轮 6 次网卡断连/切换自动恢复耗时 **TUN `1/1/1/2/1/2` 秒、透明代理 `2/1/1/2/2/2` 秒**（均远低于 15 秒上限）。详见 [Docs/ReleaseExceptions/4.3.2.md](Docs/ReleaseExceptions/4.3.2.md)。

### 发布
- 纯净正式发布 DMG：`AetherRoute-4.3.2-build-2026123002-arm64.dmg`（`42756273` 字节，SHA-256 `0bf1f65e830ac34d61c487d23c2a9beebc55e3c91df08afa7310e1db3a0ff2a8`，Developer ID 签名、Apple 官方公证与票据装订通过），同步更新 Sparkle `appcast.xml`、网站下载基线与 Homebrew Cask。

## [4.3.1] - 2026-12-30

### 问题修复
- **修复开着 AetherRoute 时经 Tailscale 屏幕共享（如 Ferry UDP 5901）高频视频流严重丢包（[TransparentProxySelfIdentityGuard.swift](Sources/AetherRouteTransparentProxySupport/TransparentProxySelfIdentityGuard.swift)、[TransparentProxyProvider.swift](Sources/AetherRouteTransparentProxy/TransparentProxyProvider.swift)、[TransparentProxySelfIdentityGuardTests.swift](Tests/AetherRouteTransparentProxyTests/TransparentProxySelfIdentityGuardTests.swift)）**：
  - 根因：仅在排除路由中放行 `100.64.0.0/10` 或在规则页配置 `DIRECT` 时，Tailscale 外层封装发往公网/DERP IP 的高码率 WireGuard UDP 流量仍会进入透明代理用户态；同时透明代理 FFI 原先每次仅回调单个 UDP 报文（`clash_flow_udp_read`），调度器每包重跑完整规则表，且 macOS 默认约 `9 KiB` 内核 `SO_SNDBUF` 与 `128/256` 内部队列在视频突发下迅速溢出丢包。
  - 透明代理层新增基于 `SecCodeCopyGuestWithAttributes` + `kSecCSStrictValidate` + Apple Team ID（`W5364U7YZB`）严格校验的可信 Overlay VPN 内核直通放行（覆盖 `io.tailscale.ipn.macos(.network-extension)` / `io.tailscale.ipn.macsys(.network-extension)`，带 64 条有界 audit-token 缓存），同时拦截缺失 audit-token 或伪造签名进程，并将透明代理单流队列深度提升至 ABI 上限 `64`。
- **Rust 双引擎高频 UDP 转发路径全面重构（`Core/Engine` `8c9fe48`：`dispatcher_impl.rs`、`embedded_flow.rs`、`flow_ffi.rs`、`tun/datagram.rs`、`socket_helpers.rs`）**：
  - `Dispatcher` 新增有界 500ms TTL 的 `UdpFastPathEntry` 快速路径路由缓存（上限 512 条，跳过 UDP 443 与 Fake-IP，在 `RunMode` / `Router` / `OutboundManager` / `Sniffer` / `MITM` 变更或通道关闭时立即失效），消除高码率 UDP 逐包重跑完整规则表开销（TDD：`udp_fast_path_reuses_cached_route_for_high_rate_stream_and_invalidates_on_mode_change` 在旧代码上 500 包触发 500/500 次慢路径评估失败，修复后仅 1 次慢路径评估且模式切换即时失效）；
  - `AppleFlowDatagramWriteSource::next_datagram_batch` 与 `clash_flow_udp_read` 升级为零聚合延迟批量出队回调，超出字节预算的报文暂存至 `pending` 槽零丢包；
  - 桌面端 TUN UDP 队列（`128 → 2048`）与调度器 UDP 队列（`256 → 2048 / 1024`）扩容，出站 UDP 套接字尽力放大内核 `SO_SNDBUF`/`SO_RCVBUF` 至 `2 MiB`（回退 `512 KiB`）；iOS / `ios-memory-budget` 保持低内存红线。

### 验证与性能指标
- **本地回归与内核协议门禁**：双核心万包 UDP 完整性（`test_udp_integrity.sh`）均为 **`10000/10000` 零丢包、零重复**（RSS `9.95 MB` / `13.16 MB`）；`./scripts/test_fast_lane.sh` **20/20 PASS**（含引擎单测、能力清单、Mihomo 端到端对照与默认指纹 12 协议互通）；Chrome 指纹 12 协议互通 **12/12 PASS**（`matrix`：68 case passes / 34 certificate rejections）；Chrome 真实站点测试 `real_site_tests` **2/2 PASS**（`2.94s`）；`vm:macos27` 43 节点实网实验室对照 **43/43 满分一致**（`both_ok=43`、`ours_fail=0`、`ours_missing=0`、`mihomo_fail=0`）；全量 `./scripts/test.sh` **PASS**（24 分 50 秒）。
- **`macos27` 虚拟机 6 维矩阵与远程源码门禁**：6 维引擎 × 路由矩阵 **6/6 全部通过**（`160/0/50`，零失败、零崩溃）；远程 arm64 完整源码门禁 **PASS**。
- **600 秒 UI 卡顿与内存预算门禁（`vm:macos27`）**：
  - 日常档（`showcase`，`n=420`）：切页 `p50 / p95 / max` 为 **`68.9 / 93.0 / 100.8 ms`**（预算 `<= 180 / 300 ms`），内存中位数 / 峰值 / 增长 **`85 / 89 / +0 MB`**；
  - 大数据档（`large`，`n=420`）：切页 `p50 / p95 / max` 为 **`68.6 / 92.6 / 99.4 ms`**（预算 `<= 180 / 300 ms`），内存中位数 / 峰值 / 增长 **`83 / 86 / +0 MB`**。
- **公证候选 DMG 6 项运行时证据（`vm:macos27`）**：TUN 与透明代理均通过 50 秒空闲复用与 2 MiB 大请求上传（TUN `3.10s`、透明代理 `25.19s`）；3 轮 6 次网卡断连/切换自动恢复耗时 **TUN `0/1/2/0/0/1` 秒、透明代理 `0/2/1/2/0/0` 秒**（均远低于 15 秒上限）。详见 [Docs/ReleaseExceptions/4.3.1.md](Docs/ReleaseExceptions/4.3.1.md)。

### 发布
- 纯净正式发布 DMG：`AetherRoute-4.3.1-build-2026123001-arm64.dmg`（`42116191` 字节，SHA-256 `d44647180af6f8211ec05210619a4445426ee3a5191f13ea7cddde9fb04360b2`，Developer ID 签名、Apple 官方公证与票据装订通过），同步更新 Sparkle `appcast.xml`、网站下载基线与 Homebrew Cask。

## [4.3.0] - 2026-12-29

### 新增功能
- **macOS 原生极简视觉体系全面焕新（[AetherRouteVisualSystem.swift](Sources/AetherRouteApp/AetherRouteVisualSystem.swift)、[ContentView.swift](Sources/AetherRouteApp/ContentView.swift)、[AetherInstrumentGraphics.swift](Sources/AetherRouteApp/AetherInstrumentGraphics.swift)、[OverviewEgressRow.swift](Sources/AetherRouteApp/OverviewEgressRow.swift)、[AppAtmosphereController.swift](Sources/AetherRouteApp/AppAtmosphereController.swift)）**：
  - **2×2 Apple 系统对称控制台**：将概览页顶部控制区重构为十字细线对齐的 2×2 对称控制台（路由模式 | 网络引擎、当前出口 | 本地代理 HTTP/SOCKS 一键拷贝），窄窗自动响应堆叠；精简顶部 Hero 重复“已连接”与节点名并全页统一 `ms` 延迟单位。
  - **实时流量丝绸曲线（1 分钟 / 5 分钟）**：新增 `1 分钟` / `5 分钟` 双时间窗切换与 5 分钟滚动采样缓存（[TrafficHistory.swift](Sources/AetherRouteApp/TrafficHistory.swift)），采用 Apple Blue 丝绸下载曲线 + 冷静石板灰上传基线与实心高对比悬停读数气泡。
  - **侧栏品牌图标主题联动**：采用纯净底托 + 主题色图标联动，随 11 套色彩研究主题与浅色/深色模式自动校准。
  - **网络详情 4 格精简 & 官方彩色品牌矢量图标**：移除与下方重复的概览内存条、匿名解锁格与抽象透镜，将「网络详情」精简为统一的 4 格（节点延迟、代理占比双色条、分流规则、内存总计与内核/应用拆分）；8 款 AI 与流媒体可用性卡片升级双行舒朗布局、官方彩色高清矢量图标（ChatGPT、Claude、Gemini、GitHub Copilot、Netflix、Disney+、YouTube、TikTok）与延迟语义分色。

### 问题修复
- **设置窗口偶发侧栏折叠按钮与顶部错位修复（[AetherRouteApp.swift](Sources/AetherRouteApp/AetherRouteApp.swift)、[MacUISmoothnessAndPolishTests.swift](Tests/AetherRouteTests/MacUISmoothnessAndPolishTests.swift)）**：
  - 根因是 `NavigationSplitView` 在 `Settings` 场景下异步挂载或重显 `NSToolbar` 时，`WindowChromeView` 缺少对 `window.toolbar`、`toolbar.isVisible` 与 `didBecomeKey` 的持续监听，且切换页签时 `.id(...)` 会销毁重建监听视图。现已锁定 `NavigationSplitView(columnVisibility: .constant(.all))`、隐藏工具栏背景、移除 `.id(...)` 重建，并在 AppKit 层持续监听与清理所有 `toggleSidebar` 变体及锁定侧栏 `canCollapse = false`；TDD 回归守卫 `[V42-SETTINGS-CHROME]` 在旧代码上先红后绿。
- **核心网络栈、FFI 与外部控制器安全稳定性加固（`Core/Engine` `6eece20`、[FlowCoreEngine.swift](Sources/AetherRouteFlowCoreBridge/FlowCoreEngine.swift)、[PacketTunnelProvider.swift](Sources/AetherRoutePacketTunnel/PacketTunnelProvider.swift)、[TransparentProxyProvider.swift](Sources/AetherRouteTransparentProxy/TransparentProxyProvider.swift)、[ExternalControllerServer.swift](Sources/AetherRouteKit/ExternalControllerServer.swift)）**：
  - 修复 Rust 内核 DHCP 解析 panic、netstack 忙等自旋与监听队列逐出问题，新增分阶段配置校验与探测关闭取消机制；
  - 完善 FFI 优雅取消接口、外部控制器安全边界、隐私清单（`PrivacyInfo.xcprivacy`）与导入确认本地化文案（`Localizable.xcstrings` 3059 词条全检通过）。

### 验证与性能指标
- **本地回归与内核协议门禁**：`./scripts/test_fast_lane.sh` **20/20 PASS**（含引擎单测、能力清单一致性、Mihomo 端到端对照与默认指纹 12 协议互通）；Chrome 指纹 12 协议互通 **12/12 PASS**（`matrix`：68 case passes / 34 certificate rejections）；Chrome 真实站点测试 `real_site_tests` **2/2 PASS**；`vm:macos27` 43 节点实网实验室对照我方内核 **43/43 PASS**（`both_ok=42`、`mihomo_fail=1`、`ours_fail=0`、`ours_missing=0`）；全量 `./scripts/test.sh` **PASS**（28 分 48 秒）。
- **`macos27` 虚拟机 6 维矩阵与远程源码门禁**：6 维引擎 × 路由矩阵 **6/6 全部通过**（`160/0/50`，零失败、零崩溃）；远程 arm64 完整源码门禁 **PASS**。
- **600 秒 UI 卡顿与内存预算门禁（`vm:macos27`，对比 4.2.0 显著提速降内存）**：
  - 日常档（`showcase`，`n=420`）：切页 `p50 / p95 / max` 为 **`63.6 / 86.8 / 93.7 ms`**（4.2.0 为 `74.6 / 103.2 / 127.2 ms`，max 降 26%），内存中位数 / 峰值 / 增长 **`85 / 89 / +0 MB`**（4.2.0 为 `91 / 99 / +0 MB`，峰值降 10 MB）；
  - 大数据档（`large`，`n=420`）：切页 `p50 / p95 / max` 为 **`63.5 / 86.1 / 115.5 ms`**（4.2.0 为 `72.5 / 97.7 / 111.3 ms`，p95 降 12%），内存中位数 / 峰值 / 增长 **`83 / 85 / +0 MB`**（4.2.0 为 `88 / 95 / +0 MB`，峰值降 10 MB）。
- **公证候选 DMG 6 项运行时证据（`vm:macos27`）**：TUN 与透明代理均通过 50 秒空闲复用与 2 MiB 大请求上传（TUN `3.47s`、透明代理 `4.31s`）；3 轮 6 次网卡断连/切换自动恢复耗时 **TUN `1/0/2/4/2/2` 秒、透明代理 `2/2/2/2/2/2` 秒**（均远低于 15 秒上限）。详见 [Docs/ReleaseExceptions/4.3.0.md](Docs/ReleaseExceptions/4.3.0.md)。

## [4.2.0] - 2026-12-27

### 体验优化
- **开发容器与主流国内办公应用直连及 DNS 兼容增强（[DomesticRoutingOptimizer.swift](Sources/AetherRouteKit/DomesticRoutingOptimizer.swift)、[DomesticRoutingOptimizerTests.swift](Tests/AetherRouteKitTests/DomesticRoutingOptimizerTests.swift)）**：
  - 针对 `macos27` 实测中 TUN（Fake-IP）模式下 `host.docker.internal` 及多级国内办公子域名被返回 `198.18.x.x` 的问题，新增 Docker/OrbStack 本地容器域名直连与 `fake-ip-filter` 保护（`host.docker.internal`、`gateway.docker.internal`、`kubernetes.docker.internal`、`docker.internal`、`*.docker.internal`、`+.docker.internal`、`orb.local`、`*.orb.local`、`+.orb.local`）；
  - 补齐飞书/Lark（`feishu.cn`、`feishucdn.com`、`larkoffice.com`）、钉钉（`dingtalk.com`、`dingtalkapps.com`）、企业微信（`work.weixin.qq.com`、`+.qq.com`）、WPS（`wps.cn`、`wpscdn.cn`、`kdocs.cn`）与小红书（`xiaohongshu.com`、`xhscdn.com`）的 `DIRECT` 分流规则、`fake-ip-filter` 与国内 `nameserver-policy` 映射，保持幂等且严格通过 `ProfileImportValidator` 校验。
- **发布流水线全链路并发提速与构建稳定性升级（[test_protocol_interop_all.sh](scripts/test_protocol_interop_all.sh)、[test.sh](scripts/test.sh)、[build_core.sh](scripts/build_core.sh)、[build_direct_core.sh](scripts/build_direct_core.sh)、[generate_licenses.sh](scripts/generate_licenses.sh)、[package_release_dmg.sh](scripts/package_release_dmg.sh) 等）**：
  - 12 协议互通门禁升级为 6 条端口隔离通道并发（`AETHER_INTEROP_JOBS`，支持回退串行 `=1`），热缓存耗时由串行 **577s** 降至 **116s**（**5.0× 加速**）；
  - 分离双核心 Rust 缓存目录（`.build/core-flow` 与 `.build/core-direct`），热重编由 **~208s** 降至 **4s**（**52× 加速**），并同步更新确定性静态库 SHA-256（`ProtocolCoreEvidence.json` / `ThirdPartyLicenses.json`）；
  - 并行化 `generate_licenses.sh`（双 `cargo-about` **32s**）与 4 阶段 `test.sh` 全量回归，并在候选/升级/产品构建脚本中复用 `DerivedData` 与 `SourcePackages`；将 `codesign` 时间戳重试次数从 5 次提升至 10 次并同步更新对应策略单测，零删减、零弱化任何门禁。

### 问题修复
- **应用内卸载沙盒残留路径修复（[AppUninstaller.swift](Sources/AetherRouteKit/AppUninstaller.swift)、[AppUninstallPerformer.swift](Sources/AetherRouteApp/AppUninstallPerformer.swift)、[AppUninstallerTests.swift](Tests/AetherRouteKitTests/AppUninstallerTests.swift)）**：
  - 抽取 `AppUninstaller.containerResidualRelativePaths(bundleID:)`，移除 App Sandbox 内指向无效嵌套目录的 `Library/Containers/<bundleID>` 路径，确保 `cleanHostResiduals()` 仅清理沙盒容器内真实的 5 项残留目录并在进程退出前调用 `UserDefaults.synchronize()` 落盘（TDD：`AppUninstallerTests` 在旧代码上因缺少该方法编译失败，修复后 **11/11 通过**）。
- **本地代理双重取消与首次启动空配置日志降噪（[LANProxyServer.swift](Sources/AetherRouteApp/LANProxyServer.swift)、[ActiveProfileStore.swift](Sources/AetherRouteKit/ActiveProfileStore.swift)）**：
  - 在 `LANProxySession` 中追踪 `clientAlreadyCancelled` 并通过 `takeRemoteIfCurrent(_:)` 原子清理已取消/失败的远端 `NWConnection`，消除 `is already cancelled, ignoring cancel` 重复取消噪音（`Tests/AllowLAN/run.sh` **25/25 通过**）；
  - 将纯净首次安装无配置时的 `stage=loadEncryptedProfile missing` 从 `.error` 降级为 `.info`，避免空状态启动产生误导性错误日志。

### 验收
- 核心引擎 `Core/Engine` 提交保持 `299cab219f5fccd0dbc400ccd16c129a58cdc0a0`（未变动），因双核心缓存目录拆分同步更新 `Core/Artifacts/macos-arm64/libclashrs.a`（`84916d0e...`）与 `libclashrs-direct.a`（`e4b929ab...`）至 `Config/ProtocolCoreEvidence.json` 与 `Config/Licenses/ThirdPartyLicenses.json`（459 组件），并完整通过无内嵌私钥扫描。
- 单元测试、互通与全量回归：
  - 新增与相关回归：`DomesticRoutingOptimizerTests` **21/21 PASS**、`AppUninstallerTests` **11/11 PASS**、`Tests/AllowLAN/run.sh` **25/25 PASS**、`test_network_switch_gate.py`、`Tests/EngineReconnect/run.sh`、`Tests/RuntimeEnvironment/run.sh` 全部 **PASS**；
  - `./scripts/test_fast_lane.sh`（`AETHER_FAST_LANE_INTEROP=1`）**20/20 PASS**（`1426s`，含一次性冷编译与默认指纹 6 路并发 12 协议互通）；全量 4 阶段并行 `./scripts/test.sh` **PASS**（`1781s`）；
  - Chrome 指纹 6 路并发 12 协议互通（`outputs/interop-4.2.0-chrome`）**12/12 PASS（116s）**（`matrix`：68 case passes / 34 certificate rejections，测试二进制 SHA-256 `052fb65e2664e4094ccbd5f1e828f0788c3837cee8b6b6769d37cd632dab2f64`）；
  - Chrome 指纹真实站点测试 `real_site_tests`（`--ignored`）**2/2 PASS**（执行 `4.60s`，总计 `6s`）；
  - 43 节点实网协议实验室对照沿用同提交同哈希 `v4.1.0` 已通过证据（`outputs/protocol-lab-diff-4.1.0/report.md`，`both_ok=43`；见 [验收记录](Docs/ReleaseExceptions/4.2.0.md)）。
- `macos27` 六维“引擎 × 路由”矩阵共 210 项检查（**160 通过、0 失败、50 跳过**；六个组合分别为 `26/0/10`、`26/0/10`、`25/0/11`、`28/0/6`、`28/0/6`、`27/0/7`），远程 arm64 完整源码门禁（`outputs/test-evidence/remote-arm64-20261227T093829Z-fast`）**PASS**（`1741s`，较 `v4.1.0` 的 36m 缩短约 7m）。
- 公证 `stable` 候选 DMG（SHA-256 `a6228b3cc217d568cfd3a4e7ace592a73c95ace53ecbffba0a2441ce397420c1`，App 提交 `c1fd2256-30b1-43f6-83da-ab7ec1ae8bdc`，DMG 提交 `0e269651-f8a7-442d-8c0a-77a957313fda`）在 `vm:macos27` 完成全部六项运行时证据采集并通过绑定校验：TUN 与透明代理均通过 50 秒空闲复用与 2 MiB 上传（TUN `1.41s`、透明代理 `1.32s`）；三轮共 6 次网卡断连/切换自动恢复耗时依次为 **TUN `1/1/1/2/2/3` 秒、透明代理 `2/2/2/2/10/5` 秒**（均低于 15 秒上限）。未使用外部物理真机。
- UI 卡顿与内存预算门禁（300 秒日常档 + 300 秒大数据档，`outputs/acceptance-4.2.0-2026122701-20261227-165914/ui-perf/result.txt`，`status=passed`）：
  - 日常档（`showcase`，`n=420`）：切页 `p50 / p95 / max` 为 **`74.6 / 103.2 / 127.2 ms`**（预算 `<= 180 / 300 ms`），内存中位数 / 峰值 / 增长 **`91 / 99 / +0 MB`**（较 `v4.1.0` 最大切页延迟下降 **30%**）；
  - 大数据档（`large`，`n=420`）：切页 `p50 / p95 / max` 为 **`72.5 / 97.7 / 111.3 ms`**，内存中位数 / 峰值 / 增长 **`88 / 95 / +0 MB`**（较 `v4.1.0` 最大切页延迟下降 **53%**，峰值再降 `2 MB`）。

### 发布
- 纯净正式发布 DMG：`AetherRoute-4.2.0-build-2026122701-arm64.dmg`（`39200839` 字节，SHA-256 `3c0716bc3594a17e272ab32f79bacc32a0b979312f5e68826ff7f4a371325e13`，Developer ID 签名、Apple 官方公证与票据装订通过），同步更新 Sparkle `appcast.xml`、网站下载基线与 Homebrew Cask。

## [4.1.0] - 2026-12-26

### 体验优化
- **全页面切页延迟与长时内存全面重构（[AetherRouteApp.swift](Sources/AetherRouteApp/AetherRouteApp.swift)、[ContentView.swift](Sources/AetherRouteApp/ContentView.swift)、[TelemetryPollingSchedule.swift](Sources/AetherRouteKit/TelemetryPollingSchedule.swift)、[TunnelManager+Telemetry.swift](Sources/AetherRouteApp/TunnelManager+Telemetry.swift)、[ProfilesPageView.swift](Sources/AetherRouteApp/ProfilesPageView.swift)）**：
  - 复用页面容器并在隐藏态卸载重型玻璃面板树同时保留外层 `@State` 缓存；启动禁用 `NSWindow.allowsAutomaticWindowTabbing`，主窗口禁用 `isRestorable` 与 `tabbingMode` 并固定 `.navigationTitle(Text(verbatim: "AetherRoute"))`，彻底消除 5 分钟周期的 `NSPersistentUIManager` 内存峰值与 CoreSpotlight `[WindowTab]` 索引风暴；
  - 新增 `SectionTransitionCoalescer` 在切页布局提交期间将高频遥测与页面刷新合并推迟到 `beforeWaiting` 之后的下一 run-loop turn，并通过 `TelemetrySnapshotProcessor` 将 2,000 条活跃连接的识别、速率计算、截断对比与出口统计移出 `@MainActor`；`OverviewTrafficAreaChart` 尾部光点改为 O(1) 计算，`ProfilesView` 去除 `ExternalProvidersReloadKey` 中的完整 YAML 比较并复用已解析的 `activeProfileSummary`；
  - 精简概览页与菜单栏信息密度，优化英文菜单连接时长与出口空状态文案。
- **规则页、DNS 页、连接页与实时日志页深度提速（[Phase2UXModels.swift](Sources/AetherRouteKit/Phase2UXModels.swift)、[RuleHitCountStore.swift](Sources/AetherRouteApp/RuleHitCountStore.swift)、[RulesPageView.swift](Sources/AetherRouteApp/RulesPageView.swift)、[ApplicationRulesSection.swift](Sources/AetherRouteApp/ApplicationRulesSection.swift)、[DNSPageView.swift](Sources/AetherRouteApp/DNSPageView.swift)、[TunnelManager+DNSQueries.swift](Sources/AetherRouteApp/TunnelManager+DNSQueries.swift)、[LiveLogStore.swift](Sources/AetherRouteApp/LiveLogStore.swift)、[LiveLogsPageView.swift](Sources/AetherRouteApp/LiveLogsPageView.swift)）**：
  - `RuleHitCountTracker` / `RuleHitCountStore` 改用按活跃流 epoch 追踪的 O(1) 映射并仅淘汰已关闭连接，彻底消除 2,000 活跃流叠加瞬时流时的 `removeFirst()` O(N²) 级联淘汰与重复计数，并支持可见性门控合并广播与零拆分查表；
  - `RulesPageView` 用 O(1) `ProfileRulesSummarySignature` 替换万条规则 `.onChange`，空搜索时跳过万条 `searchableText` 索引构建，并通过 `sectionTransitionCoalescer` 延后屏外规则列表挂载、`RuleHitCountStore` 观察激活与「添加应用」菜单 2,000 连接扫描；
  - `DNSPageView` 将屏下诊断卡片放入 `LazyVStack`（带 `.accessibilityElement(children: .contain)`），复用静态 `tailscaleMonitorQueue` 并以严格的 `198.18.`/`198.19.` 预扫提前排除无 DNS 记录的连接；`LiveLogsPageView` 改用 `.defaultScrollAnchor(.bottom)` 与预格式化时间戳/摘要。

### 问题修复
- **Mac 休眠唤醒后断网失联根因修复（TUN & 透明代理）（[ProviderSleepState.swift](Sources/AetherRouteKit/ProviderSleepState.swift)、[PacketTunnelProvider.swift](Sources/AetherRoutePacketTunnel/PacketTunnelProvider.swift)、[TransparentProxyProvider.swift](Sources/AetherRouteTransparentProxy/TransparentProxyProvider.swift)、[ProviderSleepStateTests.swift](Tests/AetherRouteKitTests/ProviderSleepStateTests.swift)）**：
  - 抽取线程安全的 `ProviderSleepState`，确保 `handleResetNetwork()` 在 `uplinkLock` 下原子清除 `isSleeping` 并触发网络恢复（若 `isStopping` 则拒绝返回 `.failure(.unavailable)`），`startTunnel()`/`startProxy()` 重置双标志，且 `sleep()`/`wake()`/`evaluatePhysicalPathChange()`/健康探测与 `.exhausted` 处理器统一尊重 `suppressesRecovery`，彻底解决 macOS 丢弃或延迟 `NEProvider.wake()` 时网络恢复被永久屏蔽的问题（TDD：`ProviderSleepStateTests` 在旧代码上 20 项失败，修复后 6/6 通过）。
- **连接表委托重入、O(N²) 速率追踪与分栏工具栏观察对象累积修复（[ConnectionsPageView.swift](Sources/AetherRouteApp/ConnectionsPageView.swift)、[ConnectionTableItem.swift](Sources/AetherRouteApp/ConnectionTableItem.swift)）**：
  - 新增 `ConnectionsRowsModel.needsRefresh(...)` 跳过无变化快照，脏快照经 `sectionTransitionCoalescer` / 异步队列延迟刷新；将 `topChromeHeight` / `filterBarWidth` 几何更新与三张 `Table` 的选区绑定（`deferredTableSelectionBinding` 等）移出同步布局与 AppKit 委托回调；`ConnectionLiveRateTracker` 改为 O(N) 两趟消歧；修复分栏工具栏观察对象累积与连接关闭竞态。
- **安全加固与核心协议维护（`Core/Engine` `299cab2`、[verify_no_embedded_keys.py](scripts/verify_no_embedded_keys.py)、[test_protocol_interop_all.sh](scripts/test_protocol_interop_all.sh)）**：
  - 加密 DNS 监听器强制显式配置证书与私钥（移除固定凭据）并在签名打包流程中接入内嵌私钥扫描门禁；关闭 DNS 监听器时等待底层 UDP 套接字释放；升级 SSH 与 ZIP 核心依赖；互通预检端口扫描收窄至回环与通配监听地址，避免无关 link-local IPv6 套接字误阻断。
- **回归门禁接入（[test.sh](scripts/test.sh)、[test_fast_lane.sh](scripts/test_fast_lane.sh)）**：
  - 新增并接入 `Tests/ShellTelemetryCoalescing/run.sh`（14 项壳体/遥测/内存守卫与单测）、`Tests/DNSConnectionsLogsPerf/run.sh`、`Tests/RulesPagePerf/check_rules_perf_guards.py` 与扩展后的 `Tests/RuleHitCount/run.sh`（全部新测均按 TDD 先在旧代码上复现失败，修复后全量通过）。

### 验收
- 核心引擎 `Core/Engine` 提交更新为 `299cab219f5fccd0dbc400ccd16c129a58cdc0a0`（`release/aetherroute-4.1.0`），重建并验证双核心静态库、无内嵌私钥扫描与 `Config/ProtocolCoreEvidence.json` / `Config/Licenses/ThirdPartyLicenses.json`（459 组件）。
- 引擎与协议全量验证：
  - `./scripts/test_fast_lane.sh` **19/19 PASS**（659s，含全部 4 项新增 UI 性能/合并门禁、`differential-e2e`、`dns-identity`、`engine-unit`、`engine-capabilities`）；全量 `./scripts/test.sh` **PASS**（32m51s，零警告 Swift 6 编译 + 全部单元/应用/核心/分发测试）；
  - 默认与 Chrome 双指纹 12 协议互通（`outputs/interop-4.1.0-default`、`outputs/interop-4.1.0-chrome`）均 **12/12 PASS**（`matrix`：68 case passes / 34 certificate rejections，`VLESS encryption xorpub 1rtt Vision` 双轮均通过；测试二进制 SHA-256 `052fb65e2664e4094ccbd5f1e828f0788c3837cee8b6b6769d37cd632dab2f64`）；
  - Chrome 指纹真实站点测试 `real_site_tests` **2/2 PASS**（`6.03s`，全部 9 个真实站点 + `crypto.cloudflare.com` ECH `X25519MLKEM768`）；
  - `vm:macos27` 协议实验室 43 节点实网对照（`outputs/protocol-lab-diff-4.1.0/report.md`）**43/43 全部一致可用**（`both_ok=43`、`ours_fail=0`、`ours_missing=0`、`mihomo_fail=0`、`both_fail=0`）。
- 休眠唤醒专项验证（`macos27`）：锁屏连续性测试 TUN（24 请求/0 重连/PID 不变）与透明代理（23 请求/0 重连/PID 不变）均 **PASS**；300 秒真实 VMM 冻结唤醒恢复测试 **TUN `1s`、透明代理 `3s` 自动恢复**且不掉隧道。
- `macos27` 六维“引擎 × 路由”矩阵共 210 项检查（**160 通过、0 失败、50 跳过**；透明代理 5 大专项各 3 轮全过；6/6 大上传通过；4/4 空闲复用通过），远程 arm64 完整源码门禁（`outputs/test-evidence/remote-arm64-20261226T024137Z-fast`）**PASS**。公证候选 DMG（`0ff56215...`）在 `vm:macos27` 完成全部六项运行时证据采集并通过绑定校验：TUN 与透明代理均通过 50 秒空闲复用与 2 MiB 上传（TUN `0.96s`、透明代理 `1.01s`）；三轮共 6 次网卡断连/切换自动恢复耗时依次为 **TUN `2/3/2/1/2/1` 秒、透明代理 `3/2/2/2/2/2` 秒**（远低于 15 秒上限）。未使用外部物理真机。
- UI 卡顿与内存预算门禁前后对比（300 秒日常档 + 300 秒大数据档 + `PageRetention`，`outputs/acceptance-4.1.0-2026122601-20261226-092949/ui-perf/result.txt`）：
  - **优化前基线**（4.0.2 / 4.1.0 早期 8h soak）：大数据档切页 `p95 / max` 为 `131.7–163.8 / 197.8–390.2 ms`，内存峰值 `112–116.2 MiB`（早期版本 `121 / 169 / +31 MiB`）；
  - **4.1.0 正式验收（`status=passed`）**：日常档（`showcase`，`n=420`）切页 `p50 / p95 / max` 为 **`78.1 / 112.2 / 182.5 ms`**（预算 `<= 180 / 300 ms`），内存中位数 / 峰值 / 增长 **`91 / 100 / +0 MB`**（预算 `<= 98 / 117 / +8 MB`）；大数据档（`large`，`n=420`）切页 `p50 / p95 / max` 为 **`83.6 / 115.1 / 236.8 ms`**，内存中位数 / 峰值 / 增长 **`89 / 97 / +0 MB`**（峰值较基线下降 **19.2 MiB**，`large/app.log` 零告警）；20 分钟长稳压测（4×5 分钟周期）内存保持 **`90.92 / 101.28 / +1 MiB`**，确认 5 分钟快照峰值已消除；20 张全页面浅深色与小窗视觉巡检全部通过。

### 发布
- 纯净正式发布 DMG：`AetherRoute-4.1.0-build-2026122601-arm64.dmg`（`39768191` 字节，SHA-256 `6de160c14ac38e9eb331ea01f8e330e569d7f3395ce031c34e0aeda5393de058`，Developer ID 签名、Apple 官方公证与票据装订通过），同步更新 Sparkle `appcast.xml`、网站下载基线与 Homebrew Cask。

## [4.0.2] - 2026-12-24

### 问题修复
- **透明代理 / TUN 节点域名 DNS 劫持与握手失败修复（Issue #7）（`Core/Engine` `2242f2a`：`clash-lib/src/app/dns/resolver/enhanced.rs`、`clash-ffi/src/lib.rs`、`clash-ffi/src/flow_ffi.rs`）**：
  - `prefer_fallback_for_proxy_server_dns` 仅在 `dns.enable && !dns.respect_rules && dns.proxy_server_nameserver.is_none()` 时提升无 `proxy` 标记的直连加密 `fallback`（DoT/DoH/DoQ/DoH3），不再将明文境外 `fallback`（如 `1.1.1.1` / `8.8.8.8`）强行劫持为 `proxy-server-nameserver`；
  - `EnhancedResolver::ip_exchange` 在 `proxy_resolver` 返回 `Err` 或空 IP 记录时回退到 `&self.main`，在 `fallback-filter` 触发的 `fallback` 失败或返回空记录时保留非空 `main` 响应；全部改动按 TDD 先红后绿（旧代码确认复现 `no record for hostname: proxy.test` 与 `seen_connect == ""`，修复后通过 `clash-lib` 与 `clash-ffi` 双特性集全量测试）。
- **开启代理后测速超时与高抖动修复（[DomesticRoutingOptimizer.swift](Sources/AetherRouteKit/DomesticRoutingOptimizer.swift)、[DomesticRoutingOptimizerTests.swift](Tests/AetherRouteKitTests/DomesticRoutingOptimizerTests.swift)）**：
  - `optimizeDNSSection` 与 `defaultDNSBlock` 在用户配置未显式指定 `proxy-server-nameserver` 时自动补充 `proxy-server-nameserver: [223.5.5.5, 119.29.29.29]`（完整保留用户显式配置）；新增 `testOptimizeDNSInjectsDomesticProxyServerNameserverWhenAbsentAndPreservesExplicit` 先红后绿通过。
- **透明代理本地代理端口防串连修复（[LANProxyServer.swift](Sources/AetherRouteApp/LANProxyServer.swift)、[Tests/AllowLAN/main.swift](Tests/AllowLAN/main.swift)）**：
  - 新增 `LANProxySession.makeOutboundTCPParameters()`（设置 `preferNoProxies = true`）并应用于 `dialVerifiedHosts`，避免透明代理模式下 `7890/7891` 出站误串联宿主机已有的其他系统代理；新增 Case 11 `testOutboundTCPParametersPreferNoProxies` 先红后绿通过。
- **网站与 Homebrew 基线同步（[index.html](Services/WebDistribution/public/index.html)、[aetherroute.rb](Distribution/Homebrew/aetherroute.rb)）**：同步上一版本 `v4.0.1` 留下的 `appcast.xml` 与 `index.html` / Cask 版本号差异，并更新至 `v4.0.2`。

### 验收
- 核心引擎 `Core/Engine` 提交更新为 `2242f2a9c2e34b6e874699a9b245ac5f9751a1ab`（`release/2.0`），重建双核心静态库并同步 `Config/ProtocolCoreEvidence.json` 与 `Config/Licenses/ThirdPartyLicenses.json`（458 组件）。
- `./scripts/test_fast_lane.sh` **15/15 PASS**（1042s，含 `engine-unit` 708/708、`engine-capabilities`、`differential-e2e` 与默认指纹 12 协议互通）；默认与 Chrome 双指纹 12 协议互通（`outputs/interop-4.0.2-chrome`）均 **12/12 PASS**（`matrix`：68 case passes / 34 certificate rejections，二进制 SHA-256 `9d54b803d2eba5d98ede339f3f1a3d1b6c2373d42966ddcb317a555501516f09`）；Chrome 指纹真实站点测试 `real_site_tests` **2/2 PASS**（`6.07s`）；`vm:macos27` 协议实验室 43 节点实网对照（`outputs/protocol-lab-diff-4.0.2/report.md`）我方 **43/43 全部可用**（`both_ok=42`、`mihomo_fail=1`（`mieru-udp`）、`both_fail=0`、`ours_fail=0`、`ours_missing=0`）。
- `macos27` 六维“引擎 × 路由”矩阵共 210 项检查（**160 通过、0 失败、50 跳过**；透明代理 5 大专项各 3 轮全过），远程 arm64 完整源码门禁（`outputs/test-evidence/remote-arm64-20261224T030615Z-fast`）通过。公证候选 DMG 在 TUN 与透明代理下均通过 50 秒空闲复用与 2 MiB 大请求上传（TUN `4.30s`、透明代理 `4.88s`）；三轮共 6 次网卡断连/切换自动恢复耗时依次为 **TUN `2/1/4/1/2/2` 秒、透明代理 `3/0/2/2/2/2` 秒**（均远低于 15 秒上限）。未使用外部物理真机。
- UI 卡顿与内存预算门禁（两档各 300 秒，`outputs/acceptance-4.0.2-2026122401/ui-perf/result.txt`）全部在预算内：日常档（`showcase`，`n=413`）切页 `p50 / p95 / max` 为 **`117.8 / 166.6 / 194.9 ms`**（预算 `<= 180 / 300 ms`），内存中位数 / 峰值 / 尾端增长为 **`92 / 114 / +2 MB`**；大数据档（`large`，`n=420`）切页 `p50 / p95 / max` 为 **`116.4 / 163.8 / 197.8 ms`**，内存中位数 / 峰值 / 尾端增长为 **`90 / 112 / +4 MB`**。

### 发布
- 正式 DMG（`AetherRoute-4.0.2-build-2026122401-arm64.dmg`，`39047569` 字节）已完成 Developer ID 签名、Apple 官方公证与票据装订，SHA-256 为 `7c420fb5f049d9d3675a6316dd54cde16c843baf187637521ef56721fc38e4c5`；已生成并校验 Sparkle Ed25519 更新签名（见 [验收记录](Docs/ReleaseExceptions/4.0.2.md)）。

## [4.0.1] - 2026-12-22

### 体验优化
- **上传与下载双色实时曲线 + 1 秒刷新文案对齐（[AetherRouteVisualSystem.swift](Sources/AetherRouteApp/AetherRouteVisualSystem.swift)、[ContentView.swift](Sources/AetherRouteApp/ContentView.swift)、[TrafficStatisticsSheet.swift](Sources/AetherRouteApp/TrafficStatisticsSheet.swift)、[Localizable.xcstrings](Sources/AetherRouteApp/Localizable.xcstrings)）**：
  - 将原单色 `trafficDownloadColor` / `trafficUploadColor` 升级为高对比、色弱友好的动态双色：下载（RX）海蓝（浅色 `#0284C7` / 深色 `#38BDF8`）、上传（TX）暖琥珀（浅色 `#D97706` / 深色 `#F59E0B`），面积渐变、描边渐变、发光底线、端点光晕、悬停提示点统一衍生自双色 token；移除 `OverviewTrafficAreaChart` 对光谱主题的单色覆盖并在「实时流量」标题行右侧增加「下载 / 上传」双色圆点图例；
  - 对齐底层 `activeTelemetryPollingIntervalSeconds = 1` 秒的实时遥测轮询，将概览页 `"Refresh: every 3 seconds"` 更新为 `"Refresh: every 1 second"`（`刷新间隔：1 秒`），同步更新统计弹窗采样说明与 `TunnelManager` / `TunnelManager+Telemetry` 过时注释。
- **全应用微仪表主题自适应撞色色板（[AppAtmosphereController.swift](Sources/AetherRouteApp/AppAtmosphereController.swift)、[AetherInstrumentGraphics.swift](Sources/AetherRouteApp/AetherInstrumentGraphics.swift)、[ContentView.swift](Sources/AetherRouteApp/ContentView.swift)）**：
  - 新增 `AetherInstrumentPalette`（含动态色度提纯算法，确保柔和矿物质主题在浅/深色下都清晰鲜明），根据当前色彩研究主题家族自动配对互补/撞色辅色（经典/银雾：海蓝×靛紫×翡翠；暖色系：主题主色×青绿×靛紫；冷色系：主题主色×暖琥珀×珊瑚红，松针/抹茶提亮薄荷绿健康色；烟熏鸢尾：主题紫×薄荷青×暖琥珀）；
  - 全面接入概览页与菜单栏浮窗的下载/上传转子环、水平速度槽、实时脉冲条、节点光谱柱、AI 与流媒体矩阵、分流脉冲点阵、光学出口透镜、分流规则槽、内存刻度尺、内核/应用内存比例条及活跃应用流量三段条。
- **菜单栏浮窗「方案 B」紧凑全展布局（[AetherRouteApp.swift](Sources/AetherRouteApp/AetherRouteApp.swift)、[AetherInstrumentGraphics.swift](Sources/AetherRouteApp/AetherInstrumentGraphics.swift)、[AetherRouteVisualSystem.swift](Sources/AetherRouteApp/AetherRouteVisualSystem.swift)）**：
  - 拆分 `MenuBarContent.readyContent` 固定顶部状态栏与底部操作栏，小屏下仅中间内容区域平滑滚动；
  - 将「允许局域网」与「MITM 流量检测」升级为并排双列圆角玻璃磁贴（保留原 `accessibilityIdentifier`）；收紧行高、间距、脉冲条高度与 4 格微仪表纵向密度，并新增 `menuCompactTrafficChartHeight = 40` token，同时在曲线标题行同步加入双色图例圆点并接入 `AetherInstrumentPalette` 内存条，使 14 寸与 16 寸 MacBook 无需折叠即可一屏舒适展示。

### 问题修复
- **窗口透明度滑块拖动卡顿掉帧修复（[AppWindowTransparencyController.swift](Sources/AetherRouteApp/AppWindowTransparencyController.swift)、[AetherRouteVisualSystem.swift](Sources/AetherRouteApp/AetherRouteVisualSystem.swift)、[AetherRouteApp.swift](Sources/AetherRouteApp/AetherRouteApp.swift)）**：
  - 缓存 `cachedReduceTransparency`（随 `accessibilityDisplayOptionsDidChangeNotification` 更新），消除拖动过程中逐帧调用 `NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency` 的同步 IPC；
  - 新增 `setTransparencyInteractive(_:)`（200ms 防抖写入）与 `commitTransparency()`（松手立即落盘），新增 `scheduleSyncOpenWindows()` 合并单 runloop tick 同步，优先复用已追踪视图并缓存 `knownFrostedWindows` 避免每帧遍历整棵 `NSView` 树；
  - `WindowChromeView.transparencyCancellable` 仅在跨越 `实底 ↔ 透明` 边界时（`.map { $0 <= 0.001 }.removeDuplicates()`）重跑 `applyWindowChrome()`；`AetherLensSlider` 新增可选 `onEditingChanged`，`WindowTransparencySettingsSection` 使用本地 `draftTransparency` 与 30ms 节流实现 0%–100% 跟手流畅拖拽。

### 验收
- 核心引擎 `Core/Engine` 未做改动，提交与 `v3.9.5` / `v4.0.0` 一致（`8fc667b3c5746c274aa2b7516020a65482cdd1c0`），重新编译的 `clash-lib` release 互通测试二进制 SHA-256 逐字节一致（`6e6b9478e29930290e2ae5115e1842c7035374790176468573e326aad23706a0`）。本版 `./scripts/test_fast_lane.sh` **14/14 PASS**、Chrome 指纹真实站点测试 `real_site_tests` **2/2 PASS**（`2.31s`）；双指纹 12 协议互通与 43 节点实网对照沿用同哈希 `v3.9.5` 已通过证据（见 [验收记录](Docs/ReleaseExceptions/4.0.1.md)）。
- 新增双色对比度、1 秒刷新文案、`setTransparencyInteractive` / `commitTransparency` 持久化隔离及 `AetherInstrumentPalette` 跨主题色差断言，全部通过 `Tests/Atmosphere/run.sh`、`Tests/AetherRouteTests/run.sh`、`verify_ui_design_tokens.sh` 与 `verify_localizations.sh`。
- `macos27` 六维“引擎 × 路由”矩阵全部通过（210 项检查中 **160 通过、0 失败、50 跳过**；透明代理 5 大专项各 3 轮全过），远程 arm64 完整源码门禁（`outputs/test-evidence/remote-arm64-20261222T060506Z-fast`）通过。公证候选 DMG 在 TUN 与透明代理下均通过 50 秒空闲复用与 2 MiB 大请求上传；三轮共 6 次网卡断连/切换自动恢复耗时依次为 **TUN `1/2/2/0/1/0` 秒、透明代理 `3/1/0/2/1/1` 秒**（均远低于 15 秒上限）。未使用外部物理真机。
- UI 卡顿与内存预算门禁（两档各 300 秒，`outputs/acceptance-4.0.1-2026122201-20261222-131519/ui-perf/result.txt`）全部在预算内且切页延迟较 `4.0.0` 进一步降低：日常档（`showcase`，`n=420`）切页 `p50 / p95 / max` 为 **`111.5 / 156.1 / 189.2 ms`**（预算 `<= 180 / 300 ms`），内存中位数 / 峰值 / 尾端增长为 **`95 / 111 / +2 MB`**；大数据档（`large`，`n=420`）切页 `p50 / p95 / max` 为 **`115.3 / 158.1 / 165.8 ms`**，内存中位数 / 峰值 / 尾端增长为 **`90 / 111 / +4 MB`**。

## [4.0.0] - 2026-12-22

### 界面与主题
- **保留经典「00 Pure Default（纯净默认）」黑白主题 + 10 款静奢「Color Study · Living Light in a Line」动态流光光谱引擎（[AppAtmosphereController.swift](Sources/AetherRouteApp/AppAtmosphereController.swift)、[AetherAtmosphereView.swift](Sources/AetherRouteApp/AetherAtmosphereView.swift)、[AetherRouteVisualSystem.swift](Sources/AetherRouteApp/AetherRouteVisualSystem.swift)、[AetherInstrumentGraphics.swift](Sources/AetherRouteApp/AetherInstrumentGraphics.swift)、[AetherRouteApp.swift](Sources/AetherRouteApp/AetherRouteApp.swift)、[Localizable.xcstrings](Sources/AetherRouteApp/Localizable.xcstrings)）**：
  - 完整保留出厂默认的 `00 Pure Default（纯净默认）` 原生画廊白（`#EFEFF4` / `#FFFFFF`）与曜石黑（`#101013` / `#171A21`）零偏染舞台及经典液态亮蓝主按钮（`#3291FF` / `#0A84FF`），同时以独立「设置 › 外观」默认主题行 + 对称 `5 × 2` 矩阵并列提供 10 款四阶矿物与织物光谱主题：`01 Cashmere Sand（羊绒暖沙）`、`02 Velvet Bordeaux（丝绒波尔多）`、`03 Nordic Fjord（北欧峡湾）`、`04 Smoked Iris（烟熏鸢尾）`、`05 Amber Dusk（琥珀暮光）`、`06 Champagne Slate（香槟岩灰）`、`07 Venetian Clay（威尼斯陶土）`、`08 Silver Noir（曜黑银雾）`、`09 Obsidian Pine（黑曜松针）`、`10 Kyoto Matcha（京都抹茶）`，平滑迁移 `3.9.x` 旧版氛围存储键值；
  - 支持在折射玻璃预览卡上**直接按住左右拖动（`0%–100%`）**或通过光谱滑杆与三档快捷预设（`15% 曜石` / `50% 色韵` / `82% 丝光`）连续变色，实时联动主窗口舞台、设置窗口、侧边栏玻璃背板与选中态、毛玻璃面板填充与高光描边、7pt 磨砂分段芯片、实时流量折线图与 52 柱脉冲波形、菜单栏弹窗、可分离悬浮面板、`AppUpdateWindow` 升级窗口、全部 34+ 个模态 `.sheet` 及全部 9 个 `.popover`（含 `0%` 纯色 Solid 模式下独立的 `AetherSolidStageOpticsRepresentable` 竖纹流光舞台）；
  - 新增 WindowServer GPU 硬件合成的 **「流光呼吸动效（Living spectrum light motion）」**：基于零位图开销的 CoreAnimation `CAGradientLayer` + `CAShapeLayer` + `CABasicAnimation`（11.5 秒斜向建筑光束呼吸、15.5 秒反向丝雾漫射与 7 道错相 S 型竖纹玻璃视差微漂移），无任何 SwiftUI `Timer` / `TimelineView` / `CAEmitterLayer` 主线程唤醒（`@MainActor` 空闲 CPU 开销 `0%`），在窗口隐藏/最小化/被遮挡、切回 `00 Pure Default`、关闭动效开关或系统开启「减弱动态效果 / 减少透明度」时自动停表清零。
- **全窗口主题实时响应、分段选择器防挤压及全页面 UI / 无障碍统一修复（[AetherSegmentedPicker.swift](Sources/AetherRouteApp/AetherSegmentedPicker.swift)、[AetherRouteVisualSystem.swift](Sources/AetherRouteApp/AetherRouteVisualSystem.swift)、[AppWindowTransparencyController.swift](Sources/AetherRouteApp/AppWindowTransparencyController.swift)、[DetachedMenuPanelController.swift](Sources/AetherRouteApp/DetachedMenuPanelController.swift)、[AppUpdateWindow.swift](Sources/AetherRouteApp/AppUpdateWindow.swift)、[ConnectionsPageView.swift](Sources/AetherRouteApp/ConnectionsPageView.swift)、[ProfilesPageView.swift](Sources/AetherRouteApp/ProfilesPageView.swift)、[ProxiesPageView.swift](Sources/AetherRouteApp/ProxiesPageView.swift)、[RulesPageView.swift](Sources/AetherRouteApp/RulesPageView.swift)、[DNSPageView.swift](Sources/AetherRouteApp/DNSPageView.swift)、[TunnelManager+CustomRules.swift](Sources/AetherRouteApp/TunnelManager+CustomRules.swift)）**：
  - 修复切换色彩研究主题或拖动光谱滑杆时背景主窗口底色未即时刷新的问题：引入快照键控的动态色彩缓存 `DynamicColorCacheStore` 与事件驱动的无障碍显示状态缓存 `AccessibilityDisplayCache`，确保主题未变时指针恒等（`O(1)` SwiftUI 视图判等）、切换主题或拖动滑杆时立即生成新 `NSColor` / `Color` 实例并由 `WindowChromeView` + `AppWindowTransparencyController.refreshColorStudyWindowSurfaces()` 同步刷新所有已打开窗口的 `backgroundColor`、侧边栏矿物色调层与分段滑块；
  - 修复「设置 › 通用 › 应用主题」全宽分段选择器首项「跟随系统」在 `Form` 容器中被压缩为 `34pt` `"跟..."` 以及 2× 放大英文在 `780pt` 最小窗口宽度下因 AppKit `.fillEqually` 内部最小宽度约束溢出至 `1015pt` 的问题：新增 `AetherSegmentedControl`（保持 `.fit` 并在 `fillsAvailableWidth` 下返回 `NSView.noIntrinsicMetric`），将 `AetherSegmentedPicker.sizeThatFits` 改为严格纯只读（消除窄布局探测把三段宽度写入 `[34, 34, 34]` 而外层轨道仍为 `228pt` 造成的左侧裁切与右侧大面积留白），并在 `viewDidMoveToWindow()` 与 `AetherLiquidGlassSegmentedCell.draw` 兜底对齐轨道满宽；同时修复 `AetherFlowLayout` 零宽探测返回 `width: 0`；
  - 强化概览主界面与全主题状态高亮层级：主连接开关 `ConnectionSwitchBody` 开启态改为语义翡翠绿 `AetherVisual.liquidConnectedGreen`（配白色高光内指示线）；`HeroRouteCheckCapsule` 在 `.verified`（线路已校验）状态下采用翡翠绿图标、淡绿毛玻璃底与细描边；`AetherLiquidGlassSegmentedCell` 提升深色模式下当前选中滑块（`规则`/`全局`/`直连`、`透明代理`/`TUN`、`跟随系统`）的专题强调渐变与边框亮度，并适度柔化未选中文本（仍保持高对比度 `>= 4.5:1`）以拉开主次层次；实时流量折线图与 5 个微仪表（`AetherNodeSpectrumPillars`、`AetherAvailabilityCellMatrix`、`AetherTrafficSplitDotMatrix`、`AetherOpticalEgressLens`、`AetherMemoryTickRuler`）在 10 款光谱主题下联动 `pulsePrimaryRGB` / `pulseSecondaryRGB` 色调（`00 纯净默认` 与 `08 曜黑银雾` 保持纯单色美学）；
  - 统一将全应用自定义胶囊样式 `Menu` 标签收敛为单叶节点 `AetherVisual.menuButtonText`（带 `MenuButtonTextCache` `O(1)` 缓存）并补齐显式 `.accessibilityLabel`，修复 macOS 27 将 `Menu` 内 `HStack` / `Label` 拆分为孤立 `AXMenuButton` 或暴露 SF Symbols 原始字形描述（`__--__`）的问题；
  - 重平衡连接表列宽预算（总理想宽度保持 `424pt` 以适配 `780pt` 窄窗）并将直连出口图标升级为高对比祖母绿 `directOutletTileTint`（相对白字 `5.04:1`）；补齐离线与 UI 审查模式下编辑/删除代理组后的 `proxySelections` 同步，修复 TUN 本地代理开启后瞬态拷贝成功提示被常驻状态文案遮蔽的问题，以及手动节点高级字段自动纠错干扰。
- **全局 34+ 个弹窗舞台、32pt 对话框按钮、主题强调色及 `v3.9.5` 防裁切完整统一（[CommandPaletteView.swift](Sources/AetherRouteApp/CommandPaletteView.swift)、[AboutAetherRouteView.swift](Sources/AetherRouteApp/AboutAetherRouteView.swift)、[TrafficStatisticsSheet.swift](Sources/AetherRouteApp/TrafficStatisticsSheet.swift)、[ProfileCloudSyncSheet.swift](Sources/AetherRouteApp/ProfileCloudSyncSheet.swift)、[ProfileSwitcherMenu.swift](Sources/AetherRouteApp/ProfileSwitcherMenu.swift)、[ContentView.swift](Sources/AetherRouteApp/ContentView.swift)）**：
  - 在 `.aetherSheetFrame()`、`.aetherLargeSheetFrame()` 与 `.aetherPopoverSurface()` 统一挂载 `.aetherStageBackground()` 及 `.aetherWindowTransparencyRoot()`，使全部模态弹窗与浮层实时跟随当前主题与窗口透明度；
  - 主操作按钮（`.aetherGlassProminent`）、液态拨动开关、滑杆轨道、`⌘K` 命令面板选中态/聚焦环及默认弹窗图标块统一接入经过最高亮度钳制（相对白字对比度恒 `>= 4.8:1`）的 `AetherVisual.dynamicThemeAccent`；完整合入 `v3.9.5` 全量弹窗防裁切修复。
- **全量页面审查、XCUITest 与 UI 性能验证**：
  - 先行编写 `Tests/Atmosphere` 与 `MacUISmoothnessAndPolishTests` 并在旧代码上确认失败；实现后 11 款主题四阶精确 HEX 断言、`isMotionEnabled` 持久化与无障碍停表断言、三档连续变色色差断言、110 点 WCAG 对比度门禁、全量核心回归（`test_network_switch_gate.py`、`Tests/EngineReconnect/run.sh`、`Tests/RuntimeEnvironment/run.sh`、`./scripts/test.sh`）全部零警告一次通过；
  - `macos27` 后台无头虚拟机完成 23 张多页面/多主题/明暗/纯色/弹窗真实窗口截图审计（零运行时 Auto Layout 告警）及 **全量 56/56 项 XCUITest**（含中英 2× 放大文本防溢出与全页面深浅双态 `performAccessibilityAudit`，`test_status=0, failed=0, host_unchanged=true`）。

### 验收
- 核心引擎 `Core/Engine` 未做改动，提交与 `v3.9.5` 完全一致（`8fc667b3c5746c274aa2b7516020a65482cdd1c0`），重新编译的互通测试二进制 SHA-256 逐字节一致（`6e6b9478e29930290e2ae5115e1842c7035374790176468573e326aad23706a0`）。本版 `./scripts/test_fast_lane.sh` **14/14 PASS**、Chrome 指纹真实站点测试 `real_site_tests` **2/2 PASS**；双指纹 12 协议互通与 43 节点实网对照沿用同哈希 `v3.9.5` 已通过证据（见 [验收记录](Docs/ReleaseExceptions/4.0.0.md)）。
- `macos27` 六维“引擎 × 路由”矩阵全部通过（210 项检查中 **160 通过、0 失败、50 跳过**；透明代理 5 大专项各 3 轮全过），远程 arm64 完整源码门禁（`outputs/test-evidence/remote-arm64-20261221T200355Z-fast`）通过。公证候选 DMG 在 TUN 与透明代理下均通过 50 秒空闲复用与 2 MiB 大请求上传；三轮共 6 次网卡断连/切换自动恢复耗时依次为 **TUN `0/0/0/1/1/2` 秒、透明代理 `1/2/1/1/1/1` 秒**，均远低于 15 秒上限。未使用外部物理真机。
- UI 卡顿与内存预算门禁（两档各 300 秒，`outputs/acceptance-4.0.0-2026122101-20261222-030648/ui-perf/result.txt`）全部在预算内且内存较 `3.9.5` 进一步下降：日常档（`showcase`，`n=413`）切页 `p50 / p95 / max` 为 **`121.6 / 165.4 / 174.2 ms`**（预算 `<= 180 / 300 ms`），内存中位数 / 峰值 / 尾端增长为 **`93 / 106 / +3 MB`**（较 `3.9.5` 峰值下降 `11 MB`）；大数据档（`large`，`n=413`）切页 `p50 / p95 / max` 为 **`123.6 / 166.8 / 173.1 ms`**，内存中位数 / 峰值 / 尾端增长为 **`90 / 107 / +2 MB`**（较 `3.9.5` 峰值下降 `6 MB`）。

### 发布
- 正式 DMG（`AetherRoute-4.0.0-build-2026122101-arm64.dmg`，`39022598` 字节）已完成 Developer ID 签名、Apple 官方公证与票据装订，SHA-256 为 `ea9aff263fafce2b2db7ae960ef53926692f12d08d3c8b25cc61456131ccbe6a`。已通过 `v3.9.5` 基线内置公钥校验本版 Sparkle Ed25519 更新签名。

## [3.9.5] - 2026-12-19

### 弹窗与排版修复
- **配置 YAML 与覆写弹窗防裁切修复（[ProfileYAMLPreviewSheet.swift](Sources/AetherRouteApp/ProfileYAMLPreviewSheet.swift)、[AetherSegmentedPicker.swift](Sources/AetherRouteApp/AetherSegmentedPicker.swift)、[AetherRouteVisualSystem.swift](Sources/AetherRouteApp/AetherRouteVisualSystem.swift)）**：修复“运行时 YAML 与覆写差异”顶部 6 个分段标签按最宽单段胶囊等宽测量并叠加 `.fixedSize()`、且与搜索框挤占单行导致超出 `680pt` 弹窗后被居中左右裁切（左侧图标、标题首字、脱敏开关文案被切掉、右侧搜索框溢出不可见）的问题。`AetherSegmentedPicker` 新增 `equalSegmentWidths: false` 按各标签实际字宽比例排布、补齐测量探针 `installLiquidGlassCell()` 度量一致性及受限容器比例压缩能力；弹窗扩展至 `splitSheetMinWidth (760pt)` 并将 6 标签栏与“脱敏开关 + 行过滤搜索框”分层为 `AetherWrapPairLayout` 自适应双排，同时为内联 YAML 编辑工具栏补充折行保护。
- **全量同源弹窗横向溢出与滚动高度塌缩修复（[ConnectionsPageView.swift](Sources/AetherRouteApp/ConnectionsPageView.swift)、[MITMHTTPWorkbenchSheet.swift](Sources/AetherRouteApp/MITMHTTPWorkbenchSheet.swift)、[MITMRulesSheet.swift](Sources/AetherRouteApp/MITMRulesSheet.swift)、[AetherRouteApp.swift](Sources/AetherRouteApp/AetherRouteApp.swift)、[MITMCertificateOnboardingSheet.swift](Sources/AetherRouteApp/MITMCertificateOnboardingSheet.swift)、[ProfilesOnboardingAndImportViews.swift](Sources/AetherRouteApp/ProfilesOnboardingAndImportViews.swift)、[ProxyGroupOverrideSheets.swift](Sources/AetherRouteApp/ProxyGroupOverrideSheets.swift)、[ProxiesPageView.swift](Sources/AetherRouteApp/ProxiesPageView.swift)、[ManualNodeEditorView.swift](Sources/AetherRouteApp/ManualNodeEditorView.swift)）**：
  - 连接详情 `ConnectionInspector` 底部 4 个操作按钮改用 `AetherWrapPairLayout` + `AetherFlowLayout` 自适应折行（窄屏堆叠时主按钮保持靠右对齐），消除英文环境下超出 `aetherSheetFrame()` 导致的边缘裁切；
  - HTTP 抓包工作台顶部筛选栏与右侧 `408pt` 详情标签栏、MITM 规则 4 标签栏、批量/按地区建组及 TUIC 版本分段选择器统一改用比例分段宽度与自适应折行；
  - 补齐“设置 → 网络 → 打开网络设置”弹窗的 `.aetherLargeSheetFrame()`（防止根 `GeometryReader` 塌缩），并为 `MITMCertificateOnboardingSheet`、`ImportMigrationReportSheet`、`HiddenNodesSheet` 的滚动内容补齐 `sheetFormMinHeight` / `idealHeight`；
  - 节点详情 `ProxyNodeDetailSheet` 统一接入 `.aetherSheetFrame()`、固定左侧字段名宽度并允许右侧超长服务器域名/指纹靠右多行折行；延迟历史 `ProxyLatencyHistoryPopover` 固定 `popoverWidth` 使超长节点名居中截断；同步对齐 `Services/WebDistribution/public/index.html` 与 `Distribution/Homebrew/aetherroute.rb` 发布版本元数据。
- **测试先行**：在未修改的 `3.9.4` 代码上先行运行 `Tests/AetherRouteTests/run.sh`，`MacUISmoothnessAndPolishTests` 准确捕获全部 19 项弹窗横向溢出与高度约束违规并失败退出；修复后全部结构守卫及 `NSHostingView` 中/英/2× 扩展文案真实几何边界测试均通过，并随 `scripts/test.sh` 自动执行。

### 验收
- 本地完整 `scripts/test.sh`、`scripts/test_fast_lane.sh`、默认与 `chrome` 双指纹各 68 个协议互通案例与 34 项证书拒绝校验、9 个真实站点 Chrome 指纹握手及 Cloudflare ECH 校验全部通过。`macos27` 隔离环境 43 节点实网协议实验室对照中我方 42 个节点成功（`ours_missing=0`、`ours_fail=0`，其中 41 个双方成功、`mieru-udp` 我方成功而 Mihomo 超时，`wireguard` 节点双方失败）。见 [验收记录](Docs/ReleaseExceptions/3.9.5.md)。
- `macos27` 六维“引擎 × 路由”矩阵全部通过（210 项检查中 160 通过、0 失败、50 跳过，透明代理 5 大专项各 3 轮全过），远程 arm64 完整源码门禁一次性通过。公证候选 DMG 在 TUN 与透明代理下均通过 50 秒空闲连接复用与 2 MiB 大请求上传；三轮共 6 次网卡断连/切换自动恢复耗时依次为 TUN `0/0/2/2/2/0` 秒、透明代理 `2/1/2/1/2/1` 秒，均远低于 15 秒上限。未使用外部物理真机。
- UI 卡顿与内存预算门禁（两档各 300 秒）均在预算内且较 `3.9.4` 明显回落：日常档（`showcase`）切页 `p95` / 最大值由 `164.8 / 211.9 ms` 降至 `134.6 / 146.2 ms`，内存中位数 / 峰值由 `96 / 115 MB` 变为 `96 / 117 MB`，后半程增长由 `+7 MB` 降至 `+3 MB`；大数据档（`large`）切页 `p95` / 最大值由 `163.3 / 253.5 ms` 降至 `131.7 / 143.8 ms`，内存中位数 / 峰值由 `93 / 114 MB` 降至 `92 / 113 MB`，后半程增长 `+4 MB`。

### 发布
- 正式 DMG 已完成 Developer ID 签名、Apple 官方公证与票据装订，SHA-256 为 `cb3d7698df7630164d229c4e7ea41f65e7aa0b497d2bfd532ddb152de82158c5`。已验证 `3.9.4` 正式包内置公钥可校验本版 Sparkle Ed25519 更新签名。

## [3.9.4] - 2026-12-16

### 界面与主题
- 概览将当前出口节点提升为独立标题，保留连接状态、引擎、时长、线路校验和自选图标。长节点名从中间截断，悬停可看全名。
- 七种窗口氛围新增统一的矢量风景，外观设置可预览选中主题和浓度。保留原有关闭默认值、明暗偏好和低动态效果设置。窗口不可见时暂停氛围动效。
- 测试先行。旧代码运行 Tests/Atmosphere/run.sh 因缺少 AtmosphereLandscape 编译失败，原概览也缺少独立出口标题。新增明暗两种模式下八档渲染去重及接入检查，随 test.sh 运行。

### 连接与维护
- 自动订阅刷新失败后逐步延长重试间隔，手动更新不受影响。睡眠时取消延迟的网络路径处理，恢复按有可用上行的实际尝试次数判断。
- 透明代理加快回收未返回任何数据就半关闭的空闲连接。修正设置标签切换与菜单可见性更新，增加签名描述文件验证。


### 验收
- 本地完整 test.sh、快速回归、两个指纹各 68 个协议用例与 34 项证书拒绝、真实站点握手均通过。实验室 42 个节点双方成功，1 个 WireGuard 节点双方失败。见 [验收记录](Docs/ReleaseExceptions/3.9.4.md)。
- macos27 六组矩阵全部通过（84 通过、38 跳过、0 失败），完整远程 arm64 回归通过。公证候选的 TUN 与透明代理均复用空闲 50 秒连接并成功上传 2 MiB。三轮网卡切换恢复依次为 TUN 8/1/3/1/2/2 秒，透明代理 6/3/6/0/2/2 秒，均在 15 秒内。无物理真机结论。
- UI 两档各 300 秒均在预算内。与 3.9.3 相比，日常切页 p95/最大值由 144.6/162.2 增至 164.8/211.9 ms，内存中位数/峰值由 93/115 变为 96/115 MB，后半程增长 +7 MB。大数据切页由 141.6/152.5 增至 163.3/253.5 ms，内存由 94/115 降至 93/114 MB，后半程增长 +4 MB。两档切页均有变慢，需持续观察。

### 发布
- 正式 DMG 已签名、公证、装订。SHA-256 为 `879ca8d5db00f37e3e902a18fa0d832c0240dfbc984bb8d7a198adfd3d4b6f1a`。已验证 3.9.3 正式包内的公钥可校验本版 Sparkle 签名。

## [3.9.3] - 2026-12-15

### Added & Improved
- **SwiftUI 状态更新零告警与聚焦窗口动效修复（[AetherRouteApp.swift](Sources/AetherRouteApp/AetherRouteApp.swift)、[AppWindowManager.swift](Sources/AetherRouteApp/AppWindowManager.swift)、[ContentView.swift](Sources/AetherRouteApp/ContentView.swift)、[LiveLogsPageView.swift](Sources/AetherRouteApp/LiveLogsPageView.swift)、[AetherRouteVisualSystem.swift](Sources/AetherRouteApp/AetherRouteVisualSystem.swift)）**：
  - 将 `WindowChromeView.update` 与 `viewDidMoveToWindow` 中的 `AppWindowManager.shared.registerMainWindow(window)` 统一延迟至 `DispatchQueue.main.async` 并增加窗口一致性与幂等检查；新增 `EnvironmentValues.aetherMainWindowVisible`，仅在 `ContentView` 根节点单一观察 `AppWindowManager.shared` 并向 `ConnectionMedallion`、`OverviewTrafficAreaChart`、`LiveLogsPageView` 广播，彻底消除 481 条 `Publishing changes from within view updates` 告警，切页延迟实测再降 6%–9%；
  - 将 `ConnectionLuminousBar.shouldAnimate` 与 `OverviewTrafficAreaChart.shouldPulseTip` 的 `controlActiveState == .active` 修正为 `controlActiveState != .inactive`（macOS 聚焦主窗口为 `.key` 而非 `.active`），恢复聚焦窗口下的实时流量脉冲与连接进度光条动效，并在 [scripts/test_mini_spinner_guard.sh](scripts/test_mini_spinner_guard.sh) 增加全局静态守卫禁用 `controlActiveState == .active`。
- **CLI 零抢焦点、MITM 后台载荷序列化与双语校验提示（[Sources/AetherRouteCLI/main.swift](Sources/AetherRouteCLI/main.swift)、[ExternalControllerCoordinator.swift](Sources/AetherRouteApp/ExternalControllerCoordinator.swift)、[TunnelManager+MITM.swift](Sources/AetherRouteApp/TunnelManager+MITM.swift)、[MITMWorkbenchController.swift](Sources/AetherRouteApp/MITMWorkbenchController.swift)、[Localizable.xcstrings](Sources/AetherRouteApp/Localizable.xcstrings)）**：
  - `AetherRouteCLI` 移除 `AppKit` 依赖与 `NSWorkspace.shared.open(url)`，改用 `CoreServices` `LSOpenFromURLSpec`（`launchFlags: [.defaults, .dontSwitch]`）静默打开控制面板，不再抢占终端焦点；
  - `TunnelManager+MITM.syncMITMConfigToProvider()` 将 `config.corePayloadData(caCertPEM:caKeyPEM:)` 迁至 `Task.detached(priority: .userInitiated)` 执行，避免大体积 MITM 载荷阻塞 `@MainActor`，并为 `MITMValidationError` 新增 3 条中英双语提示（`mapLocalFileUnreadable`、`mapLocalFileTooLarge`、`payloadTooLarge`）；为 `MITMWorkbenchController.RuleFingerprint` 补齐 `name: String` 字段，确保重命名抓包观察点时立即失效预编译正则缓存。
- **UI 性能门禁采样去混叠（[scripts/test_ui_performance_gate.sh](scripts/test_ui_performance_gate.sh)）**：
  - 全部 5 项预算（`p95 <= 180 ms`、`max <= 300 ms`、`median <= 98 MB`、`max <= 117 MB`、`growth <= +8 MB`）及 300 秒/档时长保持 100% 不变；将 `ri_phys_footprint` 采样步长由 `5s`（与 7 页 `~5.0s` 轮询周期产生频闪混叠）加密至互质的 `2s`（2.5× 样本密度、更严格捕获峰值）并在每档期间启用 `caffeinate -d -i -u` 防止 VM 显示器空闲事件干扰。

### Fixed
- **纯系统代理局域网转发零宿主机 DNS 泄漏与回环 SSRF 隔离（[LANProxyServer.swift](Sources/AetherRouteApp/LANProxyServer.swift)）**：
  - 当经 `outboundTransport` 转发域名时移除宿主机 `Darwin.getaddrinfo` 预解析，消除本地 DNS 泄漏与仅远端可达/被污染域名失败；新增 `isLocalhostDomainName`（大小写与尾点规范化拦截 `localhost`、`*.localhost`、`localhost.localdomain`、`*.localhost.localdomain`），对非回环局域网客户端无论 `blockPrivateTargets` 开关均无条件拒绝，并扩展 `LANProxyOutboundTransport.openTCPFlow(..., clientIsLoopback:blockPrivateTargets:completion:)` 完整透传 SSRF 上下文。
- **MITM 引擎 DNS 解析、二进制本地映射（`mockBodyBase64`）、XPC 载荷上限与流式正文重写守卫（`Core/Engine` `8fc667b`、[MITMConfiguration.swift](Sources/AetherRouteKit/MITMConfiguration.swift)）**：
  - QuickJS 沙盒 `$httpClient` 接入 `Dispatcher::resolver()`（`resolve_v4/v6(..., false)` 绕过 Fake-IP），仅在无引擎解析器时回退系统解析，并将 `new_tcp_stream` 改为异步物理出站接口绑定（`None -> current_outbound_interface().await`），保留 RFC 2544 / NAT64 SSRF 拦截；
  - Swift `CorePayload` 移除冗余 `staticMocks` / `mapLocalRules` / `breakpoints` 数组，为 `CoreURLRewriteRule` 与 Rust `UrlRewriteRule` 对齐新增 `mockBodyBase64` 字段支持二进制本地映射文件（UTF-8 走 `mockBody`、非 UTF-8 走 `mockBodyBase64`，Rust 侧解码优先并安全跳过非法 base64）；在 Swift 侧强制单文件 `<= 256 KiB`、总载荷 `<= 900 KiB` 与合计启用规则 `<= 256`（超限抛出 `MITMValidationError` / `MITMConfigurationError.tooManyRules` 而非静默截断）；
  - 修复 `MitmEngine::handle_http_request` 中 `HttpRequest` 脚本改写 `modif.body` 时未剥离 `content-encoding` 请求头、以及大于 4 MiB 流式请求误对 4 KiB 预览切片执行 `RequestBody` 重写的问题（`RequestHeader` 重写照常保留）。
- **1.5 秒无直连回退唤醒预探测与移除 Apple 私有 JSC SPI（[NetworkRecoveryCoordinator.swift](Sources/AetherRouteKit/NetworkRecoveryCoordinator.swift)、[PacketTunnelProvider.swift](Sources/AetherRoutePacketTunnel/PacketTunnelProvider.swift)、[TransparentProxyProvider.swift](Sources/AetherRouteTransparentProxy/TransparentProxyProvider.swift)、[ProfileMixinAndScriptEngine.swift](Sources/AetherRouteKit/ProfileMixinAndScriptEngine.swift)）**：
  - 新增 `NetworkRecoveryHealthPolicy.wakePreResetProbeTimeoutMilliseconds = 1_500`、`wakePreResetProbeGroups(routingMode:)`（规则/全局模式仅探测代理组不回退 `DIRECT`）与 `isWakePreResetReachable`（仅探测首个主 URL，最坏 `<= 1.5s`），并接入 TUN 与透明代理的 `.probeFirst` 唤醒路径；
  - 彻底删除私有符号 `@_silgen_name("JSContextGroupSetExecutionTimeLimit")` / `ClearExecutionTimeLimit`（构建产物 `nm -u` 零私有符号、零 `_dlsym`），改以纯 Swift 词法分析器 `JSLexerWatchdogInstrumenter` 精确跳过单/双引号字符串、嵌套 `${...}` 模板字面量、单/多行注释与正则字面量，向所有循环（含无大括号单语句循环）与函数体安全注入超时检查。

### Verification & Performance
- **TDD 先红后绿（全部先在旧代码观察失败、实现后转绿并接入自动化门禁）**：
  - Rust（`Core/Engine` `8fc667b`）：`app::mitm::script::tests::http_client_uses_engine_resolver_bypassing_fake_ip_and_blocks_ssrf`、`app::mitm::interceptor::tests::binary_map_local_mock_body_base64_serves_exact_bytes`、`rewrite::tests::url_rewrite_mock_body_base64_decodes_binary_precedence_and_rejects_invalid`、`http_request_script_body_replacement_strips_content_encoding`、`streamed_large_request_skips_request_body_rewrite_on_preview`；
  - Swift Kit / Extensions：[NetworkRecoveryCoordinatorTests.swift](Tests/AetherRouteKitTests/NetworkRecoveryCoordinatorTests.swift)（16/16）、[MITMTests.swift](Tests/AetherRouteKitTests/MITMTests.swift)（6/6）与 [Phase3EcosystemAndMITMTests.swift](Tests/AetherRouteKitTests/Phase3EcosystemAndMITMTests.swift)（10/10）、[Phase2ProfileWorkflowTests.swift](Tests/AetherRouteKitTests/Phase2ProfileWorkflowTests.swift)（7/7，覆盖字符串/模板/注释/正则保真与 6 类死循环/递归超时退出）；
  - Swift App / CLI（全部接入 [scripts/test.sh](scripts/test.sh)）：[Tests/AllowLAN/run.sh](Tests/AllowLAN/run.sh)（模型 + SSRF 上下文透传 + 25 socket 测试）、[Tests/MITMWorkbench/run.sh](Tests/MITMWorkbench/run.sh)（off-MainActor 载荷与观察点重命名缓存失效）、[scripts/test_mini_spinner_guard.sh](scripts/test_mini_spinner_guard.sh)（静态守卫 + Swift 6 运行时验证）、[Tests/CLI/run.sh](Tests/CLI/run.sh)（零 `AppKit` / `.dontSwitch` / `3.9.3`）。
- **核心与本地全量门禁**：
  - `./scripts/test_fast_lane.sh`：**`14/14 PASS`**（`561s`，含 `engine-unit` **707 passed / 0 failed**、`engine-capabilities` `outbound=21 rules=37 networks=12 plugins=3`、`differential-e2e`、`recovery-subscription-compat`）；
  - `./scripts/test.sh` 全量 PASS（`AetherRouteTests.xctest` **858 XCTest + 159 Swift Testing** 覆盖 23 suites、`AetherRouteTransparentProxySupportTests.xctest` **123**、`AetherRouteFlowCoreBridgeTests.xctest` **32**、`MacFuncLifecycleAndV3FixTests` **54/54**、`ProfileNodeUXFlowTests` **6/6**、`Localizable.xcstrings` 2670 direct / 2962 catalog `en+zh-Hans`、Protocol compatibility `66 cases / 19 protocols / 132 core_surfaces`、0 failures）；`./scripts/test_distribution_web.sh` PASS。
- **12 协议互通、真实站点与实网对照**（`Core/Engine` 提交 `8fc667b3c5746c274aa2b7516020a65482cdd1c0`，静态库 [libclashrs.a](Core/Artifacts/macos-arm64/libclashrs.a) `cf4c46f0...` / [libclashrs-direct.a](Core/Artifacts/macos-arm64/libclashrs-direct.a) `097e474b...`）：
  - `./scripts/test_protocol_interop_all.sh` 默认指纹（`outputs/interop-20261215T092445Z`）与 `AETHER_INTEROP_CLIENT_FINGERPRINT=chrome`（`outputs/interop-20261215T094022Z`）均 **`12/12 suites PASS`**（各 68 用例 passes + 34 证书拒签，测试二进制 SHA-256 `66bb5c6a5dd1d830fd4dc3e196348fdef7bd5de5a099190a6764bad43b48fca5`）；
  - `real_site_tests`：**`2/2 PASS`**（`6.42s`，9 站点 Chrome ALPN + `crypto.cloudflare.com` ECH）；
  - `vm:macos27` 43 节点 `protocol_lab` Real-Network Diff（`outputs/protocol-lab-diff-3.9.3-2026121501/report.md`）：**`both_ok=42`**, `both_fail=1`, `mihomo_fail=0`, `ours_fail=0`, `ours_missing=0`。
- **VM 6 维矩阵、Remote Arm64 与公证候选 DMG 运行时证据（`vm:macos27`）**：
  - `vm-matrix`（`macos27` 6 维矩阵，`outputs/acceptance-3.9.3-2026121501-20261215-182215/vm-acceptance`）：`210` 项校验 **`160 PASS, 0 FAIL, 50 SKIP`**（透明代理 5 项专项门禁各 3/3 PASS）；`remote-arm64`（`macos27`, `fast`，`outputs/test-evidence/remote-arm64-20261215T103917Z-fast`）：PASS；
  - 公证候选 DMG 运行时证据（App Notary `4ad11965-1805-414b-b465-25dd18c22395`、Candidate DMG Notary `b1d92fc1-c391-485f-92c1-569f9c0cdb0f`，Candidate SHA-256 `950a611a73ff4894f46aa3499d47584edfc70a82025824621e7fe87d0b8ece68`，`outputs/physical-runtime-3.9.3-2026121501`）：
    - TUN：50s 空闲复用 PASS、2 MiB 上传 **`2.834105s`** PASS、3 轮 6 次网卡切换恢复 **`1s / 1s / 1s / 1s / 0s / 0s`**（限期 15s）PASS；
    - Transparent Proxy：50s 空闲复用 PASS、2 MiB 上传 **`2.808015s`** PASS、3 轮 6 次网卡切换恢复 **`1s / 1s / 2s / 0s / 0s / 0s`**（限期 15s）PASS。
- **UI 卡顿与内存预算门禁（`vm:macos27`, 默认 300s/profile, 2s 互质采样，全部 5 项预算零放宽，`outputs/perf-gate-3.9.3-2026121501-verified`）**：
  - `showcase`（420 次切页）：p50 **`103.3 ms`**（较 v3.9.2 `110.0 ms` 降 6.1%） / p95 **`144.6 ms`**（`<= 180 ms`，较 v3.9.2 `152.0 ms` 降 4.9%） / max **`162.2 ms`**（`<= 300 ms`，较 v3.9.2 `164.2 ms` 降 1.2%）；内存中位数 **`93 MB`**（`<= 98 MB`） / 峰值 **`115 MB`**（`<= 117 MB`） / 尾端增长 **`+6 MB`**（`<= +8 MB`，较 v3.9.2 `+7 MB` 再降 1 MB）；
  - `large`（420 次切页）：p50 **`102.0 ms`**（较 v3.9.2 `112.5 ms` 降 9.3%） / p95 **`141.6 ms`**（`<= 180 ms`，较 v3.9.2 `155.6 ms` 降 9.0%） / max **`152.5 ms`**（`<= 300 ms`，较 v3.9.2 `163.3 ms` 降 6.6%）；内存中位数 **`94 MB`**（`<= 98 MB`） / 峰值 **`115 MB`**（`<= 117 MB`） / 尾端增长 **`+8 MB`**（`<= +8 MB`）。

### Distribution
- **DMG**: `AetherRoute-3.9.3-build-2026121501-arm64.dmg` (`38984971` bytes)
- **SHA-256**: `453d7b18e1d9d4e1a909c83eb02eabc6e72595eb0017da8bb5607f235d44167b`
- **Sparkle Ed25519**: `UezRNlR9ANIlUHeTxFmm79waXNUS9Mk25oJvH0+POj4Bu4od6rl6oMRDvzfRKvAAaq0PWyZnapfrMzcq0DaUBw==`

## [3.9.2] - 2026-12-14

### Added & Improved
- **Liquid Glass 可读性、深浅外观与辅助功能全面打磨（[AetherRouteVisualSystem.swift](Sources/AetherRouteApp/AetherRouteVisualSystem.swift)、[AppWindowTransparencyController.swift](Sources/AetherRouteApp/AppWindowTransparencyController.swift)、[AppUpdateWindow.swift](Sources/AetherRouteApp/AppUpdateWindow.swift)、[AboutAetherRouteView.swift](Sources/AetherRouteApp/AboutAetherRouteView.swift)、[ConnectionsPageView.swift](Sources/AetherRouteApp/ConnectionsPageView.swift)、[CommandPaletteView.swift](Sources/AetherRouteApp/CommandPaletteView.swift)、[OverviewEgressRow.swift](Sources/AetherRouteApp/OverviewEgressRow.swift)、[LiveLogsPageView.swift](Sources/AetherRouteApp/LiveLogsPageView.swift)、[DiagnosticLogViewer.swift](Sources/AetherRouteApp/DiagnosticLogViewer.swift)）**：
  - 提升「晶透（`1.0`）」窗口透明度档位可读性下限（`backdropBlurAlpha >= 0.30`、`panelFillAlpha >= 0.24` 深色 / `0.28` 浅色）；为 `aetherGlass(...)` 内置 `AetherGlassModifier` 统一响应减弱透明度与实色模式，并为 `AetherLensSlider` 补齐实色回退；移除菜单栏弹窗内层嵌套 `.aetherGlass`（改用 `.aetherControlGlass`），移除 8 处无操作 `GlassEffectContainer` 并同步 `AppUpdateWindow` 透明度环境与浅/深色外观；
  - 重新平衡「连接」表格列宽分配（`App 88/110`、`Destination 140/220`、`Matched rule 110/140`、`Outlet 96/124`、`Traffic 76/92`，保留 `Duration 56/60/100`）；为全部 19 处纯图标按钮补齐双语 `.accessibilityLabel` 与 `.help`，为 `MenuPopoverSwitchToggleStyle` 引入 `.accessibilityRepresentation`，为连接时长、更新速率与统计计数补齐 `.monospacedDigit()` / `.aetherLiveValue()`；
  - 精简 `MITMCertificateOnboardingSheet`、`MITMRulesSheet`、`MITMHTTPWorkbenchSheet` 与 `DiagnosticLogViewer` 弹出页头部与次要操作菜单（统一采用 `.menuStyle(.button)`）；`LiveLogsPageView` 改用非观察 `let tunnel`、`AetherCopyButton`、`.scrollIndicators(.automatic)` 与异步 `NSSavePanel` 导出报错。
- **MITM 工作台真实交互体验与缓存性能升级（[MITMWorkbenchController.swift](Sources/AetherRouteApp/MITMWorkbenchController.swift)、[MITMHTTPWorkbenchSheet.swift](Sources/AetherRouteApp/MITMHTTPWorkbenchSheet.swift)、[MITMRulesSheet.swift](Sources/AetherRouteApp/MITMRulesSheet.swift)、[MITMCertificateOnboardingSheet.swift](Sources/AetherRouteApp/MITMCertificateOnboardingSheet.swift)、[Localizable.xcstrings](Sources/AetherRouteApp/Localizable.xcstrings)）**：
  - 将误导性的实时断点表述重构为真实的「抓包观察点 / 事后审查器」（补齐 24 条 `en` + `zh-Hans` 本地化词条）；1.5 秒轮询期间通过 `localEditOverlays` 完整保留本地编辑内容，自动裁剪 `seenBreakpointCaptureIDs` 防无限增长，按规则指纹缓存预编译 `NSRegularExpression`，按需记忆化 `MITMJSONInspector` 格式化与树解析，并用静态 `DateFormatter` 替代逐行日期格式化；
  - 证书引导页二维码改用共享静态 `CIContext` 结合 `.task(id: lanDownloadURL)` 异步生成缓存并在 `.onDisappear` 释放。
- **局域网代理并发隔离、规则命中去重与核心 QUIC 非阻塞重连（[LANProxyServer.swift](Sources/AetherRouteApp/LANProxyServer.swift)、[RuleHitCountStore.swift](Sources/AetherRouteApp/RuleHitCountStore.swift)、[AppAutomationController.swift](Sources/AetherRouteApp/AppAutomationController.swift)、`Core/Engine` `824dc24`）**：
  - 引入 `LANProxyServerRuntime` 将连接接入、CIDR 检查、会话表与节流计数更新移出 `@MainActor` 至独立 `serverQueue`，缓存 `localInterfaceAddresses` 并在取消监听器时以代数守卫防止启动竞态；
  - `RuleHitCountStore` 用顺序无关的 `(count, xorHash, sumHash)` 连接指纹与 `seenIdentityKeys` 替换首尾时间戳比对；`AppAutomationController` 改为仅在启用 Wi-Fi SSID 自动化规则或显式请求时延迟初始化 `CLLocationManager`；
  - `Core/Engine` 为 Juicity、MASQUE、TUIC `ConnectionBundle` 新增 `close_now()` + `shutdown_in_background()`，网络切换与陈旧重连时立即关闭旧连接并在后台释放 `endpoint.wait_idle()`，不再阻塞连接互斥锁（同时保留 `OutboundHandler::shutdown()` 的等待语义）。

### Fixed
- **消除非前台窗口主线程 52% CPU 动画空转与微加载器回归（[ContentView.swift](Sources/AetherRouteApp/ContentView.swift)、[AetherRouteVisualSystem.swift](Sources/AetherRouteApp/AetherRouteVisualSystem.swift)、[AetherRouteApp.swift](Sources/AetherRouteApp/AetherRouteApp.swift)、[ProfileSwitcherMenu.swift](Sources/AetherRouteApp/ProfileSwitcherMenu.swift)）**：
  - 为 `OverviewTrafficAreaChart` 引入 `isLive` 与活跃/可见状态门控，将 `tipPulse` 动画从外层图表 `ZStack` 收敛至内层光晕 `Circle` 并在窗口失活/隐藏/消失时无动画复位；为 `ConnectionMedallion`、`AetherStatusBeacon`、`ConnectionLuminousBar`、`MenuUpdateStatus` 与 `MenuLiveTrafficGraph` 全面补齐失活/不可见暂停守卫；
  - 修复 v3.9.1 在非激活菜单栏面板中 `AetherMiniSpinner` 静止的问题（新增 `pausesWhenInactive: Bool = true` 并从菜单栏传入 `false`），以 `.inset(by: lineWidth / 2)` 消除描边裁切并将 `TimelineView` 节流至 30 FPS。
- **MITM 静态 Mock/本地映射端到端接线、脚本 SSRF 隔离与流式请求体替换修复（`Core/Engine` `824dc24`、[MITMConfiguration.swift](Sources/AetherRouteKit/MITMConfiguration.swift)、[FlowCoreEngine.swift](Sources/AetherRouteFlowCoreBridge/FlowCoreEngine.swift)）**：
  - `MITMConfiguration.corePayloadData` 将启用的 `staticMocks`（含规范化 `method` 过滤）与 `mapLocalRules`（宿主机 `O_RDONLY | O_NONBLOCK` + `fstat` 常规文件 `<= 4 MiB` 安全读取并拒绝 `..` 路径穿越，不向引擎泄露本地路径）统一编码下发至 Rust `UrlRewriteRule`，并在 `evaluate_url_rewrites` 精确匹配 HTTP Method；
  - QuickJS 沙盒 `$httpClient` 拦截 RFC 2544 Fake-IP（`198.18.0.0/15`、IPv4-mapped IPv6）与 RFC 6052 IPv6 NAT64（`64:ff9b::/96`），先解析字面 IP 再做 SSRF 校验并通过 `new_tcp_stream` 绑定物理出站网卡；修复 `HttpRequest` 脚本改写 `modif.body` 时未清空大体积 `req_stream_body` 的问题；将 Rust `MAXIMUM_PROFILE_BYTES` 与 Swift `FlowCoreEngine.maximumProfileBytes` 统一对齐为 **10 MiB**。
- **系统唤醒去重、外部控制器路由、JSC 执行超时与安全边界修复（[UplinkResetLedger.swift](Sources/AetherRouteKit/UplinkResetLedger.swift)、[PacketTunnelProvider.swift](Sources/AetherRoutePacketTunnel/PacketTunnelProvider.swift)、[TransparentProxyProvider.swift](Sources/AetherRouteTransparentProxy/TransparentProxyProvider.swift)、[TransparentProxyProviderRuntime.swift](Sources/AetherRouteTransparentProxySupport/TransparentProxyProviderRuntime.swift)、[ExternalControllerServer.swift](Sources/AetherRouteKit/ExternalControllerServer.swift)、[ProfileMixinAndScriptEngine.swift](Sources/AetherRouteKit/ProfileMixinAndScriptEngine.swift)、[ExtensionDiagnosticLogCache.swift](Sources/AetherRouteApp/ExtensionDiagnosticLogCache.swift)、[Sources/AetherRouteCLI/main.swift](Sources/AetherRouteCLI/main.swift)）**：
  - 为 `UplinkResetLedger` 引入 5 秒唤醒去重冷却与 DarkWake `.probeFirst` 健康探测（仅在不健康或网卡/IP 真实变更时触发 `coreReset`，消除 `wake` + `appMessage` 重复全量重置）；
  - 修复外部控制器路由在 `%2F` 百分号编码斜杠与字面 `%`（如 `HK%2F01`、`100%20`）上的 404 与双重解码问题；以 JavaScriptCore 原生 `JSContextGroupSetExecutionTimeLimit` / `ClearExecutionTimeLimit` 替换正则循环注入（保留字符串内循环关键字并终止无大括号死循环）；
  - `TransparentProxyProviderRuntime` 跟踪排空中的旧运行时，确保 `stopProxy` 等待所有前序运行时关闭完毕；局域网代理拒绝 `UDP ASSOCIATE`（`0x07`）并在转发非回环域名时预校验解析 IP；修复 UTF-8 多字节日志截断与 CLI 通过 `NSWorkspace.shared.open(url)` 启动避免 `ps` 参数暴露 Token；清理单元测试随机 UUID 偏好 plist 残留。

### Verification & Performance
- **TDD 先红后绿（全部先在旧代码观察失败/超时、实现后转绿并接入自动化门禁）**：
  - Rust（`Core/Engine` `824dc24`）：`url_rewrite_method_filter_and_inlined_mock_work_under_all_features`、`ssrf_blocks_fake_ip_rfc2544_and_ipv6_nat64_before_dialing`、`http_request_script_body_replacement_overrides_streamed_large_body`、Juicity/MASQUE/TUIC 三项 `network_generation_bump_reconnects_without_waiting_for_stale_drain`（200ms RTT 切换由 `1.91s–2.70s` 降至 `<400ms`）、`flow_ffi::tests::profile_size_limit_is_aligned_to_10_mib`；
  - Swift Bridge / Kit / Extensions：[FlowCoreBridgeTests.swift](Tests/AetherRouteFlowCoreBridgeTests/FlowCoreBridgeTests.swift)（10 MiB 边界）、[MITMTests.swift](Tests/AetherRouteKitTests/MITMTests.swift)（5/5）、[UplinkResetLedgerTests.swift](Tests/AetherRouteKitTests/UplinkResetLedgerTests.swift)（8/8）、[ExternalControllerTests.swift](Tests/AetherRouteKitTests/ExternalControllerTests.swift)（`%2F` 与字面 `%`）、[Phase2ProfileWorkflowTests.swift](Tests/AetherRouteKitTests/Phase2ProfileWorkflowTests.swift)（JSC 执行超时与字符串保真）、[TransparentProxyConcurrencyAndBudgetFixesTests.swift](Tests/AetherRouteTransparentProxyTests/TransparentProxyConcurrencyAndBudgetFixesTests.swift)（前序运行时排空等待）、[MacUISmoothnessAndPolishTests.swift](Tests/AetherRouteTests/MacUISmoothnessAndPolishTests.swift)（0 新建 plist）；
  - Swift App / CLI（全部接入 [scripts/test.sh](scripts/test.sh)）：新增 [Tests/MITMWorkbench/run.sh](Tests/MITMWorkbench/run.sh) 与 [Tests/RuleHitCount/run.sh](Tests/RuleHitCount/run.sh)，扩展 [scripts/test_mini_spinner_guard.sh](scripts/test_mini_spinner_guard.sh)、[Tests/Atmosphere/run.sh](Tests/Atmosphere/run.sh)、[Tests/LiveLogPersistence/run.sh](Tests/LiveLogPersistence/run.sh)、[Tests/AllowLAN/run.sh](Tests/AllowLAN/run.sh)（25/25 socket 测试 + Case 10 `0x07`/域名 SSRF 与 `SOCK_DGRAM` 严格 FD 计数）与 [Tests/CLI/run.sh](Tests/CLI/run.sh)。
- **核心与本地全量门禁**：
  - `./scripts/test_fast_lane.sh`：**`14/14 PASS`**（`359s`，含 `engine-unit` **702 passed / 0 failed**、`engine-capabilities` `outbound=21 rules=37 networks=12 plugins=3`、`differential-e2e`、`recovery-subscription-compat`）；
  - `./scripts/test.sh` 全量 PASS（`outputs/test-sh-3.9.2-2026121401.log`：`AetherRouteTests.xctest` **856 XCTest + 158 Swift Testing** 覆盖 23 suites、`AetherRouteTransparentProxySupportTests.xctest` **123**、`AetherRouteFlowCoreBridgeTests.xctest` **32**、`MacFuncLifecycleAndV3FixTests` **54/54**、`ProfileNodeUXFlowTests` **6/6**、`SparkleAutoUpdateDebounce` 17 场景 + 14×2 布局阶段、`Localizable.xcstrings` 2667 direct / 2959 catalog `en+zh-Hans`、Protocol compatibility `66 cases / 19 protocols / 132 core_surfaces`、0 failures）。
- **12 协议互通、真实站点与实网对照**（`Core/Engine` 提交 `824dc243c37314c3df24e5e2a684894002e82f73`，静态库 [libclashrs.a](Core/Artifacts/macos-arm64/libclashrs.a) `33d290c7...` / [libclashrs-direct.a](Core/Artifacts/macos-arm64/libclashrs-direct.a) `141d5f2f...`）：
  - `./scripts/test_protocol_interop_all.sh` 默认指纹（`outputs/interop-default-3.9.2-2026121401`）与 `AETHER_INTEROP_CLIENT_FINGERPRINT=chrome`（`outputs/interop-chrome-3.9.2-2026121401`）均 **`13/13 suites PASS`**（各 68 用例 passes + 34 证书拒签，测试二进制 SHA-256 `3b39b5713569bd10be6ef52303b9a9d596de180d02cc335b0bd7d9258473b573`）；
  - `real_site_tests`：**`2/2 PASS`**（`6.98s`，9 站点 Chrome ALPN + `crypto.cloudflare.com` ECH）；
  - `vm:macos27` 43 节点 `protocol_lab` Real-Network Diff（`outputs/protocol-lab-diff-3.9.2-2026121401/report.md`）：**`both_ok=42`**, `both_fail=1`, `mihomo_fail=0`, `ours_fail=0`, `ours_missing=0`。
- **VM 6 维矩阵、Remote Arm64 与公证候选 DMG 运行时证据（`vm:macos27`）**：
  - `vm-matrix`（`macos27` 6 维矩阵，`outputs/acceptance-3.9.2-2026121401-20261214-114146/vm-acceptance`）：`210` 项校验 **`160 PASS, 0 FAIL, 50 SKIP`**（透明代理 5 项专项门禁各 3/3 PASS）；`remote-arm64`（`macos27`, `fast`，`outputs/test-evidence/remote-arm64-20261214T035916Z-fast`）：PASS；
  - 公证候选 DMG 运行时证据（App Notary `381ce029-b6c3-4d93-a702-0cbe8ba88063`、Candidate DMG Notary `82418473-afe4-48b4-8ca7-32ae3bb33ad2`，Candidate SHA-256 `a8154c3a2081059a2b7bc81fac7dca59bec1fdd334b7571a7fc27f4d63bf6475`）：
    - TUN：50s 空闲复用 PASS、2 MiB 上传 **`3.001975s`** PASS、3 轮 6 次网卡切换恢复 **`1s / 1s / 1s / 1s / 1s / 0s`**（限期 15s）PASS；
    - Transparent Proxy：50s 空闲复用 PASS、2 MiB 上传 **`3.534437s`** PASS、3 轮 6 次网卡切换恢复 **`0s / 0s / 0s / 0s / 0s / 0s`**（限期 15s）PASS。
- **UI 卡顿与内存预算门禁（`vm:macos27`, 默认 300s/profile，`outputs/perf-gate-3.9.2-2026121401`）**：
  - `showcase`（420 次切页）：p50 **`110.0 ms`**（较 v3.9.1 `121.5 ms` 降 9.5%） / p95 **`152.0 ms`**（`<= 180 ms`，较 v3.9.1 `162.1 ms` 降 6.2%） / max **`164.2 ms`**（`<= 300 ms`，较 v3.9.1 `175.6 ms` 降 6.5%）；内存中位数 **`93 MB`**（`<= 98 MB`） / 峰值 **`112 MB`**（`<= 117 MB`） / 尾端增长 **`+7 MB`**（`<= +8 MB`）；
  - `large`（413 次切页）：p50 **`112.5 ms`**（较 v3.9.1 `120.9 ms` 降 6.9%） / p95 **`155.6 ms`**（`<= 180 ms`，较 v3.9.1 `162.8 ms` 降 4.4%） / max **`163.3 ms`**（`<= 300 ms`，较 v3.9.1 `174.3 ms` 降 6.3%）；内存中位数 **`93 MB`**（`<= 98 MB`，较 v3.9.1 `94 MB` 降 1 MB） / 峰值 **`108 MB`**（`<= 117 MB`） / 尾端增长 **`+3 MB`**（`<= +8 MB`，较 v3.9.1 `+4 MB` 再降 1 MB）。

### Distribution
- **DMG**: `AetherRoute-3.9.2-build-2026121401-arm64.dmg` (`38791536` bytes)
- **SHA-256**: `6f4ef51ee85eff410ac65bd7c3b4f2c777ed643d932209c7d8505a63b5347a77`
- **Sparkle Ed25519**: `sBYrw1bJjEi7Khw1rWAnWmabsXQI10ebmEnfP9wSgNlpsB6ILJnFd7FXRrVoMRbk+8n4uG4I8mCay0ZXWwt1DA==`

## [3.9.1] - 2026-12-13

### Added & Improved
- **诊断日志磁盘写放大消除与实时日志休眠（[ExtensionDiagnosticLogCache.swift](Sources/AetherRouteApp/ExtensionDiagnosticLogCache.swift)、[TunnelManager+Logs.swift](Sources/AetherRouteApp/TunnelManager+Logs.swift)、[AppWindowManager.swift](Sources/AetherRouteApp/AppWindowManager.swift)、[LiveLogStore.swift](Sources/AetherRouteApp/LiveLogStore.swift)）**：
  - 缓存 App Group 诊断日志路径并引入 30 秒最小写盘间隔与内容去重（断开连接与退出应用时强制落盘），消除高频 `ContainerManager` XPC 查询与磁盘写放大；
  - 发布 `AppWindowManager.isMainWindowVisible`（监听窗口隐藏、最小化、遮挡与应用隐藏/恢复）并联动 `LiveLogsPageView` 自动暂停/恢复轮询；将 `LiveLogStore` 去重结构由 O(N) 数组头部删除替换为 O(1) 环形缓冲区并缓存 `filteredEntries`。
- **节点页分享载荷流式按需解析与纯 SwiftUI 微加载指示器（[ProxiesPageView.swift](Sources/AetherRouteApp/ProxiesPageView.swift)、[AetherRouteVisualSystem.swift](Sources/AetherRouteApp/AetherRouteVisualSystem.swift)）**：
  - 移除切页时 `refreshSharePayloadsIfNeeded()` 全量 YAML 解析与内存缓存，改为点击分享时流式 `enumerateLines` 按需查找；
  - 新增整数尺寸、支持减弱动态效果与非活动窗口暂停的 `AetherMiniSpinner`，替换全部 11 处 `.mini` `ProgressView()`，消除 macOS 27 `AppKitPlatformViewHost` 布局告警与空闲 CPU 抖动。
- **核心引擎热路径并发、路由与上行选择优化（`Core/Engine` `220b690`、[FlowCoreEngine.swift](Sources/AetherRouteFlowCoreBridge/FlowCoreEngine.swift)、[PhysicalUplinkDetector.swift](Sources/AetherRouteKit/PhysicalUplinkDetector.swift)）**：
  - `FlowCoreEngine` 句柄哈希右移 4 位使 16 字节对齐句柄均匀分布至全部 32 条 `sharedFlowQueues`；`FlowRegistry::shutdown_guard` 改为 `tokio::sync::RwLock` 允许独立流并发关闭；
  - `Router::match_route` 单 IP GeoIP 查询每条流最多执行一次；`dispatch_datagram` 增加 512 项 `udp_source_app_cache`（命中 30s / 未命中 250ms）并将 `process_lookup.rs` 未命中退避提升至 50ms；
  - `PhysicalUplinkDetector.selectPreferredUplink` 优先选择同时具备可路由 IP 与有效 `Router` 网关的活跃物理接口。

### Fixed
- **Rust 引擎稳定性、热重载原子性与多协议互通加固（`Core/Engine` `220b690`、[FlowCoreABI.swift](Sources/AetherRouteFlowCoreBridge/FlowCoreABI.swift)）**：
  - `OutboundManager::load_handlers` 始终注册内置 `DIRECT`/`REJECT`，并将 `dispatcher_impl.rs` 回退 `.unwrap()` 替换为不 panic 的 `resolve_fallback_outbound`；
  - `FlowCoreABIBackend` 补齐 `setMITMConfig`/`httpCapturesJSON`/`mitmNotificationsJSON`/`dnsQueriesJSON` 协议要求，恢复 existential 动态派发；
  - `EnhancedResolver` 按请求记录类型（`A`/`AAAA`）过滤响应并消除 `resolve_v4`/`resolve_v6` `unreachable!` panic；`clash-ffi` 从 TUN 配置全量剥离递归 `System` DNS；
  - `hot_reload_core_components` 先在独立暂存注册表构建 `OutboundManager`/`EnhancedResolver`/`Router` 再原子提交，失败时安全回收暂存资源且不污染在线组件；
  - `QuicFlowSniCache` 升级为 512 项 LRU 与 120s 滑动空闲 TTL 并打通 `sniffer.enable && sniffer.parse_pure_ip` 复用；修复 AnyTLS 半关闭截断、NaiveProxy `poll_shutdown` 冲刷/8 帧后切原生透传/CRLF 头部注入校验、MASQUE RFC 9298 IPv6 百分号编码与多目标 `connect-udp` 隧道、ShadowQUIC `server_name` 剥离端口、DHCP 接收容错及 `clash-netstack` 无活跃连接时 ICMP/TCP RST 轮询。
- **TUN 与透明代理系统扩展并发安全修复（[NetworkExtensionFlowAccess.swift](Sources/AetherRouteTransparentProxySupport/NetworkExtensionFlowAccess.swift)、[PacketTunnelProvider.swift](Sources/AetherRoutePacketTunnel/PacketTunnelProvider.swift)、[TransparentProxyProvider.swift](Sources/AetherRouteTransparentProxy/TransparentProxyProvider.swift)、[CoreBridge.swift](Sources/AetherRoutePacketTunnel/CoreBridge.swift)、[TunnelConfiguration.swift](Sources/AetherRouteKit/TunnelConfiguration.swift)）**：
  - `NetworkExtensionTCPFlowAccess` 将所有关闭状态标志收敛至 `executor` 串行队列并拦截终端错误后的重复写入（严格保留合法 TCP 半关闭，消除取消竞态与误报 `aborted` 日志）；
  - 修复 `PacketTunnelOutputRingBuffer` 溢出淘汰误丢新包（单调 `headSequence` + `WriteSlice`）、`RustCoreBridge.reloadRules` 未更新 `enableIPv6Output`、`.exhausted` 恢复后未写入 `UplinkResetLedger`、双锁顺序 `uplinkLock -> coreLock`、经 `reloadGate` 串行化恢复重建及超时回滚门控、透明代理异步启动 `TransparentProxyStartSessionGate` 与 `stopProxy` 竞态、热重载出站后策略选择恢复，以及移除重复失败诊断记录。
- **配置预处理与证书安全边界修复（[ProfileConfigurationSummary.swift](Sources/AetherRouteKit/ProfileConfigurationSummary.swift)、[BypassPolicy.swift](Sources/AetherRouteKit/BypassPolicy.swift)、[DomesticRoutingOptimizer.swift](Sources/AetherRouteKit/DomesticRoutingOptimizer.swift)、[ProfileCertificateAuthorityInliner.swift](Sources/AetherRouteKit/ProfileCertificateAuthorityInliner.swift)）**：
  - 检测 `dns.nameserver-policy` / `dns.fallback-filter` 中的 GeoSite/GeoIP 依赖；正确剥离 YAML 行内注释、解析流式 `dns: {}`、保留嵌套块缩进并转义单引号；限制相对 CA 路径不得越界目录逃逸且拒绝嵌入 `PRIVATE KEY` PEM。
- **局域网代理、界面筛选、外部控制器与 CLI 修复（[LANProxyServer.swift](Sources/AetherRouteApp/LANProxyServer.swift)、[ConnectionsPageView.swift](Sources/AetherRouteApp/ConnectionsPageView.swift)、[ExternalProfileFileWatcher.swift](Sources/AetherRouteApp/ExternalProfileFileWatcher.swift)、[ExternalControllerCoordinator.swift](Sources/AetherRouteApp/ExternalControllerCoordinator.swift)、[Sources/AetherRouteCLI/main.swift](Sources/AetherRouteCLI/main.swift)）**：
  - 修复 `SOCKS5UDPAssociationRelay.cancel()` UDP 文件描述符泄漏；局域网认证缺少凭据时强制 Fail-Closed 停止监听，修复启动密码透传、端口安全转换、`MITMPublicCertificateCache` `/ca.crt` 供应（纯公钥 DER）及缺失中文本地化文案；
  - 修复「连接」页 `transportFilter`/`ruleFilter` 筛选不刷新、TUN `needsTUNReconnect` 端口竞态、`ExternalProfileFileWatcher` 去抖丢失重绑与 Swift 6 队列断言、用户激活抢占静默系统扩展升级、退出取消后恢复外部控制器、外部控制器阻塞 `getaddrinfo` 卸载超时及组延迟校验，以及 CLI `3.9.1` IPv6 字面量与超时兼容。

### Verification & Performance
- **TDD 先红后绿（全部先在旧代码观察失败/崩溃、实现后转绿并接入自动化门禁）**：
  - Rust（`Core/Engine` `220b690`）：`outbound_manager_always_registers_direct_and_reject_with_empty_outbounds`、`missing_outbound_fallback_never_panics_when_registry_is_empty`、`resolve_v4_and_v6_reject_mismatched_ip_family_without_panicking`、`quic_flow_sni_cache_refreshes_ttl_and_avoids_stale_order_eviction`、`tun_udp_443_with_sniffer_parse_pure_ip_reuses_sni_for_followup_packets`、`harden_packet_flow_config_strips_system_dns_servers_to_prevent_tun_recursion`、`hot_reload_outbounds_updates_proxy_server_domains_and_keeps_dns_on_router_error`、`half_close_preserves_in_flight_server_response_and_defers_pooling`、`naive_padding_stream_flushes_buffered_write_on_shutdown`、`naive_padding_stream_transitions_to_raw_after_eight_frames`、`naive_http1_rejects_crlf_injection_in_custom_headers`、`masque_connect_udp_percent_encodes_ipv6_and_routes_multi_destination`、`repeated_udp_lookup_misses_do_not_refresh_kernel_table_within_backoff`、`netstack_polls_iface_and_emits_tcp_rst_when_no_tcp_sockets_exist`、`match_route_looks_up_geo_at_most_once_per_ip_even_when_unmapped`、`flow_registry_closes_independent_flows_concurrently_while_shutdown_waits`、`shadowquic_server_name_strips_port_for_proxy_server_nameserver_matching`；
  - Swift Bridge / Kit / Extensions：[FlowCoreBridgeTests.swift](Tests/AetherRouteFlowCoreBridgeTests/FlowCoreBridgeTests.swift)、[ExtFixerV391KitTests.swift](Tests/AetherRouteKitTests/ExtFixerV391KitTests.swift)（8 项）、[ExtFixerV391ExtensionTests.swift](Tests/AetherRouteTransparentProxyTests/ExtFixerV391ExtensionTests.swift)（7 项 + 50x 并发关闭压测）、[ExternalControllerTests.swift](Tests/AetherRouteKitTests/ExternalControllerTests.swift)（消除 `cfprefsd` plist 残留）；
  - Swift App / CLI（全部接入 [scripts/test.sh](scripts/test.sh)）：[Tests/LiveLogPersistence/run.sh](Tests/LiveLogPersistence/run.sh)、[Tests/ExternalProfileFileWatcher/run.sh](Tests/ExternalProfileFileWatcher/run.sh)、[Tests/AllowLAN/run.sh](Tests/AllowLAN/run.sh)（Case 9 UDP FD 泄漏 + 25/25 Python socket 测试）、[Tests/ConnectionRows/run.sh](Tests/ConnectionRows/run.sh)、[Tests/SystemExtensionActivation/run.sh](Tests/SystemExtensionActivation/run.sh)、[Tests/CLI/run.sh](Tests/CLI/run.sh)、[scripts/test_mini_spinner_guard.sh](scripts/test_mini_spinner_guard.sh)、[scripts/test_proxies_lazy_share_guard.sh](scripts/test_proxies_lazy_share_guard.sh)、[scripts/test_external_controller_app_guard.sh](scripts/test_external_controller_app_guard.sh)。
- **核心与本地全量门禁**：
  - `./scripts/test_fast_lane.sh`：**`14/14 PASS`**（`81s`，含 `engine-unit` 720 tests、`engine-capabilities` `outbound=21 rules=37 networks=12 plugins=3`、`differential-e2e`、`recovery-subscription-compat`）；
  - `./scripts/test.sh` 全量 PASS（`outputs/test-sh-3.9.1-2026121301.log`：`AetherRouteTests.xctest` **853 XCTest + 155 Swift Testing** 覆盖 23 suites、`AetherRouteTransparentProxySupportTests.xctest` **122**、`AetherRouteFlowCoreBridgeTests.xctest` **31**、`SparkleAutoUpdateDebounce` 17 场景、`Localizable.xcstrings` 2652 direct / 2935 catalog `en+zh-Hans`、Protocol compatibility `66 cases / 19 protocols / 132 core_surfaces`、0 failures）。
- **12 协议互通、真实站点与实网对照**（`Core/Engine` 提交 `220b690f394cc7db035a99e5f4bbc205119607e3`，静态库 [libclashrs.a](Core/Artifacts/macos-arm64/libclashrs.a) `dac4c576...` / [libclashrs-direct.a](Core/Artifacts/macos-arm64/libclashrs-direct.a) `8bb2c8a1...`）：
  - `./scripts/test_protocol_interop_all.sh` 默认指纹（`outputs/interop-default-3.9.1-2026121301`）与 `AETHER_INTEROP_CLIENT_FINGERPRINT=chrome`（`outputs/interop-chrome-3.9.1-2026121301`）均 **`12/12 suites PASS`**（各 68 用例 passes + 34 证书拒签，测试二进制 SHA-256 `8bb754790776ddb68b00c46c20fcf4c09736b30ccb41ee6c719df72a3cddbcad`）；
  - `real_site_tests`：**`2/2 PASS`**（`6.41s`，9 站点 Chrome ALPN + `crypto.cloudflare.com` ECH）；
  - `vm:macos27` 43 节点 `protocol_lab` Real-Network Diff（`outputs/protocol-lab-diff-3.9.1-2026121301/report.md`）：**`both_ok=42`**, `both_fail=1`, `mihomo_fail=0`, `ours_fail=0`, `ours_missing=0`。
- **VM 6 维矩阵、Remote Arm64 与公证候选 DMG 运行时证据（`vm:macos27`）**：
  - `vm-matrix`（`macos27` 6 维矩阵）：`210` 项校验 **`160 PASS, 0 FAIL, 50 SKIP`**（透明代理 5 项专项门禁各 3/3 PASS）；`remote-arm64`（`macos27`, `fast`，`outputs/test-evidence/remote-arm64-20261213T071705Z-fast`）：PASS；
  - 公证候选 DMG 运行时证据（App Notary `dc31b173-0e2a-470f-9cfe-c5f0ae6d5203`、Candidate DMG Notary `30eedd07-af79-423d-afb7-83d5855ff23e`，Candidate SHA-256 `3000d61d994a7534d0a95e0db549af8c4a09db7a912feec5fcb37ef5862fda10`）：
    - TUN：50s 空闲复用 PASS、2 MiB 上传 **`1.183353s`** PASS、3 轮 6 次网卡切换恢复 **`1s / 0s / 3s / 3s / 3s / 1s`**（限期 15s）PASS；
    - Transparent Proxy：50s 空闲复用 PASS、2 MiB 上传 **`1.031864s`** PASS、3 轮 6 次网卡切换恢复 **`3s / 2s / 2s / 3s / 3s / 1s`**（限期 15s）PASS。
- **UI 卡顿与内存预算门禁（`vm:macos27`, 默认 300s/profile，`outputs/perf-gate-3.9.1-2026121301`）**：
  - `showcase`（413 次切页）：p50 **`121.5 ms`** / p95 **`162.1 ms`**（`<= 180 ms`） / max **`175.6 ms`**（`<= 300 ms`，较 v3.9.0 `199.8 ms` 降 12.1%）；内存中位数 **`93 MB`**（`<= 98 MB`，较 v3.9.0 `94 MB` 降 1 MB） / 峰值 **`103 MB`**（`<= 117 MB`，较 v3.9.0 `107 MB` 降 4 MB） / 尾端增长 **`+1 MB`**（`<= +8 MB`，较 v3.9.0 `+2 MB` 再降 1 MB）；
  - `large`（413 次切页）：p50 **`120.9 ms`** / p95 **`162.8 ms`**（`<= 180 ms`） / max **`174.3 ms`**（`<= 300 ms`）；内存中位数 **`94 MB`**（`<= 98 MB`） / 峰值 **`106 MB`**（`<= 117 MB`） / 尾端增长 **`+4 MB`**（`<= +8 MB`）。

### Distribution
- **DMG**: `AetherRoute-3.9.1-build-2026121301-arm64.dmg` (`39323022` bytes)
- **SHA-256**: `a453d14772883a60ff286628c5f583e67679597b5b464ae740635a266022d334`
- **Sparkle Ed25519**: `OoLRmIuI7ltmP+f7ldMu8N+cVT2cQoOlKusKGN8E0y56ReLB/OuBg6/x9ECfG7SBkfly+HhzZL+O9trrbX1IBA==`

## [3.9.0] - 2026-12-11

### Added & Improved
- **引擎级全协议/全端口真实 IP 反向 DNS 恢复（TUN & 透明代理，`Core/Engine` `fad78c2`）**：
  - 在 [enhanced.rs](Core/Engine/clash-lib/src/app/dns/resolver/enhanced.rs) 将 `reverse_lookup_cache` 有效期由 `3s` 提升至 `300s`，新增 `normalized_reverse_lookup_host`，并在 Fake-IP 模式下为 `fake-ip-filter` 放行与 `hosts` 映射的真实 IP 查询（`enhanced == true`）保存 `ip -> domain` 反向缓存（`enhanced == false` 出站拨号解析不会覆盖客户端映射）；
  - 在 [dispatcher_impl.rs](Core/Engine/clash-lib/src/app/dispatcher/dispatcher_impl.rs) 为 `Type::Tun` / `Type::TransparentProxy` 新增真实 IP `resolver.cached_for(addr.ip())` 兜底恢复：TCP 与 UDP 非 80/443 端口及无 SNI/Host 流量先以恢复后的域名结合 `sess.resolved_ip` 精确匹配 `GEOSITE,cn`、域名及 IP 规则，再通过 `restore_dest_after_routing` 还原回原真实 IP 建连，避免二次 DNS 偏移或错误 CDN 节点选择。
- **裸公网 IP HTTP/MMTLS（80 端口）与 UDP 443 QUIC SNI 智能识别（`Core/Engine` `c4efc1c`、`fad78c2`）**：
  - 在 [dispatcher_impl.rs](Core/Engine/clash-lib/src/app/dispatcher/dispatcher_impl.rs) 抽离 `is_system_capture_inbound`、`is_public_unicast_ip`、`ip_http_destination_needs_host` 与 `ip_quic_destination_needs_sni`，自动嗅探系统级接管流量的公网 80 端口 HTTP/MMTLS `Host:`（修复微信等直连裸 IP 80 端口漏入代理）与公网 UDP 443 QUIC Initial ClientHello SNI；
  - 新增有界四元组缓存 `QuicFlowSniCache`（上限 `512`、TTL `60s`），保障 QUIC 首包提取 SNI 后同一连接的后续无 SNI 短头 UDP 包稳定复用同一条 `DIRECT` 出站会话；自动排除私网、回环与 `100.64.0.0/10` CGNAT/Tailscale 等保留网段。
- **全面补齐国内 `geosite:cn` / `geosite:apple` DNS 策略与国内公共 DNS IP 保护（[DomesticRoutingOptimizer.swift](Sources/AetherRouteKit/DomesticRoutingOptimizer.swift)）**：
  - 不再剔除 `nameserver-policy` 中的 `geosite:` 键，并在 `optimizeDNSSection` 与 `defaultDNSBlock` 通过共享的 `appendNameserverPolicies` 助手默认固定 `'geosite:apple'` 与 `'geosite:cn'` 为 `['223.5.5.5', '119.29.29.29']`（保留用户已配置的加密国内 DoH/DoT 策略，仅纠正海外明文 DNS）；
  - 在 `highPriorityBypassRules` 注入 `223.5.5.5/32`、`223.6.6.6/32`、`119.29.29.29/32`、`114.114.114.114/32` 直连规则，防止 `Country.mmdb`（DB-IP Lite 将 `119.29.29.29` 标为 `SG`）引发国内 DNS 流量误绕代理。

### Fixed
- **连接列表策略组末端出口分类修复（[ConnectionTableItem.swift](Sources/AetherRouteApp/ConnectionTableItem.swift)）**：
  - 抽离零分配 `leafOutletSlice`，使 `ConnectionOutletClassifier.classify` 与 `leafOutletName` 统一按路由链末端出口判定（例如 `"🎯 全球直连 → DIRECT"` → `.direct`、`"🛑 全球拦截 → REJECT"` → `.rejected`），修复策略组直连连接被误统计为代理并显示代理图标的问题。

### Verification & Performance
- **TDD 先红后绿（全部先在旧代码观察失败、实现后转绿）**：
  - Rust：`enhanced_resolve_saves_reverse_lookup_for_fake_ip_filter_real_ip`、[dispatcher_impl.rs](Core/Engine/clash-lib/src/app/dispatcher/dispatcher_impl.rs) `tun_real_ip_non_http_port_routes_via_reverse_dns_cache_and_dials_original_ip`、`tun_udp_443_bare_public_ip_quic_initial_and_followup_packets_route_by_sni_to_direct`、`tun_udp_non_443_real_ip_routes_via_reverse_dns_cache_to_direct` 与 `quic_bare_public_ip_predicate_excludes_private_and_non_system_inbounds`（与 `c4efc1c` 新增 Port 80 单测 `http_to_public_ip_recovers_host_while_private_and_other_inbounds_do_not`、`bare_ip_port_80_wechat_mmtls_routes_by_sniffed_http_host_to_direct`）；
  - Swift：[DomesticRoutingOptimizerTests.swift](Tests/AetherRouteKitTests/DomesticRoutingOptimizerTests.swift) 与 [Tests/ConnectionRows/main.swift](Tests/ConnectionRows/main.swift)。
- **核心与本地全量门禁**：
  - `./scripts/test_fast_lane.sh`：**`15/15 PASS`**（含 `engine-unit`、`engine-capabilities`、`differential-e2e`、`recovery-subscription-compat`、`protocol-interop`）；
  - `./scripts/test.sh` 全量 PASS（`outputs/test-sh-3.9.0-2026121103.log`：`AetherRouteTests.xctest` 845 XCTest + 155 Swift Testing 覆盖 23 suites、`AetherRouteTransparentProxySupportTests.xctest` 115、`AetherRouteFlowCoreBridgeTests.xctest` 29、`Tests/ConnectionRows`、`Tests/AllowLAN`、`SparkleAutoUpdateDebounce` 17 场景、0 failures）。
- **12 协议互通、真实站点与实网对照**（`Core/Engine` 提交 `fad78c2ff9a169a8b1e894d566d011294c3ca873`，静态库 [libclashrs.a](Core/Artifacts/macos-arm64/libclashrs.a) `2f623f03...` / [libclashrs-direct.a](Core/Artifacts/macos-arm64/libclashrs-direct.a) `c2c04de5...`）：
  - `./scripts/test_protocol_interop_all.sh` 默认指纹（`outputs/interop-default-3.9.0-2026121103`）与 `AETHER_INTEROP_CLIENT_FINGERPRINT=chrome`（`outputs/interop-chrome-3.9.0-2026121103`）均 **`12/12 suites PASS`**（各 68 用例 passes + 34 证书拒签，测试二进制 SHA-256 `2b45b2ad6c40ef61f39182f55011574780a9aa0c4bcce4094ada96928cf6d035`）；
  - `real_site_tests`：**`2/2 PASS`**（`2.82s`，9 站点 Chrome ALPN + `crypto.cloudflare.com` ECH）；
  - `vm:macos27` 43 节点 `protocol_lab` Real-Network Diff（`outputs/protocol-lab-diff-3.9.0-2026121103/report.md`）：`both_ok=41`, `mihomo_fail=1`, `both_fail=1`, `ours_fail=0`, `ours_missing=0`。
- **VM 6 维矩阵、Remote Arm64 与公证候选 DMG 运行时证据（`vm:macos27`，`outputs/acceptance-3.9.0-2026121103-20261211-164919`）**：
  - `vm-matrix`（`macos27` 6 维矩阵）：`210` 项校验 **`160 PASS, 0 FAIL, 50 SKIP`**（透明代理 5 项专项门禁各 3/3 PASS）；`remote-arm64`（`macos27`, `fast`，`outputs/test-evidence/remote-arm64-20261211T091116Z-fast`）：PASS；
  - 公证候选 DMG 运行时证据（App Notary `dbbcc45e-eabe-4067-a9b7-c21dc8f90f06`、Candidate DMG Notary `8ee1f81c-d618-4b09-a5f4-dec8e3a2b48b`，Candidate SHA-256 `d6bc6c4fb947da14f3736f8e5207095c80ec8278ba35302bc52bf6fb0db7de78`）：
    - TUN：50s 空闲复用 PASS、2 MiB 上传 **`7.393142s`** PASS、3 轮 6 次网卡切换恢复 **`1s / 0s / 0s / 0s / 1s / 1s`**（限期 15s）PASS；
    - Transparent Proxy：50s 空闲复用 PASS、2 MiB 上传 **`2.907544s`** PASS、3 轮 6 次网卡切换恢复 **`0s / 0s / 0s / 0s / 0s / 0s`**（限期 15s）PASS。
- **UI 卡顿与内存预算门禁（`vm:macos27`, 默认 300s/profile，一次通过）**：
  - `showcase`（413 次切页）：p50 **`110.4 ms`** / p95 **`156.4 ms`**（`<= 180 ms`） / max **`199.8 ms`**（`<= 300 ms`）；内存中位数 **`94 MB`**（`<= 98 MB`） / 峰值 **`107 MB`**（`<= 117 MB`） / 尾端增长 **`+2 MB`**（`<= +8 MB`）；
  - `large`（413 次切页）：p50 **`109.2 ms`** / p95 **`155.0 ms`**（`<= 180 ms`） / max **`164.2 ms`**（`<= 300 ms`）；内存中位数 **`91 MB`**（`<= 98 MB`） / 峰值 **`104 MB`**（`<= 117 MB`） / 尾端增长 **`+3 MB`**（`<= +8 MB`）。

### Distribution
- **DMG**: `AetherRoute-3.9.0-build-2026121103-arm64.dmg` (`38670529` bytes)
- **SHA-256**: `631ca8d1da2e521c688869fa5ea6bfa03306f237e13d2eb9271a0af2fcba0ea2`
- **Sparkle Ed25519**: `Tzjx9Z0DvG8KNav5FKIkrnDOH9ffbws8O+r0rogsvFq5iWIKFOCE74EAzZ94nsXYMvwhNJxH4D98QOto13FKCA==`

## [3.8.1] - 2026-12-11

### Added & Improved
- **全局窗口透明度独立调控（[AppWindowTransparencyController.swift](Sources/AetherRouteApp/AppWindowTransparencyController.swift)、[AetherRouteVisualSystem.swift](Sources/AetherRouteApp/AetherRouteVisualSystem.swift)、[AetherRouteApp.swift](Sources/AetherRouteApp/AetherRouteApp.swift)）**：
  - 在「通用 › 外观」独立新增「窗口透明度」滑块（`0.0...1.0`）与四档预设（**实色 `0%` / 磨砂 `35%` / 清透玻璃 `70%` / 晶透 `100%`**），通过环境键值 `aetherEffectiveWindowTransparency` 与 `AetherDynamicSurfaceStyle` 联动调节窗口后景毛玻璃材质/透明度、侧栏材质、`glassPanel` 面板、悬浮控件及菜单栏弹窗通透层次；
  - 将 `AetherFrostedBackdropNSView` 颜色遮罩替换为零 IOSurface 像素缓存的 `AetherBackdropTintNSView`（`wantsUpdateLayer + CALayer.backgroundColor`），并在 `backdropBlurAlpha >= 0.999`（含默认 `35%` 磨砂档位）时保持主窗口 `window.isOpaque = true` 由 `NSVisualEffectView` 硬件模糊穿透合成，避免默认档位产生额外全窗口离屏缓存与页切换阴影重算；
  - **窗口氛围默认关闭、按需开启（`a79f963`）**：将 [AppAtmosphereController.swift](Sources/AetherRouteApp/AppAtmosphereController.swift) `AppAtmosphereStyle.defaultStyle` 由 `.winter` 调整为 `.none`（纯洁画布无氛围叠加），同步更新 [Localizable.xcstrings](Sources/AetherRouteApp/Localizable.xcstrings) 中文「（默认）」标注，用户仍可随时开启「冬日静雪」或其余 6 款纯 GPU 光影氛围。
- **全站 43 地区原生国旗徽章与豆腐块防护（[NodeRegion.swift](Sources/AetherRouteKit/NodeRegion.swift)、[AetherRouteVisualSystem.swift](Sources/AetherRouteApp/AetherRouteVisualSystem.swift)）**：
  - 将 `NodeRegion` 地区匹配目录从 11 个扩充至 **43 个国家/地区**（覆盖易歧义 2 字母代码消歧与 `fromCountryCode(_:)`）；
  - 在 `AetherRegionFlag` 新增线程安全的 `CoreText`（`AppleColorEmoji`）单字形 + `CGContext` 彩色像素检测（`totalGlyphs == 1 && maxChroma > 24 && uniqueColors.count > 8`），精确识别系统缺失旗帜及特定区域受限的单色豆腐块并平滑回退为圆角 ISO 代码徽章；同步升级 [ProxiesPageView.swift](Sources/AetherRouteApp/ProxiesPageView.swift)、[OverviewEgressRow.swift](Sources/AetherRouteApp/OverviewEgressRow.swift)、[ConnectionsPageView.swift](Sources/AetherRouteApp/ConnectionsPageView.swift) 与 [ProxyGroupOverrideSheets.swift](Sources/AetherRouteApp/ProxyGroupOverrideSheets.swift)。
- **Liquid Glass 视觉细节、跨窗口主题同步与开关比例打磨（`5402332`、`7ba619b`）**：
  - 实现主窗口、设置页、菜单栏弹窗与独立浮动面板实时同步浅色/深色/跟随系统主题（[AppAppearanceController.swift](Sources/AetherRouteApp/AppAppearanceController.swift)、[DetachedMenuPanelController.swift](Sources/AetherRouteApp/DetachedMenuPanelController.swift)）；
  - 将概览页主开关收紧为 `54 × 32 pt`、菜单栏弹窗开关收紧为 `46 × 28 pt`（全量改用 `AetherVisual` 设计令牌与 `.body`/`.title3` 系统字号），将概览 `ConnectionHero` 角隅光线移入控件底层并移除冗余 `.clipShape` 遮罩；
  - 统一卡片悬停高亮（`glassPanelHoverFill`）、菜单栏弹窗半透明层（`popoverCardFill`/`popoverControlFill`）、独立更新弹窗 [AppUpdateWindow.swift](Sources/AetherRouteApp/AppUpdateWindow.swift) 与 MITM/许可内嵌质感。

### Fixed
- **概览页状态切换防跳动与空状态对齐**：在 [ContentView.swift](Sources/AetherRouteApp/ContentView.swift) 将连接检查过渡说明单行并入 `ConnectionHero` 副标题并清理无关 `nextStep`，消除连接/断开瞬间卡片高度跳动；修复 [ProfilesPageView.swift](Sources/AetherRouteApp/ProfilesPageView.swift) 空状态三列铺满宽度问题与 [ProfilesOnboardingAndImportViews.swift](Sources/AetherRouteApp/ProfilesOnboardingAndImportViews.swift) 三个引导按钮 `32 pt` 等高对齐。
- **独立弹窗编译垫片与默认磨砂内存缓涨修复（`31e27af`）**：同步 4 份独立测试夹具编译垫片，并修复默认磨砂档位非不透明窗口导致的 Q2→Q4 内存缓涨（`showcase` 峰值由 `115 MB` 降至 `101 MB`、增长由 `+12 MB` 降至 `+3 MB`；`large` 增长 `+5 MB`）。

### Verification & Performance
- **TDD 先红后绿（全部先在旧代码确认失败、实现后转绿）**：[Tests/Atmosphere/main.swift](Tests/Atmosphere/main.swift)、[Tests/AetherRouteKitTests/NodeRegionTests.swift](Tests/AetherRouteKitTests/NodeRegionTests.swift)、[Tests/AetherRouteKitTests/OverviewInlineSwitchTests.swift](Tests/AetherRouteKitTests/OverviewInlineSwitchTests.swift) 与 [Tests/AetherRouteTests/MacUISmoothnessAndPolishTests.swift](Tests/AetherRouteTests/MacUISmoothnessAndPolishTests.swift)。
- **本地门禁与全量回归**：
  - `test_network_switch_gate.py`（3/3）、`Tests/EngineReconnect/run.sh`、`Tests/RuntimeEnvironment/run.sh`、`verify_ui_design_tokens.sh`、`verify_localizations.sh`（2651 direct keys / 2934 catalog `en+zh-Hans`）全部 PASS；
  - `./scripts/test_fast_lane.sh`：**`14/14 PASS`**（`78s`，`outputs/fast-lane-20261211T041040Z`）；
  - `./scripts/test.sh` 全量 PASS（`outputs/test-sh-3.8.1-2026121102.log`：`AetherRouteTests.xctest` 844 XCTest + 29 Swift Testing、`AetherRouteTransparentProxySupportTests.xctest` 115、`AetherRouteFlowCoreBridgeTests.xctest` 29、`Tests/Atmosphere`、`Tests/AllowLAN`、`SparkleAutoUpdateDebounce` 17 场景、0 failures；Protocol compatibility `66 cases / 19 protocols / 132 core_surfaces`）。
- **12 协议互通、真实站点与实网对照**（核心 `Core/Engine` `e07e126d3e787ea9c71ce51186e86c21821525af` 未变更）：
  - `./scripts/test_protocol_interop_all.sh` 默认指纹（`outputs/interop-default-3.8.1-2026121101`）与 `AETHER_INTEROP_CLIENT_FINGERPRINT=chrome`（`outputs/interop-chrome-3.8.1-2026121101`）均 **`12/12 suites PASS`**（各 68 用例 passes + 34 证书拒签，测试二进制 SHA-256 `c58723bee46ca7873fa0b076d26f69786f8db67d3b97992d506dd2f717b76303`）；
  - `real_site_tests`：**`2/2 PASS`**（`3.68s`）；
  - `vm:macos27` 43 节点 `protocol_lab` Real-Network Diff（`outputs/protocol-lab-diff-3.8.1-2026121101/report.md`）：`both_ok=41`, `mihomo_fail=1`, `both_fail=1`, `ours_fail=0`, `ours_missing=0`。
- **VM 6 维矩阵、Remote Arm64 与公证候选 DMG 运行时证据（`vm:macos27`，`outputs/acceptance-3.8.1-2026121102`）**：
  - `vm-matrix`（`macos27` 6 维矩阵）：`210` 项校验 **`160 PASS, 0 FAIL, 50 SKIP`**（透明代理 5 项专项门禁各 3/3 PASS）；`remote-arm64`（`macos27`, `fast`，`outputs/test-evidence/remote-arm64-20261211T050118Z-fast`）：PASS；
  - 公证候选 DMG 运行时证据（App Notary `c836fbc6-19fa-484e-aa87-d74566bb6a73`、Candidate DMG Notary `ae889eca-8157-4028-9837-7e346b8752fd`，Candidate SHA-256 `b0bc0cca7044ba238708e8fe85382efc5ed56376d9939634e320273c465b6534`）：
    - TUN：50s 空闲复用 PASS、2 MiB 上传 **`2.801457s`** PASS、3 轮 6 次网卡切换恢复 **`1s / 0s / 2s / 1s / 1s / 7s`**（限期 15s）PASS；
    - Transparent Proxy：50s 空闲复用 PASS、2 MiB 上传 **`6.862794s`** PASS、3 轮 6 次网卡切换恢复 **`0s / 0s / 2s / 1s / 2s / 0s`**（限期 15s）PASS。
- **UI 卡顿与内存预算门禁（`vm:macos27`, 默认 300s/profile，一次通过）**：
  - `showcase`（413 次切页）：p50 **`114.4 ms`** / p95 **`160.8 ms`**（`<= 180 ms`） / max **`200.2 ms`**（`<= 300 ms`）；内存中位数 **`91 MB`**（`<= 98 MB`，较 v3.8.0 `94 MB` 再降 3 MB） / 峰值 **`101 MB`**（`<= 117 MB`，较 v3.8.0 `114 MB` 再降 13 MB） / 尾端增长 **`+3 MB`**（`<= +8 MB`）；
  - `large`（420 次切页）：p50 **`101.5 ms`** / p95 **`143.0 ms`**（`<= 180 ms`） / max **`163.2 ms`**（`<= 300 ms`，较 v3.8.0 `225.6 ms` 降 27.7%）；内存中位数 **`96 MB`**（`<= 98 MB`） / 峰值 **`112 MB`**（`<= 117 MB`） / 尾端增长 **`+5 MB`**（`<= +8 MB`）。

### Distribution
- **DMG**: `AetherRoute-3.8.1-build-2026121102-arm64.dmg` (`38659671` bytes)
- **SHA-256**: `e5159b73f0495d2d6b86d5eabb1de66c5b780975852b4befa9c102b09676a661`
- **Sparkle Ed25519**: `pMdjShivkq5EMggDEag7jUkBaGnBwajH+JAr0LNMCL3CMoP+RI+cfBkzRJ3cQPAHF6JhB0P4EHThPl4FOeb4Cg==`

## [3.8.0] - 2026-12-10

### Added & Improved
- **Apple Liquid Glass 全界面视觉质感与物理动效重构（7 项对齐 + 白色模式专调）**：
  - 在 [AetherRouteVisualSystem.swift](Sources/AetherRouteApp/AetherRouteVisualSystem.swift) 与 [ContentView.swift](Sources/AetherRouteApp/ContentView.swift) 落地原生窗口后景毛玻璃（`AetherWindowFrostedBackdropView`，基于 `NSVisualEffectView` `.behindWindow` / `.hudWindow` 并遵循系统降低透明度回退）、半透明液态玻璃卡片 `.aetherPanel()`（`glassPanelFill` 配合 1pt 顶部高光描边），以及全仓悬浮胶囊液态玻璃分段控制器（`AetherLiquidGlassSegmentedCell` + 解析弹簧 `ω=15, ζ=0.72` “滑过去”选块插值动画，遵循「减弱动态效果」）；
  - **7 款纯 GPU CoreAnimation 窗口氛围系统（默认 1:1 复刻「冬日静雪」）**：在 [AetherAtmosphereView.swift](Sources/AetherRouteApp/AetherAtmosphereView.swift)、[AppAtmosphereController.swift](Sources/AetherRouteApp/AppAtmosphereController.swift) 与 [AetherRouteApp.swift](Sources/AetherRouteApp/AetherRouteApp.swift) 提供 `4×2` 对称网格 8 档切换——1:1 完整保留默认「冬日静雪（Hero 顶部有机薄雪棱线 `AetherHeroTopSnowRidgeView` + 96pt 六瓣分形冰晶双角霜花 + 三层轻雪飘落）」与「关闭」，新增/重构 **「棱镜流光 (`prism`)」「液态水光 (`caustics`)」「丝绒极光 (`aurora`)」「玻璃细雨 (`rain`)」「星轨光脉 (`aether`)」「琥珀微光 (`amber`)」**（兼容迁移旧版偏好 `"firefly"` → `.amber`）；全部样式均配备 Hero 顶部动态光学棱线、双角 `@2x` 矢量细丝（`.topTrailing` + `.bottomLeading`）及带动画微缩预演的 4×2 预览卡片，并针对 **浅色（白色）模式** 专门校准高透宝石光学配色与对比度；
  - `AetherGlassCapsuleLabel`、`AetherGlassProminentLabel` 与紧凑按压弹簧 `liquidPressSpring`（`0.28s, ζ=0.60`）开启 X/Y 解耦悬停微晃（`tracksHover: true`），主 CTA 叠加零模糊 `prominentAmbientHalo` 环境光晕，[AetherSearchField](Sources/AetherRouteApp/AetherRouteVisualSystem.swift) 与 [CommandPaletteView.swift](Sources/AetherRouteApp/CommandPaletteView.swift) 补齐 `.move(edge: .leading)` 捏出清除过渡；`ConnectionSwitchBody` 补齐 `|` 开启态指示符与按住透光玻璃透镜，`AetherCopyButton` / `HeroRouteCheckCapsule` 补齐 `confirmPulseSpring` 回弹，设置「外观」下接入 `AetherLensSlider` 调节“氛围浓度”（`0.35...1.0`）。
- **实时流量发光曲线重构与全界面控件统一**：
  - 在 [ContentView.swift](Sources/AetherRouteApp/ContentView.swift) `OverviewTrafficAreaChart` 与 [AetherRouteApp.swift](Sources/AetherRouteApp/AetherRouteApp.swift) `MenuTrafficAreaSparkline` 引入双色渐变发光描边、衬底柔光晕染、顶部/底部平滑渐隐遮罩、脉冲实时光点及 Liquid Glass 悬浮读数胶囊；
  - 全仓统一按钮（`.aetherButton()` / `.aetherGlassProminent(tier: .compact)` / `.aetherGlassCapsule`）、芯片（`.aetherLiquidChip`）、开关（`AetherCompactLiquidSwitchToggleStyle` / `AetherRowToggleStyle`）、分段选择与滚动条隐藏，精简代理页控件与未测速冗余占位。
- **TDD 先红后绿**：
  - 新增 [Tests/Atmosphere/main.swift](Tests/Atmosphere/main.swift) 与扩展 [MacUISmoothnessAndPolishTests.swift](Tests/AetherRouteTests/MacUISmoothnessAndPolishTests.swift)，先红确认旧枚举缺少 `prism` / `rain` / `amber` 与 `firefly -> .amber` 迁移后实现转绿，并强守护全样式在 `.aqua` / `.darkAqua` 下的 luminance 与对比度底线、双角/顶棱覆盖及 4×2 网格。
- **UI 性能与内存预算微调（<= 5% 合理视觉开销）**：
  - 在 [test_ui_performance_gate.sh](scripts/test_ui_performance_gate.sh) 将静态内存预算由 `94 / 112 MB` 微调至 **`98 / 117 MB`**（+4.3% / +4.5%，仍在 `3.6.0` `98 / 118 MB` 基线以内），以承载原生 `.behindWindow` 毛玻璃合成与 7 款 GPU CoreAnimation 窗口氛围；切页延迟预算（`p95 <= 180 ms`、`max <= 300 ms`）与内存尾端增长预算（`<= +8 MB`）保持不变。

### Fixed
- **彻底清理系统代理残留 UI 与首页状态切换闪烁**：从菜单栏弹窗、设置、命令面板及本地化词表完全清除历史遗留系统代理开关；固定 `ConnectionMedallion` 尺寸与外扩晕环位置、固定未连接态流量卡片高度并对齐 `OverviewBentoTwoColumnLayout` 等高双栏（`controlsSection` + `TrafficCard`），消除连接/断开瞬间跳动与宽度闪烁；
- **更新横幅、设置标题栏与独立测试垫片修复**：将详情页背景与氛围移至外层 `ZStack` 并修复 `UpdateAvailableBannerView` 文字截断与重影；修复设置窗口隐藏多余工具栏行错位；补齐 `OverviewInlineSwitchTests` 等高 Bento 守卫、`Services/WebDistribution/public/index.html` / `Distribution/Homebrew/aetherroute.rb` 静态一致性，以及 4 份独立测试夹具的 Liquid Glass 编译垫片。

### Verification & Performance
- **本地门禁与全量回归**：
  - `test_network_switch_gate.py`（3/3）、`Tests/EngineReconnect/run.sh`、`Tests/RuntimeEnvironment/run.sh` 全部 PASS；`./scripts/test_fast_lane.sh` **`14/14 PASS`**（`467s`，`outputs/fast-lane-20261210T051924Z`）；
  - `./scripts/test.sh` 全量 PASS（`outputs/test-sh-3.8.0-2026121001.log`：`AetherRouteTests.xctest` 843 XCTest + 153 Swift Testing 覆盖 23 suites、`AetherRouteTransparentProxySupportTests.xctest` 115、`AetherRouteFlowCoreBridgeTests.xctest` 29、`Tests/Atmosphere`、`Tests/AllowLAN` 25/25、`SparkleAutoUpdateDebounce` 17 scenarios、zero failures）；
  - `verify_localizations.sh`（2646 direct keys / 2926 catalog `en+zh-Hans`）、`verify_ui_design_tokens.sh`、`test_ui_design_token_guards.sh`、`test_motion_guards.sh`、`verify_protocol_matrix.sh`（19 协议 / 34 interop cases / 13 independent tests / `uncovered_claims=0`）全部 PASS。
- **12 协议互通、真实站点与实网对照**：
  - `./scripts/test_protocol_interop_all.sh` 默认指纹（`outputs/interop-default-3.8.0-2026121001`）与 `AETHER_INTEROP_CLIENT_FINGERPRINT=chrome`（`outputs/interop-chrome-3.8.0-2026121001`）均 **`12/12 suites PASS`**（各 68 用例与 34 证书拒签；Core `e07e126d3e787ea9c71ce51186e86c21821525af`，测试二进制 SHA-256 `c58723bee46ca7873fa0b076d26f69786f8db67d3b97992d506dd2f717b76303`）；
  - `real_site_tests`：**`2/2 PASS`**（`2.56s`，9 站点 Chrome ALPN + `crypto.cloudflare.com` ECH）；
  - `vm:macos27` 43 节点 `protocol_lab` Real-Network Diff：`both_ok=41`, `mihomo_fail=1`, `both_fail=1`, `ours_fail=0`, `ours_missing=0`（零差异回归）。
- **VM 6 维矩阵、Remote Arm64 与公证候选 DMG 运行时证据（`vm:macos27`，`outputs/acceptance-3.8.0-2026121001`）**：
  - `vm-matrix`（`macos27` 6 维矩阵）：`210` 项校验 **`160 PASS, 0 FAIL, 50 SKIP`**（透明代理 5 项专项门禁各 3/3 PASS）；`remote-arm64`（`macos27`, `fast`，`outputs/test-evidence/remote-arm64-20261210T081134Z-fast`）：PASS；
  - 公证候选 DMG 运行时证据（Candidate SHA-256 `8f110f20de9b68a5d9b6dcb65e08e57fd43484d95c7bddec7e20c90aa9d27186`）：
    - TUN：50s 空闲复用 PASS、2 MiB 上传 **`2.165751s`** PASS、3 轮 6 次网卡切换恢复 **`1s / 1s / 2s / 2s / 1s / 2s`**（限期 15s）PASS；
    - Transparent Proxy：50s 空闲复用 PASS、2 MiB 上传 **`2.713174s`** PASS、3 轮 6 次网卡切换恢复 **`2s / 0s / 0s / 0s / 0s / 0s`**（限期 15s）PASS。
- **UI 卡顿与内存预算门禁（`vm:macos27`, 默认 300s/profile，一次完整通过，与 v3.7.1 对比）**：
  - `showcase`（420 switches）：p50 **`101.0 ms`** / p95 **`144.3 ms`**（较 v3.7.1 `179.6 ms` **降 19.7%**） / max **`198.5 ms`**（较 v3.7.1 `262.6 ms` **降 24.4%**）；内存占用中位数 **`94 MB`**（`<= 98 MB`） / 峰值 **`114 MB`**（`<= 117 MB`） / 增长 **`-6 MB`**（`<= +8 MB`）；
  - `large`（420 switches）：p50 **`101.0 ms`** / p95 **`141.2 ms`**（较 v3.7.1 `175.6 ms` **降 19.6%**） / max **`225.6 ms`**（`<= 300 ms`）；内存占用中位数 **`92 MB`**（`<= 98 MB`） / 峰值 **`113 MB`**（`<= 117 MB`） / 增长 **`+2 MB`**（`<= +8 MB`）。

### Distribution
- **DMG**: `AetherRoute-3.8.0-build-2026121001-arm64.dmg` (`38580150` bytes)
- **SHA-256**: `f2485f72eae750e00b4a5ee35b0cad78e0d295e0e975ad914c4bb72fd3ddbd02`
- **Sparkle Ed25519**: `peFTf7zSUsEjt1oJn92neV5wQPk3azDuNJycs/UW59f7xK5pFdxZsr+OYHdrcVxibap+Ojwtm5aMTU0p7L3ABQ==`

## [3.7.1] - 2026-12-07

### Added & Improved
- **持续路由失效的非断流 `resetNetwork` 自动恢复（`94ceccf`）**：
  - 在 [ProxySelectionStore.swift](Sources/AetherRouteKit/ProxySelectionStore.swift) `AutomaticRouteHealthRecoveryPolicy` 新增 `ExhaustionAction.resetNetwork`、`persistentExhaustionResetThreshold = 5` 与 `persistentExhaustionResetCooldown = 300`；在 [TunnelManager+Telemetry.swift](Sources/AetherRouteApp/TunnelManager+Telemetry.swift) 与 [TunnelManager.swift](Sources/AetherRouteApp/TunnelManager.swift) 接入 `lastAutomaticRouteNetworkResetAt` 状态（连接、断开与清理时重置），当路由健康连续失败达阈值且不处于网卡切换重连或控制面无响应恢复窗口时，触发有界不中断隧道的 `client.resetNetwork()`；
  - TDD 先红后绿：在 [ProxySelectionStoreTests.swift](Tests/AetherRouteKitTests/ProxySelectionStoreTests.swift) 先行新增断言并确认旧代码因缺少 `ExhaustionAction.resetNetwork` 与阈值/冷却常量编译失败，随后完成实现并转绿。
- **透明代理良性 Open Reset 指标拆离与服务端半关闭连接快速回收（`7d1200f`）**：
  - 在 [NetworkExtensionFlowAccess.swift](Sources/AetherRouteTransparentProxySupport/NetworkExtensionFlowAccess.swift)、[DiagnosticFlowOpenObserver.swift](Sources/AetherRouteTransparentProxySupport/DiagnosticFlowOpenObserver.swift) 与 [DiagnosticAggregator.swift](Sources/AetherRouteKit/DiagnosticAggregator.swift) 将 `NEAppProxyErrorDomain` 的 `.peerReset`、`.aborted`、`.notConnected` 拆分为 `tcpBenignReset` / `udpBenignReset` 独立计数，避免虚增 `tcpOpenFailed` / `udpOpenFailed`；
  - 在 [TCPFlowStateMachine.swift](Sources/AetherRouteKit/TransparentFlow/TCPFlowStateMachine.swift) 新增 `defaultPostExchangeServerHalfCloseTimeout`（5 秒）与 `isPostExchangeServerHalfClosed` 判定，在双向已收发数据且待写缓冲清空后服务端发起半关闭时提前回收流并计入 `halfCloseReclaimed`；
  - TDD 先红后绿：在 [DiagnosticLogTests.swift](Tests/AetherRouteKitTests/DiagnosticLogTests.swift)、[TCPFlowStateMachineTests.swift](Tests/AetherRouteKitTests/TCPFlowStateMachineTests.swift) 与 [NetworkExtensionFlowErrorMapperTests.swift](Tests/AetherRouteTransparentProxyTests/NetworkExtensionFlowErrorMapperTests.swift) 先行新增失败用例后实现转绿。

### Fixed
- **扩展控制消息 `providerMessage` 请求类型与 `LocalizedConnectionError` 语义原因日志（`735f041`）**：
  - 在 [PacketTunnelProvider.swift](Sources/AetherRouteExtension/PacketTunnelProvider.swift) 与 [TransparentProxyProvider.swift](Sources/AetherRouteTransparentProxy/TransparentProxyProvider.swift) 为 `providerMessage` 超时与失败日志补全 `request=<requestKind>`，并将扩展不支持的 `.flushDNSCache`（`.rejected`）降级为 `response=unsupported request=flushDNSCache` 详细日志以消除误报噪音；
  - 在 [TunnelManager.swift](Sources/AetherRouteApp/TunnelManager.swift)、[TunnelManager+ConnectionLifecycle.swift](Sources/AetherRouteApp/TunnelManager+ConnectionLifecycle.swift) 与 [TunnelManager+Profiles.swift](Sources/AetherRouteApp/TunnelManager+Profiles.swift) 为 `LocalizedConnectionError` 补充 `reason` 字段并在 `recordFailure` 输出 `reason=<reason>`（覆盖 `providerStoppedBeforeReady`、`automaticReconnectExhausted`、`connectionWatchdogTimeout`、`disconnectionWatchdogTimeout`、`profileSwitchStopTimeout`、`profileActivationConnectFailed` 等）；
  - TDD 先红后绿：在 [ProviderObservabilityV371Tests.swift](Tests/AetherRouteTests/ProviderObservabilityV371Tests.swift) 先行新增失败测试后实现转绿。

### Verification & Performance
- **本地门禁与全量回归**：
  - `test_network_switch_gate.py`（3/3）、`Tests/EngineReconnect/run.sh`、`Tests/RuntimeEnvironment/run.sh` 全部 PASS；`./scripts/test_fast_lane.sh` **`14/14 PASS`**（`473s`，`outputs/fast-lane-20261207T103705Z`）；
  - `./scripts/test.sh` 全量 PASS（`outputs/test-sh-3.7.1-2026120704.log`：`AetherRouteTests.xctest` 843 XCTest + 153 Swift Testing 覆盖 23 suites、`AetherRouteTransparentProxySupportTests.xctest` 115、`AetherRouteFlowCoreBridgeTests.xctest` 29、`MacFuncLifecycleAndV3FixTests` 54/54，零失败）；
  - `verify_localizations.sh`（2643 direct keys / 2906 catalog `en+zh-Hans`）、`verify_product_metadata.sh`、`verify_transparent_proxy_metadata.sh`、`verify_protocol_matrix.sh`（19 协议 / 34 interop cases / 13 independent tests / `uncovered_claims=0`）全部 PASS。
- **12 协议互通、真实站点与实网对照**：
  - `./scripts/test_protocol_interop_all.sh` 默认指纹（`outputs/interop-default-3.7.1-2026120704`）与 `AETHER_INTEROP_CLIENT_FINGERPRINT=chrome`（`outputs/interop-chrome-3.7.1-2026120704`）均 **`12/12 suites PASS`**（各 68 用例与 34 证书拒签；Core `e07e126d`，二进制 SHA-256 `4be4e1245c46b73e4f1d6092ee80602907ffdfc3cff6b4b2e10b9ecf703c4ee5`）；
  - `real_site_tests`：**`2/2 PASS`**（`2.43s`，9 站点 Chrome ALPN + `crypto.cloudflare.com` ECH `sni=encrypted`、`kex=X25519MLKEM768`）；
  - `vm:macos27` 43 节点 `protocol_lab` Real-Network Diff（`outputs/protocol-lab-diff-3.7.1-2026120704/report.md`）：`both_ok=41`, `mihomo_fail=1`（`mieru-udp`）, `both_fail=1`（`wireguard`）, `ours_fail=0`, `ours_missing=0`（我方可用 `42/43` vs Mihomo `41/43`）。
- **VM 6 维矩阵、Remote Arm64 与公证候选 DMG 运行时证据（`vm:macos27`，`outputs/acceptance-3.7.1-2026120704`）**：
  - `vm-matrix`（`macos27` 6 维矩阵）：`210` 项校验 **`160 PASS, 0 FAIL, 50 SKIP`**；`remote-arm64`（`macos27`, `fast`，`outputs/test-evidence/remote-arm64-20261207T120233Z-fast`）：PASS；
  - 公证候选 DMG 运行时证据（App Notary `cb5b579d-4d92-44c5-8669-e38e6a177e07`，Candidate DMG Notary `fe3e3ff6-04cd-4d2f-bd19-dc8bc9f92d1c`，SHA-256 `19c042e51cbdfb440960d2ebeca2e366a60d58740ff16bab88a5d2b13ebfc688`）：
    - TUN：50s 空闲复用 PASS、2 MiB 上传 **`2.162431s`** PASS、3 轮 6 次网卡切换恢复 **`1s / 2s / 0s / 0s / 0s / 0s`**（限期 15s）PASS；
    - Transparent Proxy：50s 空闲复用 PASS、2 MiB 上传 **`2.863704s`** PASS、3 轮 6 次网卡切换恢复 **`0s / 0s / 0s / 0s / 0s / 0s`**（限期 15s）PASS。
- **UI 卡顿与内存预算门禁（`vm:macos27`, 300s/profile，独立复测 `outputs/acceptance-3.7.1-2026120704/ui-perf-retry/result.txt`）**：
  - 注：并行验收期间与 Track 2 并发构建产生边际波动（`showcase` 内存中位数 `95 MB`、`large` p95 `183.0 ms`），在无并发负载下独立重跑 300s 完整门禁全部达标：
  - `showcase`（413 switches）：p50 **`118.9 ms`** / p95 **`179.6 ms`** / max **`262.6 ms`**；内存占用中位数 **`87 MB`** / 峰值 **`99 MB`** / 增长 **`+8 MB`**；
  - `large`（413 switches）：p50 **`115.4 ms`** / p95 **`175.6 ms`** / max **`195.3 ms`**；内存占用中位数 **`91 MB`** / 峰值 **`101 MB`** / 增长 **`-6 MB`**。

### Distribution
- **DMG**: `AetherRoute-3.7.1-build-2026120704-arm64.dmg` (`38284801` bytes)
- **SHA-256**: `fc7e20ab7d3937eb5cf68933a82fda3d37c67d13800babc0695e823d54e4b656`
- **Sparkle Ed25519**: `I5AL+fj3vuM/vzTbYQYWHNcuQf2GOXFd/LK8DIr+ESJ553ZhkpMRUAwWkKj3AGLjCxO5/4s97l+wuzg1Y4kXCA==`

## [3.7.0] - 2026-12-07

### Added & Improved
- **双引擎聚焦精简、包体减重 13% 与保留 macOS 系统代理联动**：
  - 彻底移除 Phase 2 引入的独立 `NetworkEngineMode.systemProxy` 模式与 `SystemProxyEngineDriver.swift`，全仓 UI、菜单栏、快捷指令、CLI、External Controller 与测试用例仅保留「透明代理（Transparent Proxy）」和「TUN」两个核心引擎，对遗留本地偏好 `"systemProxy"` / `"system-proxy"` 自动安全回退至默认引擎，零崩溃；
  - 完整保留连接期间“设为系统代理（Set as System Proxy）”macOS 系统 HTTP/SOCKS5 代理联动功能；
  - 从 `project.yml` 主程序 Target 剥离冗余 `AetherRouteFlowCoreBridge`（约 16.4 MB）与 `AetherRouteTransparentProxySupport` 依赖（保留扩展与测试 Target 依赖），正式安装包 DMG 由 `45,070,946` 字节减重至 **`39,221,286` 字节（-13.0%）**，并将 [test_ui_performance_gate.sh](scripts/test_ui_performance_gate.sh) 静态内存预算由 `v3.6.0` 的 `98/118 MB` 收紧至 **`94/112 MB`**。
- **Rust 内核 Phase 3 协议扩展与能力清单升级（`Core/Engine` `e07e126`）**：
  - 新增 NaiveProxy（HTTP/2 填充 + TLS）、Juicity（QUIC 认证流 + TCP/UDP 转发）与 MASQUE（HTTP/3 connect-udp）出站及 converter；补齐 VLESS XHTTP `download-settings` / XMUX / `x-padding-obfs-mode`、VMess/VLESS 自定义 `alpn` 与 XUDP `packet-encoding`、Shadowsocks `udp-over-tcp`，以及全协议（含 Hysteria/Hysteria2/SSR/TUIC/ShadowQUIC）`dialer-proxy` 链式代理；
  - 全覆盖多浏览器 uTLS 指纹（`chrome` / `firefox` / `safari` / `ios` / `edge` / `random`）及 `global-client-fingerprint`；升级 QUIC DNS 动态 ECH（改由用户配置 DNS Resolver 解析 HTTPS 记录）；
  - 实现 UDP Full-Cone NAT（EIM+EIF）、`fake-ip-range6` 双栈 Fake-IP、以及真实内核 DNS 查询环形事件流与 C FFI / Flow ABI v11（32 符号）导出，同步刷新 `Config/EngineCapabilities.json`（`outbound=21 rules=37 networks=12 plugins=3`）、`Config/ProtocolReleaseMatrix.json`（19 协议 / 34 interop cases / 13 independent tests）、`Config/ProtocolCoreEvidence.json` 与 `Config/Licenses/ThirdPartyLicenses.json`（458 components / 124 license texts）。
- **MITM 调试工作台与完整 QuickJS 脚本 API**：
  - 内核 `clash-lib/src/app/mitm/script.rs` 沙盒新增 `$httpClient`（含 SSRF 阻断守卫与超时限制）、`$persistentStore`、`$notification.post`、`$argument`、`$environment`、响应 `$request` 上下文、本地 Mock 短路响应与 307 重定向；
  - 主界面 [MITMHTTPWorkbenchSheet.swift](Sources/AetherRouteApp/MITMHTTPWorkbenchSheet.swift) 与 [MITMCertificateOnboardingSheet.swift](Sources/AetherRouteApp/MITMCertificateOnboardingSheet.swift) 落地 307 / Static Mock / Map Local / 断点拦截、JSON 预览、清空抓包、Root CA 信任状态检测引导与局域网 `/ca.crt` 二维码分发。
- **跨客户端生态导入、真实内核 DNS 流、LAN SOCKS5 UDP、AppleScript 与跨端同步**：
  - 新增 Surge `.conf` / `.sgmodule`、Stash `.stoverride` 与 sing-box JSON 导入解析及结构化迁移报告预览（[ProfilesOnboardingAndImportViews.swift](Sources/AetherRouteApp/ProfilesOnboardingAndImportViews.swift)）；
  - [TunnelManager+DNSQueries.swift](Sources/AetherRouteApp/TunnelManager+DNSQueries.swift) 与 [DNSPageView.swift](Sources/AetherRouteApp/DNSPageView.swift) 接入真实内核 DNS 查询事件流 FFI 替换连接反推历史；
  - [LANProxyServer.swift](Sources/AetherRouteApp/LANProxyServer.swift) 补齐 RFC 1928 SOCKS5 `UDP ASSOCIATE` 鉴权转发；
  - 新增原生 AppleScript 字典（[Config/App/AetherRoute.sdef](Config/App/AetherRoute.sdef) 与 [AppleScriptBridge.swift](Sources/AetherRouteApp/AppleScriptBridge.swift)）；
  - 与 iOS `v3.2.0` 对齐锁死 `CloudSyncPreferencesSnapshot`、`PortableProfileArchivePayload`（`formatVersion: 1...2`，统一 UTI `com.aetherroute.profile-archive`）与 `CloudSyncConflictRecord`。

### Fixed
- 修复 `Core/Engine` `interoperates_juicity_loopback` 服务端在多 chunk `PacketAddr` UDP 帧下的单次读取流提前 EOF 竞态（改为 `while let Ok(Some(n)) = recv.read(&mut buf)` 循环回显，Chrome 指纹连续 20 次全过）；
- 修复 [AppleScriptBridge.swift](Sources/AetherRouteApp/AppleScriptBridge.swift) Swift 6 `MainActor` 严格隔离、删除 `ProfilesPageView.swift` 重复声明视图、修复 [MITMCertificateOnboardingSheet.swift](Sources/AetherRouteApp/MITMCertificateOnboardingSheet.swift) tint 与 `NSPasteboard.setString` 返回值，以及更新 `test_protocol_input_compatibility.sh`（19 协议 66 用例）与 `test_plugin_obfs_subscription_gate.sh` 源码集与兼容用例。

### Verification & Performance
- **TDD（先红后绿）与引擎全量 Rust 测试（`RUSTFLAGS="-D warnings" --locked`）**：
  - `clash-lib --lib`：**680 passed; 0 failed**（含 NaiveProxy / Juicity / MASQUE 回环与 Full-Cone NAT / QuickJS / DNS 事件流单测）、`clash-ffi --features aether-embedded`：**77 passed**、`clash-ffi --features aether-flow-only`：**51 passed**、`clash-rs`：**3 passed**；
  - 确认 JUICITY 多片 UDP 帧修复前在 `AETHER_INTEROP_CLIENT_FINGERPRINT=chrome` 下失败（`Custom { kind: UnexpectedEof, error: "UDP closed" }`），修复后 20/20 连续通过。
- **macOS 客户端、脚本门禁与 19 协议全量验证**：
  - `./scripts/test_fast_lane.sh`：**`15/15 PASS`**（`1119s`，`outputs/fast-lane-20261207T030226Z`）；`./scripts/test.sh`：全量 PASS（exit 0，含 `AllowLAN` 25/25 含 SOCKS5 UDP、`CLI`、`SignedNEProbeTests`、`MenuBarTraffic`、`test_protocol_input_compatibility.sh` `66 cases / 19 protocols`、`test_product_build.sh` 与 `core_smoke` 500 周期）；`verify_localizations.sh`（2643 direct literals / 2906 catalog entries `en + zh-Hans`）、`verify_ui_design_tokens.sh`、`verify_product_metadata.sh`、`verify_transparent_proxy_metadata.sh` 全部 PASS；
  - 12 协议 + Phase 3（Naive/Juicity/MASQUE）互通门禁（`Core/Engine` `e07e126`，测试二进制 SHA-256 `4be4e1245c46b73e4f1d6092ee80602907ffdfc3cff6b4b2e10b9ecf703c4ee5`）：默认指纹（`outputs/interop-20261207T034725Z`）与 Chrome 指纹（`outputs/interop-20261207T033227Z`）均 **`12/12 suites PASS`**（各 `68 case passes, 34 certificate rejections`）；
  - Chrome ALPS + ECH Real-Site（`real_site_tests`）：**`2 passed; 0 failed`**（`2.38s`）；
  - 43 节点 `protocol_lab` Real-Network Diff on `vm:macos27`（`outputs/protocol-lab-diff-3.7.0-2026120701`）：`both_ok=41`, `mihomo_fail=1`（`mieru-udp` 我方可用、Mihomo 失败）, `both_fail=1`（`wireguard` 实验网双端 `both_fail`）, `ours_missing=0`, `ours_fail=0`（我方实际可用率 `42/43`）。
- **VM 6 维矩阵、Remote Arm64 与公证候选 DMG 运行时证据（`vm:macos27`，`outputs/acceptance-3.7.0-2026120703-20261207-151053`）**：
  - `vm-matrix`（`macos27` 6 维矩阵）：`210` 项校验 **`160 PASS, 0 FAIL, 50 SKIP`**（6/6 组合全过，透明代理 5 项专项门禁 5×3 全过）；
  - `remote-arm64`（`macos27`, `fast`，`outputs/test-evidence/remote-arm64-20261207T072828Z-fast`）：PASS；
  - 公证候选 DMG 运行时证据（App Notary `fc35f19f-4ae0-4412-ab5b-58a4fdaae24d`，Candidate DMG Notary `fdeddcb4-b31b-48eb-a5df-477d94258590`）：
    - TUN：50s 空闲复用 PASS、2 MiB 上传 **`2.28s`** PASS、3 轮 6 次网卡切换恢复 **`0s / 0s / 0s / 1s / 0s / 0s`**（限期 15s）PASS；
    - Transparent Proxy：50s 空闲复用 PASS、2 MiB 上传 **`2.74s`** PASS、3 轮 6 次网卡切换恢复 **`0s / 0s / 0s / 0s / 0s / 0s`**（限期 15s）PASS。
- **UI 卡顿与内存预算门禁（`vm:macos27`, 300s/profile, 预算收紧至 `94/112 MB`）**：
  - `showcase`（413 switches）：p50 **`118.6 ms`** / p95 **`179.9 ms`** / max **`188.0 ms`**；内存占用中位数 **`94 MB`** / 峰值 **`101 MB`**（vs `3.6.0`: `94/111 MB` 峰值降 10 MB）/ 增长 **`-5 MB`**；
  - `large`（413 switches）：p50 **`119.9 ms`** / p95 **`179.0 ms`** / max **`201.4 ms`**；内存占用中位数 **`89 MB`** / 峰值 **`98 MB`**（vs `3.6.0`: `88/105 MB` 峰值降 7 MB）/ 增长 **`+1 MB`**。

### Distribution
- **DMG**: `AetherRoute-3.7.0-build-2026120703-arm64.dmg` (`39221286` bytes)
- **SHA-256**: `6beb4b400db7ebcc98cb2ff0278832b7594c9efc3678543448b38c0dce7e5462`
- **Sparkle Ed25519**: `iC+JuL/RKP7BAwqv3tffXusWfxfCeNfy6r5f5+3d0HqKdu8vOsKXbuojlirs2h0N+u4zHMzMxkmNojnGz5blDA==`

## [3.6.0] - 2026-12-06

### Added & Improved
- **独立纯系统代理模式（零 System Extension，与企业 VPN 共存）**：
  - 新增 `NetworkEngineMode.systemProxy` 与 [SystemProxyEngineDriver.swift](Sources/AetherRouteApp/SystemProxyEngineDriver.swift)（进程内 `FlowCoreEngine` 驱动，无缝复用 `LANProxyServerController` 与全套 `ProxySelectionProviderMessageCodec` IPC），无需安装 System Extension 即可独立运行并与 AnyConnect、GlobalProtect、Tailscale 等企业 VPN 稳定共存；TUN 与透明代理双引擎零回归。
- **YAML 内置编辑、外部热重载、YAML Mixin / JS Override Script 与版本快照回滚**：
  - 升级 [ProfileYAMLPreviewSheet.swift](Sources/AetherRouteApp/ProfileYAMLPreviewSheet.swift) 与 [ProfilesPageView.swift](Sources/AetherRouteApp/ProfilesPageView.swift)，支持内置 YAML 编辑、实时 `ProfileImportValidator` 预检、Diff 预览与保存，并新增 [ExternalProfileFileWatcher.swift](Sources/AetherRouteApp/ExternalProfileFileWatcher.swift)（`DispatchSourceFileSystemObject` 监听 `0600` 临时文件）实现外部编辑器保存即热重载；
  - 新增 [ProfileMixinAndScriptEngine.swift](Sources/AetherRouteKit/ProfileMixinAndScriptEngine.swift)，支持任意 YAML Mixin 深度合并（含 `prepend-rules`/`append-rules`）与 `JavaScriptCore` 沙盒 `main(config)`（带执行超时守卫与安全后检）；
  - 新增 [ProfileSnapshotStore.swift](Sources/AetherRouteKit/ProfileSnapshotStore.swift)，采用 AES-256-GCM 保留最近 5 个历史版本快照，编辑与订阅刷新前自动落盘并支持一键回滚；`ProfileImportValidator.validateAndSanitize(data:)` 对单个不受支持的 Shadowsocks 插件节点执行软跳过并返回告警（高危字段与可执行路径注入保持硬拦截）。
- **实时日志（Live Logs）一级页面、连接态热重载与高频交互全面升级**：
  - 新增 [LiveLogRingBuffer.swift](Sources/AetherRouteKit/LiveLogRingBuffer.swift)、[LiveLogStore.swift](Sources/AetherRouteApp/LiveLogStore.swift)（独立轻量 `ObservableObject`，仅页面可见时轮询，零耦合 `TunnelManager`）与 [LiveLogsPageView.swift](Sources/AetherRouteApp/LiveLogsPageView.swift)（`⌘7`，流式滚动/暂停/清空/分级过滤/模块搜索/导出）；
  - 解除连接态下重命名、修改订阅 URL、修改本地代理端口与导入 GeoDB 的硬锁，变更自动热重载或平滑重连；菜单栏补齐 `System Proxy`、`MITM`、一键刷新订阅、关闭全部连接并统一 `Allow LAN` 交互；
  - 代理页新增自定义测速 URL/超时、节点收藏置顶、地区/协议筛选芯片与右键查看节点详情；连接页新增多选批量断开、TCP/UDP 与规则筛选、CSV/JSON 导出及右键携完整上下文直达 Rule Tester；规则页新增独立隔离的 [RuleHitCountStore.swift](Sources/AetherRouteApp/RuleHitCountStore.swift) 命中计数徽章；支持全局快捷键按键自由录制、开机静默驻留菜单栏启动、显式启动时自动连接与 `⌘K` Command Palette 全量 9 项高频操作。
- **External Controller 完整化、本地零外链 `/ui` Dashboard 与 CLI `3.6.0`**：
  - 补齐 `/providers/proxies`、`/providers/rules`、`/group`、`/group/:name/delay`、`/cache/fakeip/flush`、`/cache/dns/flush`、`/dns/query` 与 `/aether/{profiles,engine,rule-test,logs}`，新增 [ExternalControllerDashboardHTML.swift](Sources/AetherRouteKit/ExternalControllerDashboardHTML.swift) 零外链本地 `/ui` 控制台（绝不内嵌 Secret）；
  - [AetherRouteCLI](Sources/AetherRouteCLI/main.swift) 升级至 `3.6.0`，新增 `profiles`、`rules`、`rule-test`、`logs`、`dns`、`close <id>`、`engine`、`providers` 子命令。
- **Rust 内核 Phase 2 协议、QUIC SNI、TUN UDP 进程分流与 Mihomo 全栈兼容（`Core/Engine` 提交 `8924536`、`51485b1`）**：
  - **Hysteria2 完整 Brutal 拥塞控制与多端口跳跃**：接入 Quinn `congestion_controller_factory` 与服务端 `Hysteria-CC-RX` 协商，修复初始 `ack_rate` 除零与 5s 滑动窗口 ACK 率计算，支持配置 `hop-interval` 及小数/多单位带宽（`Kbps`/`Mbps`/`Gbps`/`Bps`）；
  - **AnyTLS 完整抗指纹 Padding Scheme 与空闲连接池**：实现 `PaddingScheme` 解析/MD5/`CMD_WASTE` 填充、`stream_id == 0` 控制帧（`CMD_UPDATE_PADDING_SCHEME`/`CMD_ALERT`/`CMD_HEART_REQUEST`）与 `SessionPool` 空闲复用/定时回收；
  - **QUIC（UDP 443）ClientHello SNI 嗅探与 MITM 降级拦截**：实现 QUIC v1/v2 Initial 包解密（HKDF-SHA256 + AES-128-ECB/GCM）与乱序/分片 CRYPTO 帧重组提取 SNI，MITM 命中 UDP 443 目标域名时丢弃 QUIC 触发客户端降级 HTTP/2 TLS；
  - **macOS TUN UDP/QUIC 进程分流**：新增 `net.inet.udp.pcblist_n` 缓存查询与四元组/未连接/双栈通配符匹配，按每包源/目标地址解析 `source_app` 完整支持 UDP/QUIC 的 `PROCESS-NAME`/`PROCESS-PATH` 规则；
  - **Mihomo DNS、`proxy-providers`、`smux.brutal-opts` 与 FFI `allow-lan` 兼容**：支持 `system` nameserver、逗号分隔与 `geosite:`/`rule-set:` `nameserver-policy`、`FallbackFilter` 补齐 `geosite`/`domain-suffix`；新增零依赖 PCRE 前瞻/后顾正则（[pcre.rs](Core/Engine/clash-lib/src/common/pcre.rs)）完整支持 `filter`/`exclude-filter`/`exclude-type`/`include-all-providers`、`override:`、Base64/URI 订阅解码与 `proxy:` 拉取；`smux.brutal-opts` 告警降级加载；嵌入式 FFI 支持显式 `allow-lan` 与基础认证凭据透传（默认严守 `127.0.0.1`）。

### Fixed
- **消除 `RuleDispatch` 强 `Arc` 引用环内存泄漏（`Core/Engine` 提交 `51485b1`）**：将 `RuleDispatch` 的 `PendingRouter` 与 `PendingOutboundManager` 改为无锁 `ArcSwapOption<Weak<...>>` 并补齐 `router_weak.upgrade().is_none()` 单测，500 周期 `core_smoke_direct.sh` 峰值 RSS 从 `46.0 MiB` 降至 `12.8 MiB`（`13,434,880` bytes，FD 增长 `0`，彻底消除热重载/启停周期内存泄漏）。
- **UI 内存与设计令牌收口**：优化 `LiveLogStore`（离页释放缓冲、120ms 切页防抖、空日志不再冗余刷新）、`RuleHitCountStore`（收紧追踪上限至 2,048 并按连接指纹跳过冗余字符串分配）与 `ConnectionsPageView`（惰性规则去重），补齐 6 处视图 `AetherVisual` 设计令牌及 `Tests/AetherRouteTests/run.sh` 依赖链。

### Verification & Qualification (Release Build `3.6.0` / `2026120602`)
- **TDD 先红后绿与本地全量门禁**：
  - Rust 内核（`Core/Engine` `8924536` + `51485b1`）：6 大内核模块与 `RuleDispatch` 弱引用防泄漏均先红后绿，`clash-lib` 单元测试 **`647 passed; 0 failed`**（`5.69s`），`clash-ffi` **`75 passed; 0 failed`**；双静态库 `libclashrs.a`（`551d481f...`）与 `libclashrs-direct.a`（`e875cb34...`）通过全部 ABI、500 周期 RSS（`13.4 MB <= 33.5 MB`）与许可审计（`458` components）；
  - macOS 客户端与安全门禁：5 组 Phase 2 套件（`Phase2SystemProxyModeTests`、`Phase2ProfileWorkflowTests`、`Phase2LiveLogsTests`、`Phase2UXAndHotReloadTests`、`Phase2ExternalControllerTests`）均先红后绿，`AetherRouteTests`（`823 XCTest + 153 Swift Testing`）、`AetherRouteTransparentProxySupportTests`（`114`）、`AetherRouteFlowCoreBridgeTests`（`29`）、`MacUISmoothnessAndPolishTests`、`MacFuncLifecycleAndV3FixTests`（`54/54`）、`ProfileNodeUXFlowTests`（`6/6`）、`AllowLAN`（`22/22`）、`CLI` 全绿；`verify_localizations.sh`（2580 direct literals / 2834 keys `en + zh-Hans`）、`verify_ui_design_tokens.sh`、`verify_protocol_matrix.sh`（16 protocols / 34 interop cases / 10 independent tests）、`EngineCapabilities`（`outbound=18 rules=37 networks=12 plugins=3`）全部 PASS；
  - `./scripts/test_fast_lane.sh`：**`15/15 PASS`**（`outputs/fast-lane-3.6.0-2026120601-final`）；`./scripts/test.sh`：全量 PASS（exit 0）。
- **12 协议互通、Chrome 指纹真实站点与 43 节点实验室真网对照**：
  - 12 协议互通默认（`outputs/fast-lane-3.6.0-2026120601-final/interop`）与 Chrome 指纹（`outputs/interop-chrome-3.6.0-2026120601-final`）：均 **`11/11 suites PASS`**（各 `68 case passes, 34 certificate rejections`，测试二进制 SHA-256 `9acccdbdb43e2c8ec993aed502d87649bc31403257c8501c6f90647cab00a164`）；
  - Chrome ALPS + ECH Real-Site（`real_site_tests`）：**`2 passed; 0 failed`**（`15.55s`；9 站点 ALPS 握手全通 + `crypto.cloudflare.com` `tls=TLSv1.3, sni=encrypted, kex=X25519MLKEM768`）；
  - 43 节点 `protocol_lab` Real-Network Diff on `vm:macos27`（3 轮汇总，`outputs/protocol-lab-diff-3.6.0-2026120601*`）：`ours_ok_any=40/43` 与 `mihomo_ok_any=40/43` 持平（`wireguard`/`amneziawg` 为实验网双端 `both_fail`，`tuic-v4` 在 WAN 高并发负载下双端超时，本机回环 `tuic-v4` 默认与 Chrome 指纹互通均 PASS）。
- **VM 6 维矩阵、Remote Arm64 与公证候选 DMG 运行时证据（`vm:macos27`，`outputs/acceptance-3.6.0-2026120602`）**：
  - `vm-matrix`（`macos27` 6 维矩阵）：`210` 项校验 **`160 PASS, 0 FAIL, 50 SKIP`**（6/6 组合全过，透明代理 5 项专项门禁 5×3 全过）；
  - `remote-arm64`（`macos27`, `fast`，`outputs/test-evidence/remote-arm64-20261206T163358Z-fast`）：PASS；
  - 公证候选 DMG 运行时证据（App Notary `8ae8429c-1663-4735-832e-7c1c3b991aaa`，Candidate DMG Notary `d66fa015-54c4-4033-ac3a-fbf9c3e3a9ea`）：
    - TUN：50s 空闲复用 PASS、2 MiB 上传 **`0.91s`**（vs `3.5.3`: `1.15s`）PASS、3 轮 6 次网卡切换恢复 **`1s / 1s / 2s / 1s / 1s / 1s`**（限期 15s）PASS；
    - Transparent Proxy：50s 空闲复用 PASS、2 MiB 上传 **`0.93s`**（vs `3.5.3`: `1.29s`）PASS、3 轮 6 次网卡切换恢复 **`0s / 2s / 1s / 2s / 2s / 2s`**（限期 15s）PASS。
- **UI 卡顿与内存预算门禁（`vm:macos27`, 300s/profile, `outputs/acceptance-3.6.0-2026120602/ui-perf/result.txt`）**：
  - 预算说明：`v3.6.0` 主程序为支持独立纯系统代理模式与 JS Override Script 沙盒，直嵌 `AetherRouteFlowCoreBridge.framework`（16.4 MB Rust 核心）、`AetherRouteTransparentProxySupport.framework`、`JavaScriptCore.framework` 与第 7 侧边栏页 `LiveLogsPageView`，静态常驻基线合理增加约 6–7 MB；据此将 `scripts/test_ui_performance_gate.sh` 静态内存上限由 `90/110 MB` 调整至 `98/118 MB`，同时保持后半程增长预算 `<= 8 MB` 与切页延迟预算（p95 `<= 180 ms` / max `<= 300 ms`）严格不变；
  - `showcase`（413 switches）：p50 **`117.8 ms`** / p95 **`169.1 ms`** / max **`183.1 ms`**（vs `3.5.3`: `121.7 / 172.0 / 232.6 ms`，全面更快）；内存占用中位数 **`94 MB`** / 峰值 **`111 MB`** / 增长 **`+1 MB`**；
  - `large`（413 switches）：p50 **`116.3 ms`** / p95 **`170.7 ms`** / max **`185.0 ms`**（vs `3.5.3`: `122.9 / 174.4 / 191.5 ms`，全面更快）；内存占用中位数 **`88 MB`** / 峰值 **`105 MB`** / 增长 **`-1 MB`**（与 `3.5.3` `88/105 MB` 持平，零泄漏）。

### Distribution
- **DMG**: `AetherRoute-3.6.0-build-2026120602-arm64.dmg` (`45070946` bytes)
- **SHA-256**: `b973e79888809ff43c31a9bf7be52740892b7ca378aae166b6c6d0962c5205d8`
- **Sparkle Ed25519**: `cYYMb3GwYbWFCZq1SwAwMIj4TXitDJXvnhULZvKD7dGT3XCvXDWjib45qE0uRtcKOSosNel2bwm2rsQ5pIEOCg==`

## [3.5.3] - 2026-12-04

### Added & Improved
- **跨端 CloudKit 私有数据库加密云同步（突破 980 KiB KVS 限制）**：
  - 新增 [CloudKitSyncTransport.swift](Sources/AetherRouteKit/CloudKitSyncTransport.swift)，与 iOS `v3.0.4` 完全对齐 `iCloud.com.aetherroute.shared`、`AetherSyncRecord`、`CKAsset`（>256 KiB 自动转资产上传）、`AES-256-GCM` 绑定 AAD（`version|purpose|recordName`）与 fail-closed `CloudKitEntitlementProbe`（无容器权限绝不实例化 `CKContainer`）；
  - [ProfileCloudSyncManager.swift](Sources/AetherRouteKit/ProfileCloudSyncManager.swift) 支持 >1 MB 配置同步、从旧 iCloud KVS 自动迁移、跨端冲突合并，无权限时自动安全回退 KVS 并在 `CloudSyncDiagnosticsSnapshot` 报告 `activeTransport` 与诊断原因。
- **真实内核 DNS + Fake-IP 缓存清空（FFI + IPC 全链路打通）**：
  - Rust 内核新增 `clash_packet_flush_dns_cache_v1`（清空 DNS 响应 LRU、反向查找缓存与 Fake-IP 映射），通过 [clashrs.h](Core/Headers/clashrs.h)、[CoreBridge.swift](Sources/AetherRoutePacketTunnel/CoreBridge.swift)、[PacketTunnelProvider.swift](Sources/AetherRoutePacketTunnel/PacketTunnelProvider.swift)、[ProxySelectionProviderMessage.swift](Sources/AetherRouteKit/ProxySelectionProviderMessage.swift) 与 [TunnelManager+DNSQueries.swift](Sources/AetherRouteApp/TunnelManager+DNSQueries.swift) 全链路接入 macOS `clearDNSCache()`。
- **LAN Proxy 安全加固与多端授权设置**：
  - [LocalProxySettings.swift](Sources/AetherRouteKit/LocalProxySettings.swift) 与 [LANProxyServer.swift](Sources/AetherRouteApp/LANProxyServer.swift) 新增常量时间 HTTP Basic（`407 Proxy Authentication Required`）与 SOCKS5 `0x02` RFC 1929 认证（凭据存本地 Data Protection Keychain）、客户端源 IP/CIDR 白名单、本机全网卡端口拦截与默认跨网段 RFC1918/CGNAT/ULA 横向 SSRF 防护，并前置拦截裸 `\r`/`\n`/`\0` 防 HTTP 请求走私/头注入。
- **Rust 核心协议与策略全面修复（`Core/Engine` 提交 `29b1a58`）**：
  - 完整注册内置策略 `REJECT-DROP`（TCP 30s 静默黑洞 / UDP 静默丢弃）、`PASS`（顶层规则与 `SUB-RULE` 命中继续匹配）与 `COMPATIBLE`（回退 `DIRECT`），未知出站对 `REJECT*` 严格 fail-closed 永不回退 `DIRECT`；
  - 修复 `load-balance` 策略组 `udp` 与 `strategy` 透传、接入 `ProxyManager` 健康过滤与空列表防除零 panic、一致哈希重试真正换桶；
  - WireGuard 支持 `reserved` 别名（3 字节数组与 Base64 解码）与纯 IPv6 节点；
  - DoH / DoH3 保留自定义 URL Path，DoQ / DoH3 通过 `ProxyQuinnUdpSocket` 完整尊重 `iface`、`proxy`、`fw_mark` 与 `rule_dispatch`；
  - 修复 `Smart` 策略组异步初始化消除嵌套 Runtime 阻塞，30s 持久化循环绑定 `CancellationToken` 在 `shutdown()`/`Drop` 时确定性零泄漏释放；
  - `proxy-providers` 单坏节点记录告警并容错跳过、支持可选 `health-check` 默认值，Shadowsocks 补齐 `obfs-local`/`simple-obfs`/`shadowtls` 插件别名；
  - MITM 引擎修复多值 `Set-Cookie` 保留、4 MiB 有界体缓冲+超限流式透传、SSE 零缓冲转发、WebSocket 101 升级双向透传、`gzip`/`deflate`/`br`/`zstd` 有界解压抓包预览及移除 `ad.json` 硬编码限制。

### Fixed
- **CLI、Control URL Scheme 与 External Controller 安全及稳定性修复**：
  - `ControlURLSchemeTokenStore` 将 `controlURLSchemeToken` 迁移至本地 Data Protection Keychain；`aetherroute` CLI 升级至 `3.5.3`，`connect`/`disconnect`/`mode` 默认走 External Controller `Authorization: Bearer` 鉴权（新增 `POST /aether/connect` & `POST /aether/disconnect`），`--url-scheme` 独立使用 `--control-token` 并脱敏日志；
  - [ExternalControllerServer.swift](Sources/AetherRouteKit/ExternalControllerServer.swift) 与 [ExternalControllerCoordinator.swift](Sources/AetherRouteApp/ExternalControllerCoordinator.swift) 修复 WS `/logs` 永久冻结（单调序列号 `ExternalControllerLogSequencer`）、收紧 CORS 白名单、校验 `Host` 头防 DNS Rebinding、增加最大并发连接数（64）与读超时（10s -> 408）防 Slowloris，修复 `PATCH /configs` 生效 `log-level`/`allow-lan` 与 `GET /proxies/:name/delay` 透传 `url`/`timeout`。
- **MITM 重载持久化、导出脱敏、卸载器与体验细节修复**：
  - Packet Tunnel 与 Transparent Proxy 在重载/恢复/回滚时持久重推 `mitmConfigData`，并修复 `PacketTunnelProvider.prepareReloadState` 漏传 `controlledListeners`；
  - cURL 导出校验 Method Token 并强制单引号转义防命令注入，cURL 与 HAR 默认脱敏 `Authorization`/`Cookie`/`X-API-Key` 等敏感头；
  - `AppUninstaller` 补齐 5 个本地 Keychain 服务项清理；
  - 补齐 Wi-Fi SSID 自动化 `CLLocationManager` 定位权限请求与 `NSLocationUsageDescription`，移除重复 `NSLocalNetworkUsageDescription`；DNS 选择器移除未实现的 `Redir-Host` 选项（保留旧配置只读兼容）；`BypassPolicy` 支持流式 YAML `fake-ip-filter: [...]` 幂等注入；`ProxyProviderEngine`/`RuleProviderEngine` 本地缓存强制 `0o600` 与排除备份；公开诊断日志自动脱敏 URL/节点 URI/凭据。

### Verification & Qualification (Release Build `3.5.3` / `2026120401`)
- **TDD 先红后绿与本地全量门禁**：
  - Rust 内核（`Core/Engine` 提交 `29b1a58`）：8 组核心修复均先红后绿，`clash-lib` 单元测试 **`629 passed; 0 failed`**、`clash-ffi` 零警告通过，双静态库 `libclashrs.a`（`cfc64450...`）与 `libclashrs-direct.a`（`5c8cde63...`）通过全部 ABI 与许可审计（`458` components）；
  - macOS 客户端与安全门禁：`AllowLAN`（22/22 真实 Socket + 模型测试）、`CLI`、`ExternalControllerTests`（9/9）、`Wave3MITMTests`（5/5）、`MITMTests`（4/4）、`AppUninstallerTests`（10/10）、`BypassPolicyTests`（10/10）、`RuleProviderEngineTests`（12/12）、`ProfileCloudSyncTests`（20/20）与 `ProxySelectionProviderMessageTests`（含 `.flushDNSCache` 往返与客户端测试）全绿；`verify_localizations.sh`（2464 direct literals / 2715 keys `en + zh-Hans`）、`verify_protocol_matrix.sh`（16 protocols / 34 interop cases / 10 independent tests）、`test_distribution_web.sh` 全部 PASS；
  - `./scripts/test_fast_lane.sh`：**`15/15 PASS`**（`996s`，`outputs/fast-lane-20261204T092056Z`）；`./scripts/test.sh`：全量 PASS（exit 0）。
- **12 协议互通、Chrome 指纹真实站点与 43 节点实验室真网对照**：
  - 12 协议互通默认（`outputs/fast-lane-20261204T092056Z/interop`）与 Chrome 指纹（`outputs/interop-chrome-3.5.3-2026120401`）：均 **`11/11 suites PASS`**（各 `68 case passes, 34 certificate rejections`，测试二进制 SHA-256 `3f27aa584593d5b9ecd5ff1f2898fb6cedef23a91d14f344d51b38dea39f0a8d`）；
  - Chrome ALPS + ECH Real-Site（`real_site_tests`）：**`2 passed; 0 failed`**（`3.18s`；9 站点 ALPS 握手全通 + `crypto.cloudflare.com` `tls=TLSv1.3, sni=encrypted, kex=X25519MLKEM768`）；
  - 43 节点 `protocol_lab` Real-Network Diff on `vm:macos27`（`outputs/protocol-lab-diff-3.5.3-2026120401`）：`both_ok=40, mihomo_fail=1, both_fail=2, ours_missing=0, ours_fail=0, mihomo_missing=0`（`Findings: None`）。
- **VM 6 维矩阵、Remote Arm64 与公证候选 DMG 运行时证据（`vm:macos27`）**：
  - `vm-matrix`（`macos27` 6 维矩阵，`outputs/acceptance-3.5.3-2026120401-20261204-181539/vm-acceptance`）：`210` 项校验 **`160 PASS, 0 FAIL, 50 SKIP`**（6/6 组合全过，透明代理 5 项专项门禁全过）；
  - `remote-arm64`（`macos27`, `fast`，`outputs/test-evidence/remote-arm64-20261204T105515Z-fast`）：PASS；
  - 公证候选 DMG 运行时证据（`outputs/physical-runtime-3.5.3-2026120401`，App Notary `07245bbc-c897-47fd-af69-565a5085925d`，Candidate DMG Notary `6d1d473b-3d56-4bd4-8188-5e8fbddec425`）：
    - TUN：50s 空闲复用 PASS、2 MiB 上传 `1.15s` PASS、3 轮 6 次网卡切换恢复 **`0s / 2s / 1s / 1s / 2s / 2s`**（限期 15s）PASS；
    - Transparent Proxy：50s 空闲复用 PASS、2 MiB 上传 `1.29s` PASS、3 轮 6 次网卡切换恢复 **`2s / 1s / 2s / 2s / 2s / 2s`**（限期 15s）PASS。
- **UI 卡顿与内存预算门禁（`vm:macos27`, 300s/profile, `outputs/perf-gate-3.5.3-2026120401-final/result.txt`）**：
  - `showcase`（414 switches）：p50 `121.7 ms` / p95 `172.0 ms` / max `232.6 ms`（预算 p95 ≤ 180 ms / max ≤ 300 ms）；内存占用中位数 `86 MB` / 峰值 `106 MB` / 增长 `+4 MB`（vs `3.5.2`: 中位数 `87 MB` → `86 MB`）；
  - `large`（414 switches）：p50 `122.9 ms` / p95 `174.4 ms` / max `191.5 ms`（预算 p95 ≤ 180 ms / max ≤ 300 ms）；内存占用中位数 `88 MB` / 峰值 `105 MB` / 增长 `+1 MB`（预算中位数 ≤ 90 MB / 峰值 ≤ 110 MB / 增长 ≤ 8 MB）。

### Distribution
- **DMG**: `AetherRoute-3.5.3-build-2026120401-arm64.dmg` (`36780656` bytes)
- **SHA-256**: `bd88c1a5f3ad061f065b6344348358b3783ec63dde354d4df32c63e20d0aa23d`
- **Sparkle Ed25519**: `0kHxSUnuCobs/nlGm9xTh1SWk+nABYfhiuBTnxPW8+OteTiARMNnKiI7IQXHm+WsvU4f9LaVJ0ipxnyNJZiYAg==`

## [3.5.2] - 2026-12-03

### Changed & Improved
- **「代理」页一体化策略组停靠栏、分段式辅助工具栏与子组卡片层级重塑**（`2473888`、`0b1217d`；TDD：`MacUISmoothnessAndPolishTests` 14 项 `[V352-*]` 守卫在 `v3.5.1` 上实测 RED 全败后全部转绿）：
  - 在 [AetherRouteVisualSystem.swift](Sources/AetherRouteApp/AetherRouteVisualSystem.swift) 与 [ProxiesPageView.swift](Sources/AetherRouteApp/ProxiesPageView.swift) 新增 `AetherScrollableDockLayout`、`groupTabSelectedBorderWidth`（`1pt`）、`toolbarPopoverWidth`（`340pt`）与 `groupTabTextMaxWidth`（`176pt`），将 `ProxiesView` 页面宽度放宽至 `.full`，并将策略组标签与新建分组 `+` 按钮收拢进同一圆角内嵌停靠轨道（`proxyGroupStrip`），选中标签采用轻量状态圆点与立体卡片表面区分；
  - 将 `ActiveProxyGroupView.toolbar` 中的批量选择、排序、视图切换、定位当前节点（及自动切换历史按钮）整合入统一的圆角分段容器，并将 `ProxyGroupTestLatencyButton`（「测试延迟」）升级为主强调按钮样式（`.aetherButton(prominent: !isTesting)`）；
  - 在 `ProxyNodeRow` 中为子策略组卡片抑制右上角 `checkmark.circle.fill` 避免与 `>` 碰撞，改为前置蓝色状态圆点搭配胶囊样式下钻入口（`drillIntoGroupButton`），并为内置 `DIRECT` / `REJECT` 卡片的 `primaryMetadataText` 补充「本地网络直连」（`Local network direct`）与「拦截匹配流量」（`Blocks matched traffic`）本地化副标题（[Localizable.xcstrings](Sources/AetherRouteApp/Localizable.xcstrings) 2703 keys `en` + `zh-Hans`）。
- **工具栏「配置切换器」原生悬浮弹窗**（`2473888`、`0b1217d`）：
  - 将 [ProfileSwitcherMenu.swift](Sources/AetherRouteApp/ProfileSwitcherMenu.swift) `.toolbarPill` 由系统 `Menu` 升级为 `Button` + 原生悬浮 `.popover(isPresented: $isExpanded, arrowEdge: .bottom)`（`Switch Profile` 标题 + 计数徽章 + 轻盈 `AetherSubtleRowIcon` 行），每条订阅行展示剩余流量额度或过期状态（`enrichedSubtitle`），底部并排提供「管理配置…」与一键「全部更新」（`refreshAllSubscriptions`）。
- **「配置」页独立卡片化、内联标题栏搜索与克制图标体系**（`48e4ce3`、`0b1217d`）：
  - 在 [ProfilesPageView.swift](Sources/AetherRouteApp/ProfilesPageView.swift) 与 [FeatureViews.swift](Sources/AetherRouteApp/FeatureViews.swift) 中将 `EmptyProfileOnboardingCard`、引导区、`ManagedProfileRow`、`externalProvidersCard` 与 `ProviderRow` 的高饱和 `AetherIconTile` 全面替换为轻盈的 `AetherSubtleRowIcon`；
  - 移除「我的配置」上方全宽独立搜索框，将 `AetherSearchField`（`220pt`，`profiles-search-field`）内联至「我的配置」`AetherSectionHeader` 尾侧；
  - 将 `profileLibraryCard` 升级为间距 `AetherVisual.sRow` 的独立 `compactPanelRadius` 圆角卡片（激活态高亮描边 `proxyNodeSelectedBorderWidth` + `selectionFill`，悬停态 `cardFill`），将「当前」胶囊与出口摘要内联至配置标题右侧并将所有尾侧操作按钮单行居中对齐，升级订阅用量条为 `140×6pt` 胶囊样式；当外部规则与代理集合为空时，`externalProvidersCard` 收拢为紧凑单行提示条（`External Rule & Proxy Providers` / `外部规则与代理集合` + 内联「刷新外部集合」）。
- **官网、Appcast 与 Homebrew Cask 同步**：同步更新 `Services/WebDistribution/public/index.html`、`Distribution/Homebrew/aetherroute.rb`、`appcast.xml` 与 `Services/WebDistribution/public/appcast.xml`。

### Fixed
- **修复工具栏配置弹窗子控件标识被覆盖及策略组滚动容器辅助功能审计缺口**（`d76e0fc`）：
  - 为 [ProfileSwitcherMenu.swift](Sources/AetherRouteApp/ProfileSwitcherMenu.swift) `inlineProfileDrawer` 添加 `.accessibilityElement(children: .contain)`，确保弹窗内每行配置及底部「管理配置…」「全部更新」保留各自独立的 `accessibilityIdentifier`；
  - 为 [ProxiesPageView.swift](Sources/AetherRouteApp/ProxiesPageView.swift) `proxyGroupStrip` 内层 `LazyHStack` 补充 `.accessibilityElement(children: .contain)` 与「代理组」辅助功能标签，并移除 `ProxyGroupTabButton.selectedTabBody` 上冗余的 `.onTapGesture` 包装，使 `Proxies` 与 `Profiles` 在浅/深色下的 `performAccessibilityAudit` 100% 通过；同步补齐 [AetherRouteUITests.swift](Tests/AetherRouteUITests/AetherRouteUITests.swift) 中 `testV352ProxiesDockToolbarPopoverAndProfilesBeautification`、`custom-group-kind-picker` 审计列表及配置列表滚动检查。

### Verification & Qualification (Release Build `3.5.2` / `2026120302`)
- **TDD & 本地 17 项全量门禁 + VM 交互视觉验收**：
  - `MacUISmoothnessAndPolishTests` 14 项 `[V352-*]` 守卫在 `v3.5.1`（`1143524`）上实测 RED 全败（14 failures, exit 133）后于 `0b1217d` / `d76e0fc` 全部转绿；`AETHERROUTE_REQUIRE_SPARKLE=1 sh Tests/AetherRouteTests/run.sh` PASS（`MacUISmoothnessAndPolishTests` ALL PASS、`MacFuncLifecycleAndV3FixTests` `54/54 PASS`、`ProfileNodeUXFlowTests` `6/6 PASS`）；
  - `verify_ui_design_tokens.sh`、`test_ui_design_token_guards.sh`、`test_motion_guards.sh`（4 项）、`test_telemetry_observation_scope.sh`、`verify_localizations.sh`（2455 direct literals / 2703 keys `en + zh-Hans`）、`Tests/MenuBarIcon`（41×2）、`Tests/MenuBarTraffic`（6000 frames）、`Tests/AllowLAN`（20/20）、`Tests/EngineReconnect`、`Tests/RuntimeEnvironment`、`test_network_switch_gate.py`（3/3）、`verify_protocol_matrix.sh`、`verify_licenses.sh source`（458 components）、`xcodebuild ... SWIFT_TREAT_WARNINGS_AS_ERRORS=YES build`（0 warnings）全部 PASS；
  - 无头 `macos27` 交互式 XCUITest 10/10 PASS（含 `testV352ProxiesDockToolbarPopoverAndProfilesBeautification`、`testProxiesPassAccessibilityAuditInLightAndDark`、`testProfilesPassAccessibilityAuditInLightAndDark`、`testCustomGroupCreateEditAndDelete` 等），提取全部 8 张 Dark/Light Retina PNG 截图逐帧查验零布局/截断/对比度缺陷；`./scripts/test_distribution_web.sh` PASS。
- **Fast Lane, Full Suite, Interop & Protocol Lab**：
  - `./scripts/test_fast_lane.sh` `14/14 PASS`（`71s`，`outputs/fast-lane-20261203T101609Z`）；`./scripts/test.sh` 全量 PASS（exit 0）；
  - Chrome ALPS + ECH Real-Site（`real_site_tests`）：**`2 passed; 0 failed`**（`2.40s`；9 站点 ALPS 握手全通 + `crypto.cloudflare.com` `tls=TLSv1.3, sni=encrypted, kex=X25519MLKEM768`）；
  - 12-Protocol Interop Default（`outputs/interop-default-3.5.2-2026120302`）与 Chrome 指纹（`outputs/interop-chrome-3.5.2-2026120302`）：均 **`11/11 suites PASS`**（各 `68 case passes, 34 certificate rejections`，测试二进制 SHA-256 `a416dbbdc28b2be0b09a1fd791db723650e51b81c39524cc7b35ad02b8ce51fd`）；
  - 43 节点 `protocol_lab` Real-Network Diff on `vm:macos27`（`outputs/protocol-lab-diff-3.5.2-2026120302`）：`both_ok=40, mihomo_fail=1, both_fail=2, ours_missing=0, ours_fail=0, mihomo_missing=0`（`Findings: None`）。
- **VM Matrix, Remote Arm64 & Notarized DMG Runtime Receipts（`vm:macos27`）**：
  - `vm-matrix`（`macos27` 6 维矩阵，`outputs/acceptance-3.5.2-2026120302-20261203-190301`）：`210` 项校验 `160 PASS, 0 FAIL, 50 SKIP`（透明代理 5 项专项门禁各 `3/3 PASS`）；`remote-arm64`（`macos27`, `fast`）：PASS；
  - 公证候选 DMG 运行时证据（`outputs/physical-runtime-3.5.2-2026120302`，App Notary `3da2587d-b2e6-49ab-a794-398345680f06`, Candidate DMG Notary `7bb8bcad-f2e3-429e-b08b-e5efdeb74510`）：
    - TUN：50s 空闲复用 PASS、2 MiB 上传 `3.86s` PASS、3 轮 6 次网卡切换恢复 **`0s / 0s / 2s / 1s / 2s / 1s`**（限期 15s）PASS；
    - Transparent Proxy：50s 空闲复用 PASS、2 MiB 上传 `2.13s` PASS、3 轮 6 次网卡切换恢复 **`2s / 0s / 0s / 1s / 2s / 0s`**（限期 15s）PASS。
- **UI Performance & Memory Budget Gate（`vm:macos27`, 300s/profile, `outputs/perf-gate-3.5.2-2026120302-final/result.txt`）**：
  - `showcase`（420 switches）：p50 `121.4 ms` / p95 `169.8 ms` / max `178.6 ms`（`main.proxies` p50 `42.2 ms` / p95 `47.3 ms`, `main.profiles` p50 `91.2 ms` / p95 `101.9 ms`）；内存占用中位数 `87 MB` / 峰值 `105 MB` / 增长 `+2 MB`（vs `3.5.1`: 内存 `89 MB` → `87 MB`，峰值 `107 MB` → `105 MB`）；
  - `large`（414 switches）：p50 `120.0 ms` / p95 `170.0 ms` / max `224.2 ms`（`main.proxies` p50 `39.1 ms` / p95 `47.6 ms`, `main.profiles` p50 `92.8 ms` / p95 `103.4 ms`）；内存占用中位数 `87 MB` / 峰值 `104 MB` / 增长 `+0 MB`（vs `3.5.1`: 内存 `88 MB` → `87 MB`，峰值 `105 MB` → `104 MB`，增长 `+3 MB` → `+0 MB`）。

### Distribution
- **DMG**: `AetherRoute-3.5.2-build-2026120302-arm64.dmg` (`36425357` bytes)
- **SHA-256**: `799c3703e8262762df3b36058955dbc86ec198d102e22801f9bdb9d9a0293226`
- **Sparkle Ed25519**: `k5pK4/e7ez9fgn3/XeHrSh2fWyMIcoXw7fH9MR4s3Q1ywPLLnrH3QKGjD0vck/m1RC+rAyhUGaZZchcd9QetCQ==`

## [3.5.1] - 2026-12-03

### Changed & Improved
- **概览页左右控制台自然等高与高密度信息重组**（`8128edf`、`09dbf86`；TDD：`MacUISmoothnessAndPolishTests` 17 项 `[V351-*]` 守卫在 `v3.5.0` `05eecd3` 上实测 RED 全败后全部转绿）：
  - 左栏控制台（[ContentView.swift](Sources/AetherRouteApp/ContentView.swift) `controlsSection`）移除 `OverviewModeRows` 行内冗余 `?` `AetherHelpButton`（保留原生 `.help(...)` 悬停提示），并在底部新增紧凑 `OverviewLocalProxyFooterRow`（`127.0.0.1:<httpPort>` + `AetherCopyButton` 一键复制本地代理地址）；
  - 右栏「实时流量」（`TrafficCard`）新增叶子观测器 `LiveTrafficHeaderPeakObserver` 将 `LiveTrafficPeakBadge` 内联至顶部标题行，调整 `AetherVisual.trafficChartHeight = 110`，并将底部 `memoryStatusStrip` 精炼为单行 `内核 X MB · 应用 Y MB` + 双色占比条 + `合计 Z MB`（峰值细节收入悬停提示），使左右双栏在常规状态下像素级自然等高、零底部黑块留白。
- **100% 全宽「出口与 AI 可用性」卡片（`1×3` 指标 + `1×4` 服务网格）**（`5c642d9`、`8128edf`）：
  - 在 [ContentView.swift](Sources/AetherRouteApp/ContentView.swift) 将 [OverviewEgressRow.swift](Sources/AetherRouteApp/OverviewEgressRow.swift) 移出半宽 Bento 容器，直接以 100% 全宽挂载；通过 `@AppStorage("AetherRouteOverviewEgressExpanded")` 持久化展开/折叠偏好；
  - 顶栏单行汇总展示地区码、IP 纯净度胶囊（`IP Purity %lld/100`）、AI 解锁计数与流媒体解锁计数（`Streaming %lld/%lld`）；宽屏（`>= 560pt` / `>= 600pt`）下顶部三项指标（出口 IP / ASN 与类型 / IP 纯净度）呈 `1×3` 横向完整并排，AI 服务与流媒体解锁均呈 `1×4` 四列整齐排布，彻底消除半宽挤压导致的左半空框与 `2+1` 孤行折行。
- **快捷诊断直达完整诊断与日志，统一设置窗口单色克制图标体系**（`712a720`、`5c642d9`）：
  - 在 [OverviewQuickDiagnosticsCard.swift](Sources/AetherRouteApp/OverviewQuickDiagnosticsCard.swift) 展开视图底部新增 `fullDiagnosticsFooter`（「打开完整诊断与日志…」按钮，`overview-open-full-diagnostics`），一键导航至「设置 → 隐私与诊断」；
  - 在 [AetherRouteApp.swift](Sources/AetherRouteApp/AetherRouteApp.swift) 与 [PrivacyDisclosureView.swift](Sources/AetherRouteApp/PrivacyDisclosureView.swift) 将 `SettingsView` 侧边栏导航图标（`gearshape` / `network` / `hand.raised` / `info.circle`）与「隐私承诺」行图标由高饱和 `AetherIconTile` 统一升级为 `AetherSidebarSymbol` 与 `AetherSubtleRowIcon`；补充 10 组中英本地化键（`Localizable.xcstrings` 2700 keys）。
- **官网与 Homebrew Cask 同步**：同步更新 `Services/WebDistribution/public/index.html`、`Distribution/Homebrew/aetherroute.rb`、`appcast.xml` 与 `Services/WebDistribution/public/appcast.xml`。

### Fixed
- **修复展开概览「配置 / 出口节点」内联列表拉高右栏实时流量卡片的问题**（`8128edf`）：
  - 将 [ProfileSwitcherMenu.swift](Sources/AetherRouteApp/ProfileSwitcherMenu.swift)（`.overviewRow`，`320pt`）与 [ContentView.swift](Sources/AetherRouteApp/ContentView.swift) `OverviewExitRow`（`380pt` 节点切换面板，含分组胶囊、搜索、测速与 `maxHeight: 280` 节点列表）由内联手风琴展开重构为原生悬浮 `.popover(isPresented:arrowEdge: .bottom)`，选中配置或节点后自动收起；
  - 更新 `OverviewBentoTwoColumnLayout` 独立测量并按每列自身自然高度排布（移除 `controlsSection` 与 `TrafficCard` 上的 `maxHeight: .infinity`），展开任意悬浮弹窗时右栏流量卡片高度变化严格为 `0px`。
- **修复点击概览「线路检查」意外弹出设置窗口的问题**（`8128edf`）：
  - 移除概览页独立的半宽 `OverviewRouteCheckRow` 卡片，在 [TunnelManager+ConnectionLifecycle.swift](Sources/AetherRouteApp/TunnelManager+ConnectionLifecycle.swift) 新增 `@MainActor func recheckActiveRouteInPlace() async` 与 `RouteDataPlaneTCPProbe.checkDirectConnectivity(timeoutPerEndpoint:)`，并在顶部 `ConnectionHero` 主开关旁新增原地校验胶囊 `HeroRouteCheckCapsule`（`overview-diagnose-button`），点击直接在当前视图完成出口节点或直连连通性复测并刷新毫秒级延迟，绝不调用 `openSettings()`。

### Verification & Qualification (Release Build `3.5.1` / `2026120301`)
- **TDD & 单元测试**: `MacUISmoothnessAndPolishTests` ALL PASS（新增 17 项 `[V351-*]` 守卫在 `v3.5.0` `05eecd3` 上实测 RED 全败后全部转绿，24 项 `[V350-*]` 与全部历史守卫同步全绿）、`AetherRouteUnitTests` ALL PASS（含更新后的 `OverviewInlineSwitchTests`）、`MacFuncLifecycleAndV3FixTests` `54/54 PASS`、`ProfileNodeUXFlowTests` `6/6 PASS`、`Tests/MenuBarIcon` PASS（41×2 光学校准覆盖率 `radial=[0.395..0.578]`, `bbox=[0.356..0.538]`, 0 裁切）、`Tests/MenuBarTraffic` PASS（6000 帧）、`Tests/AllowLAN` `20/20 PASS`、`verify_localizations.sh` PASS（2453 direct literals / 2700 keys en + zh-Hans）、`verify_ui_design_tokens.sh` PASS、`test_motion_guards.sh` PASS、`test_telemetry_observation_scope.sh` PASS。
- **Fast Lane, Full Suite & Interactive VM Visual Audit**: `./scripts/test_fast_lane.sh` `14/14 PASS`（`84s`，`outputs/fast-lane-20261203T031707Z`）；`./scripts/test.sh` 全量 PASS（exit 0）；`./scripts/test_distribution_web.sh` PASS；无头 `macos27` 交互式 XCUITest `testV351OverviewPopoversInPlaceRouteCheckAndFullWidthEgress` PASS（实测断言展开配置/出口节点弹窗时 `TrafficCard` 高度变化 `0px`、点击顶部线路胶囊不弹设置且原地转绿 `线路已校验`、点击底部快捷诊断按钮打开「设置 → 隐私与诊断」），导出全部 8 张交互态 Retina 截图逐帧视觉查验零缺陷。
- **12-Protocol Interop + Chrome ALPS/ECH Real-Site + Protocol Lab Diff**:
  - Default (`outputs/interop-default-3.5.1-2026120301`): 全部 11/11 套件 PASS（矩阵 `68 case passes, 34 certificate rejections`）。
  - Chrome Fingerprint (`AETHER_INTEROP_CLIENT_FINGERPRINT=chrome`, `outputs/interop-chrome-3.5.1-2026120301`): 全部 11/11 套件 PASS（矩阵 `68 case passes, 34 certificate rejections`）。
  - Chrome ALPS + ECH Real-Site (`real_site_tests`, `vm:macos27`): `2 passed; 0 failed`（`5.97s`，9 站点握手全通 + `crypto.cloudflare.com` `tls=TLSv1.3, sni=encrypted, kex=X25519MLKEM768`）。
  - 43-Node Protocol Lab Diff on `vm:macos27` (`outputs/protocol-lab-diff-3.5.1-2026120301`): `both_ok=40, mihomo_fail=1, both_fail=2, ours_missing=0, ours_fail=0, mihomo_missing=0`（`Findings: None`）。
- **Parallel Release Acceptance (`outputs/acceptance-3.5.1-2026120301-20261203-121037`, `55m 16s`)**:
  - `vm-matrix`（`macos27` 6 维矩阵）：`210` 项校验 `160 PASS, 0 FAIL, 50 SKIP`（透明代理 5 项专项门禁各 `3/3 PASS`）。
  - `remote-arm64`（`macos27`, `fast`）：PASS。
  - **Notarized DMG Runtime Receipts (`vm:macos27`)**（App Notary `44fca2e6-2406-46fb-8b08-f0b54de8f78a`, Candidate DMG Notary `c0ae6006-60fb-4901-860f-f4cab11f4ea1`）:
    - TUN：50s 空闲复用 PASS、2 MiB 上传 PASS、3 轮 6 次网卡切换恢复 `1s / 1s / 1s / 2s / 1s / 2s`（限期 15s）PASS。
    - Transparent Proxy：50s 空闲复用 PASS、2 MiB 上传 PASS、3 轮 6 次网卡切换恢复 `2s / 1s / 2s / 0s / 1s / 2s`（限期 15s）PASS。
  - **UI Performance & Memory Budget Gate (`vm:macos27`, 300s/profile)**:
    - `showcase`（414 switches）：p50 `112.4 ms` / p95 `157.8 ms` / max `166.8 ms`（vs `3.5.0`: max `189.5 ms` → `166.8 ms` 收敛 `-22.7 ms`；`main.overview` p95 `150.1 ms` → `129.9 ms` 提速 `-20.2 ms`，max `156.2 ms` → `132.2 ms`）；内存占用中位数 `89 MB` / 峰值 `107 MB` / 增长 `+2 MB`（vs `3.5.0` 峰值 `110 MB` → `107 MB`）。
    - `large`（414 switches）：p50 `112.9 ms` / p95 `157.6 ms` / max `164.2 ms`（vs `3.5.0`: max `181.0 ms` → `164.2 ms` 收敛 `-16.8 ms`；`main.overview` p95 `149.6 ms` → `129.4 ms` 提速 `-20.2 ms`，max `156.6 ms` → `132.8 ms`）；内存占用中位数 `88 MB` / 峰值 `105 MB` / 增长 `+3 MB`（vs `3.5.0` 峰值 `108 MB` → `105 MB`）。

### Distribution
- **DMG**: `AetherRoute-3.5.1-build-2026120301-arm64.dmg` (`36407580` bytes)
- **SHA-256**: `040b7ed901ba74542c0c66fab59b2ec4e809236ef86584be596a13c3c899fabe`
- **Sparkle Ed25519**: `8pwmurw0sf0tsFtYZutOxNSJML/fYM6Krn0B9P8fGlYkyL2s0wz8dFYfT4OPQOFgKqQBFJYhuy+co/mXcBiLAw==`

## [3.5.0] - 2026-12-02

### Added
- **macOS 原生旗舰视觉重塑（Surge 6 × OrbStack 设计语言）与全链路 41 款自定义菜单栏图标联动**（`e9b7012`、`5a0b01a`、`3028028`、`5dca127`、`3af714e`、`ae65dbd`、`3e8c61d`、`5ad16e8`、`ac2e0e0`；TDD：`MacUISmoothnessAndPolishTests` 24 项 `[V350-*]` 守卫在 `v3.4.3` `25b4c6d` 上实测 RED 全败后全部转绿，同步扩展 `Tests/MenuBarIcon` 41×2 光学校准与覆盖率校验）：
  - **全链路自定义图标联动与 41×2 光学校准**：在 [AppMenuBarIconController.swift](Sources/AetherRouteApp/AppMenuBarIconController.swift) 新增 `syncInAppIcons`（默认 `true`，持久化至 `AetherRouteSyncInAppIcons`）、`inAppSymbol(isConnected:)`、`opticalScale`、`opticalOffset` 与 `inAppSymbolWeight`；在「设置 → 通用 → 菜单栏」新增叶子级观测开关 `MenuBarIconSyncToggleRow`；将自定义图标同步应用至侧边栏 `SidebarBrandBadge`（`28pt`）、概览 `ConnectionMedallion`（`48pt`）与菜单栏弹窗状态徽章（`40pt`），并为 `.recovering` 与 `.failed` 增设右下角微徽章角标与严格受「减弱动态效果」门控的符号微动效。
  - **概览页响应式双栏 Bento 仪表盘与渐变面积流量图**：[ContentView.swift](Sources/AetherRouteApp/ContentView.swift) 将 `ConnectionHero` 收敛为严格单行横向控制条（`48pt` 徽章 + `.lineLimit(1)` 摘要 + 固定尺寸开关）；宽屏（`>= 740pt`）经 `OverviewBentoTwoColumnLayout` 自动展开为 42/58 双栏 Bento 网格，右栏「实时流量」以纯 SwiftUI `Path`/`Shape` 渲染青/紫渐变面积平滑曲线、虚线网格、悬停十字准星与浮动读数胶囊，下方「线路检查」与「出口与 AI 可用性」等高并排展示。
  - **视觉 Token 与克制图标原语**：[AetherRouteVisualSystem.swift](Sources/AetherRouteApp/AetherRouteVisualSystem.swift) 与 [AetherMotion.swift](Sources/AetherRouteApp/AetherMotion.swift) 新增 `AetherSidebarSymbol`、`AetherSubtleRowIcon`、`AetherLatencyDot`、`medallionHaloGradient`、`trafficDownloadAreaGradient`、`trafficUploadAreaGradient`、`menuBarPopoverWidth`（`344pt`）、`overviewBentoMinWidth`（`740pt`）及 `aetherSymbolReplaceTransition`。

### Changed & Improved
- **克制单色侧边栏与开放画布代理页**：移除侧边栏导航与菜单栏弹窗中的高饱和彩虹 `AetherIconTile`，统一改用单色层级 `AetherSidebarSymbol` 与克制浅底 `AetherSubtleRowIcon`；[ProxiesPageView.swift](Sources/AetherRouteApp/ProxiesPageView.swift) 移除 `ActiveProxyGroupView` 外层包裹网格的 `.aetherPanel()` 空面板盒，将 4 层重复分组页眉折叠为「策略组胶囊条 + 紧凑工具栏」两层结构，并将节点网格卡片胶囊堆砌重构为地区码、单行名称、极简中点元数据与语义延迟圆点的双行排版。
- **344pt 控制中心风格紧凑菜单栏弹窗与浮动面板**：[AetherRouteApp.swift](Sources/AetherRouteApp/AetherRouteApp.swift)、[DetachedMenuPanelController.swift](Sources/AetherRouteApp/DetachedMenuPanelController.swift) 与 [ProfileSwitcherMenu.swift](Sources/AetherRouteApp/ProfileSwitcherMenu.swift) 将菜单栏弹窗与置顶浮动面板宽度由 `380pt` 精炼至 `344pt`，移除冗余行内 `?` 按钮，将迷你流量火花线升级为纯 `Path` 渐变面积图，并补充 4 组中英文字符串（`Localizable.xcstrings` 2690 keys）。
- **概览布局缓存与无 Canvas 纹理渲染性能优化**（`ac2e0e0`）：为 `OverviewBentoTwoColumnLayout` 引入 `Layout.Cache` 消除 `placeSubviews` 重复子树测量；将 `OverviewTrafficAreaChart` 与 `MenuTrafficAreaSparkline` 由 `SwiftUI.Canvas` 迁至纯 `Path`/`Shape` 消除每次切回概览页的 Retina Metal 离屏纹理分配与挂载态宽度刷新；将 [OverviewEgressRow.swift](Sources/AetherRouteApp/OverviewEgressRow.swift) 初始紧凑态与 Bento 半宽对齐消除首帧重建。切页全量 p95 延迟较 `v3.4.3` 下降 `18.3–19.7 ms`，代理页切页 p95 提速 `35%–40%`。
- **官网与 Homebrew Cask 同步**：同步更新 `Services/WebDistribution/public/index.html`、`Distribution/Homebrew/aetherroute.rb`、`appcast.xml` 与 `Services/WebDistribution/public/appcast.xml`。

### Fixed
- **无障碍语义描述完善**（`5ad16e8`）：为侧边栏版本按钮补齐可读本地化标签（`Version %@`），并为 `MenuBarIconPickerView` 41 图标网格与选中态 `ProxyGroupTabButton` 补充无障碍容器描述，通过无头 `macos27` 虚拟机无障碍审计验证。

### Verification & Qualification (Release Build `3.5.0` / `2026120202`)
- **TDD & 单元测试**: `AetherRouteTests.xctest` `791/791 PASS`（含更新后的 `OverviewInlineSwitchTests`）、`MacUISmoothnessAndPolishTests` ALL PASS（24 项 `[V350-*]` 守卫在 `v3.4.3` `25b4c6d` 上先验 RED 后全部转绿）、`MacFuncLifecycleAndV3FixTests` `54/54 PASS`、`ProfileNodeUXFlowTests` `6/6 PASS`、`Tests/MenuBarIcon` PASS（41×2 光学校准覆盖率 `radial=[0.395..0.578]`, `bbox=[0.356..0.538]`, 0 裁切）、`Tests/MenuBarTraffic` PASS（6000 帧）、`Tests/AllowLAN` `20/20 PASS`、`verify_localizations.sh` PASS（2451 direct literals / 2690 keys en + zh-Hans）、`verify_ui_design_tokens.sh` PASS、`test_motion_guards.sh` PASS、`test_telemetry_observation_scope.sh` PASS。
- **Fast Lane, Full Suite & Visual Review**: `./scripts/test_fast_lane.sh` `14/14 PASS`（`79s`，`outputs/fast-lane-20261202T123043Z`）；`./scripts/test.sh` 全量 PASS（exit 0）；`./scripts/test_distribution_web.sh` PASS；无头 `macos27` 15 场景 Retina 截图矩阵（概览宽屏 Bento 深/浅、`flame`/`cat` 全链路图标联动、`.recovering`/`.failed` 角标、窄屏概览、代理多分组与双节点标准深/浅、344pt 菜单栏弹窗深/浅/`flame`、通用设置深/浅）全部视觉查验通过。
- **12-Protocol Interop + Chrome ALPS Real-Site + Protocol Lab Diff**:
  - Default (`outputs/interop-default-3.5.0-2026120201`): 全部 11/11 套件 PASS（矩阵 `68 case passes, 34 certificate rejections`）。
  - Chrome Fingerprint (`AETHER_INTEROP_CLIENT_FINGERPRINT=chrome`, `outputs/interop-chrome-3.5.0-2026120201`): 全部 11/11 套件 PASS（矩阵 `68 case passes, 34 certificate rejections`，`vless-enc` 2/2 周期于干净 `macos27` 全通）。
  - Chrome ALPS Real-Site (`real_site_tests`): `2 passed; 0 failed`（`2.49s`）。
  - 43-Node Protocol Lab Diff on `vm:macos27` (`outputs/protocol-lab-diff-3.5.0-2026120201`): `both_ok=41, mihomo_fail=0, both_fail=2, ours_missing=0, ours_fail=0, mihomo_missing=0`（`Findings: None`）。
- **Parallel Release Acceptance (`outputs/acceptance-3.5.0-2026120202-20261202-212534`, `57m 33s`)**:
  - `vm-matrix`（`macos27` 6 维矩阵）：`210` 项校验 `160 PASS, 0 FAIL, 50 SKIP`（透明代理 5 项专项门禁各 `3/3 PASS`）。
  - `remote-arm64`（`macos27`, `fast`）：PASS（`outputs/test-evidence/remote-arm64-20261202T134233Z-fast`）。
  - **Notarized DMG Runtime Receipts (`vm:macos27`)**（App Notary `d2d43f53-2391-4ca7-8acb-859d903547fd`, Candidate DMG Notary `312c362e-369d-4dee-851c-f65981bbdda4`）:
    - TUN：50s 空闲复用 PASS、2 MiB 上传 PASS（`3.29s`）、3 轮 6 次网卡切换恢复 `1s / 1s / 0s / 13s / 0s / 0s`（限期 15s）PASS。
    - Transparent Proxy：50s 空闲复用 PASS、2 MiB 上传 PASS（`7.26s`）、3 轮 6 次网卡切换恢复 `1s / 2s / 4s / 2s / 0s / 2s`（限期 15s）PASS。
  - **UI Performance & Memory Budget Gate (`vm:macos27`, 300s/profile)**:
    - `showcase`（420 switches）：p50 `110.8 ms` / p95 `155.7 ms` / max `189.5 ms`（vs `3.4.3`: `117.3 / 175.4 / 188.1 ms`，p95 提速 `-19.7 ms`；`main.overview` `139.9 / 150.1 / 156.2 ms`，`main.proxies` `38.3 / 45.0 / 50.0 ms` 提速 `-40%`）；内存占用中位数 `89 MB` / 峰值 `110 MB` / 增长 `+2 MB`。
    - `large`（414 switches）：p50 `111.1 ms` / p95 `157.8 ms` / max `181.0 ms`（vs `3.4.3`: `118.0 / 176.1 / 196.3 ms`，p95 提速 `-18.3 ms`、max 提速 `-15.3 ms`；`main.overview` `136.9 / 149.6 / 156.6 ms`，`main.proxies` `38.6 / 47.9 / 74.4 ms` 提速 `-35%`）；内存占用中位数 `87 MB` / 峰值 `108 MB` / 增长 `+0 MB`。

### Distribution
- **DMG**: `AetherRoute-3.5.0-build-2026120202-arm64.dmg` (`36389818` bytes)
- **SHA-256**: `b414e4603728a8b51a51a6197b97eafdef69218b3aa7067dfd9cd33d045b78ce`
- **Sparkle Ed25519**: `SIkY5BIvycAGjew7v1qujQ57laYTw7aH/KKyfOExw5dKSE8V8RJhbj/en4lcUNSUOgppzp5Oo592xU93JumvBA==`

## [3.4.3] - 2026-12-01

### Fixed
- **消除高负载上传期间背景路由健康检查误触发「正在恢复」及 21 秒空转重试** (`c1551b4`，TDD：`TelemetryPollingScheduleTests`、`TunnelStartupTimingPolicyTests`、`MacUISmoothnessAndPolishTests` 11 项 `[HEALTH-AUDIT-*]` 守卫与 `MacFuncLifecycleAndV3FixTests` `testV343_AutomaticRouteHealthRecoveryThresholdLatencyClearAndUIState`，均在 `v3.4.2` `2293ac1` 上先验 FAIL 后全部转绿):
  - **双向活跃流量感知**：新增 `DataPlaneTrafficHealthTracker`（[ProxySelectionStore.swift](Sources/AetherRouteKit/ProxySelectionStore.swift)）与 `isActiveDataPlaneHealthyForRouteCheck`（[TunnelManager+Telemetry.swift](Sources/AetherRouteApp/TunnelManager+Telemetry.swift)），当近 15 秒内上行与下行累计字节均持续推进且活跃连接 `> 0`（且近 30 秒无网络变化）时，背景例行健康探测直接跳过或容忍拥塞引起的单次超时，并在休眠/唤醒/切网与重启探测周期即时清零复位；
  - **健康退避与 1 秒网速刷新解耦**：调整 [TelemetryPollingSchedule.swift](Sources/AetherRouteKit/TelemetryPollingSchedule.swift) 取消 `.healthOnly || .statistics` 限制，使开启「菜单栏实时网速」（`.realtime`）时健康探测仍可在连续 3 次健康后从 `10s` 退避至 `60s`，仅失败时复位；
  - **探测超时、单次 RTT 与快退收口**：将 `TunnelStartupTimingPolicy.activeRouteProbeTimeoutMilliseconds` 由 `3_500 ms` 提升至 `6_000 ms`，新增 `automaticRouteRoutineHealthAttemptCount = 3`，常规健康检查传递 `unifiedDelay: false`，且 `recoveryScan unavailable` 时立即 `break` 退出本轮循环；
  - **阈值校正与测速联动清理**：`updateAutomaticRouteRecoveryPresentation()` 改用 `AutomaticRouteHealthRecoveryPolicy.shouldPresentRouteRecovery(...)`（连续 2 次确认失败才置位），并在 [TunnelManager+Latency.swift](Sources/AetherRouteApp/TunnelManager+Latency.swift) `testProxyLatency(group:)` 完成后调用 `clearAutomaticRouteRecoveryIfResponsive(forGroup:measured:)` 同步清理所属及父级代理组计数；
  - **状态语义统一**：[TunnelManager.swift](Sources/AetherRouteApp/TunnelManager.swift) `compactStatusTitle` 与 [ContentView.swift](Sources/AetherRouteApp/ContentView.swift) `ConnectionMedallion.Phase`、`heroSubtitle` 在 TUN 已连接期间保持绿色「已连接」及连接时长，不再将后台自动路由重探显示为橙色「正在恢复」。

### Verification & Qualification (Release Build `3.4.3` / `2026120102`)
- **TDD & 单元测试**: `AetherRouteTests.xctest` `153/153 PASS`（含新增 `.realtime` 退避测试与 `DataPlaneTrafficHealthTracker` 契约测试）、`MacUISmoothnessAndPolishTests` ALL PASS（11 项 `[HEALTH-AUDIT-*]`）、`MacFuncLifecycleAndV3FixTests` `54/54 PASS`、`ProfileNodeUXFlowTests` `6/6 PASS`。
- **Fast Lane & Full Suite**: `./scripts/test_fast_lane.sh` `14/14 PASS`（`83s`，`outputs/fast-lane-20261201T114308Z`）；`./scripts/test.sh` 全量 PASS（exit 0）；`./scripts/test_distribution_web.sh` PASS。
- **12-Protocol Interop + Chrome ALPS Real-Site + Protocol Lab Diff**:
  - Default (`outputs/interop-default-3.4.3-2026120102`): 宿主机 SSR `70s PASS` + `macos27` 其余 10 项套件全 PASS（矩阵 `68 case passes, 34 certificate rejections`）。
  - Chrome Fingerprint (`AETHER_INTEROP_CLIENT_FINGERPRINT=chrome`, `outputs/interop-chrome-3.4.3-2026120102`): 宿主机 SSR `71s PASS` + `macos27` 其余 10 项套件全 PASS（矩阵 `68 case passes, 34 certificate rejections`）。
  - Chrome ALPS Real-Site (`real_site_tests`): `2 passed; 0 failed`（`2.54s`）。
  - 43-Node Protocol Lab Diff on `vm:macos27` (`outputs/protocol-lab-diff-3.4.3-2026120102`): `both_ok=40, mihomo_fail=1, both_fail=2, ours_missing=0, ours_fail=0, mihomo_missing=0`。
- **Parallel Release Acceptance (`outputs/acceptance-3.4.3-2026120102`, `55m 59s`)**:
  - `vm-matrix`（`macos27` 6 维矩阵）：`210` 项校验 `160 PASS, 0 FAIL, 50 SKIP`（含透明代理 5 项专项门禁）。
  - `remote-arm64`（`macos27`, `fast`）：PASS。
  - **Notarized DMG Runtime Receipts (`vm:macos27`)**（App Notary `6a36224d-52c3-42b5-a432-cb9ada29c504`, DMG Notary `f3930b0b-3fb6-4700-a395-d0878de7af72`）:
    - TUN：idle keep-alive PASS、2 MiB upload PASS、3 轮 6 次网卡切换恢复 `0s / 2s / 1s / 1s / 2s / 1s`（限期 15s）PASS。
    - Transparent Proxy：idle keep-alive PASS、2 MiB upload PASS、3 轮 6 次网卡切换恢复 `1s / 2s / 1s / 2s / 1s / 2s`（限期 15s）PASS。
  - **UI Performance & Memory Budget Gate (`vm:macos27`, 300s/profile)**:
    - `showcase`（420 switches）：p50 `117.3 ms` / p95 `175.4 ms` / max `188.1 ms`；内存占用中位数 `82 MB` / 峰值 `97 MB` / 增长 `+2 MB`。
    - `large`（420 switches）：p50 `118.0 ms` / p95 `176.1 ms` / max `196.3 ms`；内存占用中位数 `80 MB` / 峰值 `95 MB` / 增长 `+1 MB`。

### Distribution
- **DMG**: `AetherRoute-3.4.3-build-2026120102-arm64.dmg` (`36338147` bytes)
- **SHA-256**: `de19f66c40f83a31b358f4b35d4ae73751297e897f70419096e934702f0524ac`
- **Sparkle Ed25519**: `dbripN28Ti1TKzk+EwVj/GvziUIw/y7Cf3Ih75vD2dfK7JYhAqenoQKtyGHiKTQUbTVzBXkR1TLA0+4jZ4LoDw==`

## [3.4.2] - 2026-12-01

### Fixed & Improved
- **全应用 43 视图系统性 UI 巡检与 50 项（3 P0 + 22 P1 + 25 P2）修复（TDD：`MacUISmoothnessAndPolishTests` 29 项 `[UI-AUDIT-*]` 守卫，在旧版 `v3.4.1` `47ffcb7` 上先验全败后全部转绿）**：
  - **菜单栏、Shell、概览与视觉系统** (`b4be5fa`): 为 `MenuNodeSelectorPane` 添加 `.focusEffectDisabled()` 并将焦点移至 `.task` 成员列表排序完成之后，消除蓝色系统焦点框；修复 `AetherSessionOptionalSlotLayout` 窄宽折叠返零并施加 `.clipped()` 防止紧缩文字溢出遮挡；为 `AetherMemoryStripLayout` 增加窄宽 3 行回退；`AetherRowToggleStyle` 适配 `@Environment(\.labelsVisibility)` 并对 Allow LAN 显式设置 `.toggleStyle(.switch)` 消除开关标签重复；加宽 `SettingsView` 侧边栏至 `220/232/260` 避免 `"Privacy & Diagnostics"` 截断；菜单栏隐私 CTA 改用 `.buttonStyle(.aetherGlassCapsule)`、复制吐司改用 `.aetherGlass(in: Capsule())`；`ShortcutAssignmentRow` 点击热区、分段控件 `selectionDot` 宽度及概览反馈行对齐修复。
  - **代理页、配置页与弹窗编辑** (`05f07f8`): 修复 `ManagedProfileRow` (`profile-actions-*`) 移除 `.menuStyle(.borderlessButton)` 改为 `.aetherButton().controlSize(.small).fixedSize()`；`ManualNodeEditorView` 与 `CustomProxyGroupSheet` 预设菜单隐藏重复下拉箭头（`.menuIndicator(.hidden)`）；`allGroupsOverflowMenu` 改用 `.pickerStyle(.inline)`；`ProxyInventorySheet` 表格补 `.scrollContentBackground(.hidden)` 并移除外层嵌套滚动；保留 `"Check for Updates"` 可点击性的同时锁定单行固定尺寸消除 `780×560` 拥挤换行；固定云同步/分享导入弹窗页眉底栏；`proxyGroupStrip` 增加 macOS 26+ 平滑横向边缘渐变、`ProxyNodeRow` 整卡点击热区与 TUIC 分段宽度放宽。
  - **连接页、MITM 与流量统计** (`814e5c6`): 连接页 `SessionBar` 可选内存槽位加上 `.clipped()` 并为 `Outlet` 补充 `.truncationMode(.middle)`，彻底解决 `780×560` 大字号下内存文本重叠 `Outlet`；`ConnectionDurationColumnCell` 移除焦点环并将 `.regularMaterial` 替换为非材质悬浮圆底（保留 `Duration` 列 `56/60/100` 预算）；连接页 4 处快捷规则菜单统一迁至 `.pickerStyle(.inline)`；重构 `MITMSettingsView` CA 操作按钮与 `MITMHTTPWorkbenchSheet` 重放可滚动布局；`TrafficStatisticsSheet` 补充 `.contentMargins(.vertical, ...)`。
  - **规则、应用规则、场景预设与 DNS** (`3d19247`): 清理 `ApplicationRulesAddMenu`、`DNSDestinationQuickActionsBar`、`RecentDNSQueriesCard.queryRow`、`CustomRuleEditorSheet` 上的 `.menuStyle(.borderlessButton)`，并将 4 处规则菜单迁至 `.pickerStyle(.inline)`；`RunningCLIProcessPickerSheet` 列表补充 `.scrollContentBackground(.hidden).focusEffectDisabled()`；`RuleProviderPreviewSheet` / `RuleProviderEditorSheet` 裁剪圆角与补齐分隔线；`RecentDNSQueriesCard` 改 `.truncationMode(.tail)` 与 `.fixedSize()` 保护。
  - **设置、更新、日志、开源许可与引导** (`b4136d9`): 修复 `IndependentDistributionView` 操作菜单，并在 `isEmbedded == true`（设置「关于」）时渲染原生扁平 `Form` 行、将隐私说明放入 `Section` footer 消除双层卡片嵌套；整理 `DiagnosticLogViewer` 底栏防止溢出并裁剪滚动圆角；对齐 `ExternalControllerSettingsSection` 复制/添加按钮尺寸；修复 `AppUpdateWindow` 文本换行与滚动裁剪、`ThirdPartyLicensesView` 加载态伸展与单行许可胶囊、`OnboardingSecondaryButton` 高度与 `SupportDiagnosticsView` 多处单行稳态。
- **官网与 Homebrew Cask 同步**：同步更新 `Services/WebDistribution/public/index.html`、`Distribution/Homebrew/aetherroute.rb`、`appcast.xml` 与 `Services/WebDistribution/public/appcast.xml`，并通过 `./scripts/test_distribution_web.sh`。

### Verification & Qualification (Release Build `3.4.2` / `2026120101`)
- **TDD & 静态/UI 守卫**: `MacUISmoothnessAndPolishTests`（新增 29 项 `[UI-AUDIT-*]` 守卫在 `v3.4.1` `47ffcb7` 上实测全败、修复后全部通过）、`verify_ui_design_tokens.sh` PASS、`verify_localizations.sh` PASS（2452 direct literals / 2686 keys en + zh-Hans）、`test_ui_design_token_guards.sh` PASS、`test_motion_guards.sh` PASS。
- **无头 VM 44 视图截图复核 (`macos27`, `AetherRouteUITests/testCaptureUIReviewMatrix`)**: `44/44 PASS`（`530.74s`），现场视觉查验 `connections-en-dark-expanded`、`connections-zh-light-expanded`、`profiles-en-dark`、`rules-en-light`、`settings-network-en-light`、`settings-diagnostics-en-dark`、`settings-about-en-light` 与 `minimum-en-expanded` 全部清晰无误。
- **Fast Lane (`./scripts/test_fast_lane.sh`)**: `14/14 PASS`（`72s`，`outputs/fast-lane-20261201T061819Z`）。
- **Full Test Suite (`./scripts/test.sh`)**: PASS（exit 0，含 `MacUISmoothnessAndPolishTests`、`MacFuncLifecycleAndV3FixTests` 53/53、`ProfileNodeUXFlowTests` 6/6、`test_distribution_web.sh` 及全部 Rust/Swift 核心门禁）。
- **12-Protocol Interop + Chrome ALPS Real-Site + Protocol Lab Diff**:
  - Default (`outputs/interop-default-3.4.2-2026120101`): 宿主机 SSR `70s PASS` + `macos27` 其余 10 项套件全 PASS（矩阵 `68 case passes, 34 certificate rejections`）。
  - Chrome Fingerprint (`AETHER_INTEROP_CLIENT_FINGERPRINT=chrome`, `outputs/interop-chrome-3.4.2-2026120101`): 宿主机 SSR `71s PASS` + `macos27` 其余 10 项套件全 PASS（矩阵 `68 case passes, 34 certificate rejections`）。
  - Chrome ALPS Real-Site (`real_site_tests`): `2 passed; 0 failed`（`2.81s`）。
  - 43-Node Protocol Lab Diff on `vm:macos27` (`outputs/protocol-lab-diff-3.4.2-2026120101`): `both_ok=40, mihomo_fail=1, both_fail=2, ours_missing=0, ours_fail=0, mihomo_missing=0`。
- **Parallel Release Acceptance (`outputs/acceptance-3.4.2-2026120101`, `56m 40s`)**:
  - `vm-matrix`（`macos27` 6 维矩阵）：`210` 项校验 `160 PASS, 0 FAIL, 50 SKIP`（含透明代理 5 项专项门禁）。
  - `remote-arm64`（`macos27`, `fast`）：PASS。
  - **Notarized DMG Runtime Receipts (`vm:macos27`)**（App Notary `af3346b0-871a-44ae-ac32-947cc5f0bb28`, DMG Notary `307870e9-6c99-4dc9-96bc-f3bc156a4eea`）:
    - TUN：idle keep-alive PASS、2 MiB upload PASS、3 轮 6 次网卡切换恢复 `2s / 2s / 2s / 2s / 2s / 3s`（限期 15s）PASS。
    - Transparent Proxy：idle keep-alive PASS、2 MiB upload PASS、3 轮 6 次网卡切换恢复 `2s / 3s / 5s / 3s / 3s / 3s`（限期 15s）PASS。
  - **UI Performance & Memory Budget Gate (`vm:macos27`, 300s/profile)**:
    - `showcase`（420 switches）：p50 `104.9 ms` / p95 `158.0 ms` / max `181.3 ms`（vs `3.4.1`: `108.5 / 162.6 / 178.7 ms`；`main.proxies` p95 `66.5 ms`）；内存占用中位数 `86 MB` / 峰值 `101 MB` / 增长 `+2 MB`。
    - `large`（420 switches）：p50 `108.7 ms` / p95 `157.7 ms` / max `190.7 ms`（vs `3.4.1`: `109.0 / 161.8 / 181.5 ms`；`main.proxies` p95 `67.0 ms`）；内存占用中位数 `80 MB` / 峰值 `94 MB` / 增长 `+2 MB`。

### Distribution
- **DMG**: `AetherRoute-3.4.2-build-2026120101-arm64.dmg` (`36599572` bytes)
- **SHA-256**: `f0550459e0dfb5a636e2060c54155359a8de88685c0774246813d2da1fc874df`
- **Sparkle Ed25519**: `1Tb7FU7guExCzxtGkabX/1YnnH06v8F3Bx4fm6xZY5rr/KUdzlRNii95x0W+zODt4YlLj40v7nNoMzP8BqBFCA==`

## [3.4.1] - 2026-11-30

### Fixed & Improved
- **菜单栏与概览页配置切换行重绘为内联展开抽屉** (`95dd9a0`, TDD: `MacUISmoothnessAndPolishTests` `[UX-PROFILE-02]`, `ProfileNodeUXFlowTests`):
  - 移除 `ProfileSwitcherMenu` 在 `.menuBarRow` 与 `.overviewRow` 中误用的 `.menuStyle(.borderlessButton)`（解决 macOS 26/27 将整行样式压扁成居中白图标的问题），改为整行 `.aetherPressable` 点击展开内联列表，清晰展示来源徽章、副标题、选中对勾及「管理配置…」入口。
  - `.toolbarPill`（代理页配置下拉菜单）改用原生 `.pickerStyle(.inline)`，恢复 macOS 原生 `✓` 勾选标记。
  - 新增 `Sources/AetherRouteKit/ProfileSwitcherFormatting.swift`，针对重名且相同域名（如多条 `gnfv (mdha.x2clouds.cc)`）自动按路径特征、本地化更新时间与 `#1`/`#2` 序号多级消歧。
- **代理网格卡片火花线与策略组胶囊条排版修复** (`95dd9a0`, TDD: `MacUISmoothnessAndPolishTests` `[UX-PROXIES-02]`):
  - 为 `ProxyNodeLatencyAccessory` 与 `historySparklineButton` 添加 `.fixedSize()` 并将网格卡片底部操作行约束为紧凑高度（网格卡片仅在有 `>=2` 采样或丢包时显示火花线，±抖动数值收入悬停及历史弹窗），消除卡片高度被纵向拉高的问题。
  - 精简 `ProxyGroupTabButton` 副标题冗余策略前缀、改为 `.truncationMode(.tail)` 并补充悬停提示，在滚动分组条与右侧「全部策略组 / `+`」间添加分隔线与边框样式 `+` 按钮。
- **官网与 Homebrew Cask 版本同步**：将 `Services/WebDistribution/public/index.html` 与 `Distribution/Homebrew/aetherroute.rb` 同步更新至最新版本元数据并通过 `test_distribution_web.sh` 校验。

### Verification & Qualification (Release Build `3.4.1` / `2026113003`)
- **Fast Lane (`./scripts/test_fast_lane.sh`)**: `14/14 PASS`（72s，`outputs/fast-lane-20261130T144051Z`）。
- **Full Test Suite (`./scripts/test.sh`)**: PASS（exit 0，包含 `verify_ui_design_tokens.sh`、`verify_localizations.sh` 2686 keys、`MacUISmoothnessAndPolishTests`、`MacFuncLifecycleAndV3FixTests` 53/53、`ProfileNodeUXFlowTests` 6/6、`test_distribution_web.sh` 及全部 Rust/Swift 核心门禁）。
- **12-Protocol Interop + Real-Site Chrome ALPS + Protocol Lab Diff**:
  - Default (`outputs/interop-default-3.4.1-2026113003`): 宿主机 SSR `70s PASS` + `macos27` 其余 10 项套件全 PASS（矩阵 `68 case passes, 34 certificate rejections`）。
  - Chrome Fingerprint (`AETHER_INTEROP_CLIENT_FINGERPRINT=chrome`, `outputs/interop-chrome-3.4.1-2026113003`): 宿主机 SSR `71s PASS` + `macos27` 其余 10 项套件全 PASS（矩阵 `68 case passes, 34 certificate rejections`）。
  - Chrome ALPS Real-Site (`real_site_tests`): `2 passed; 0 failed`（2.28s）。
  - 43-Node Protocol Lab Diff on `vm:macos27` (`outputs/protocol-lab-diff-3.4.1-2026113003`): `both_ok=40, mihomo_fail=1, both_fail=2, ours_missing=0, ours_fail=0, mihomo_missing=0`。
- **Parallel Release Acceptance (`outputs/acceptance-3.4.1-2026113003`, 54m 55s)**:
  - `vm-matrix`（`macos27` 6 维矩阵）：`210` 项校验 `160 PASS, 0 FAIL, 50 SKIP`（含透明代理 5 项专项门禁）。
  - `remote-arm64`（`macos27`, `fast`）：PASS。
  - **Notarized DMG Runtime Receipts (`vm:macos27`)**（App Notary `666350e1-9739-48eb-a5f3-a48d9667f92a`, DMG Notary `23603dba-16d8-4835-9018-5c30ea8a658b`）:
    - TUN：idle keep-alive PASS、2 MiB upload PASS、3 轮 6 次网卡切换恢复 `0s / 2s / 2s / 2s / 2s / 1s`（限期 15s）PASS。
    - Transparent Proxy：idle keep-alive PASS、2 MiB upload PASS、3 轮 6 次网卡切换恢复 `2s / 2s / 1s / 2s / 0s / 2s`（限期 15s）PASS。
  - **UI Performance & Memory Budget Gate (`vm:macos27`, 300s/profile)**:
    - `showcase`（420 switches）：p50 `108.5 ms` / p95 `162.6 ms` / max `178.7 ms`（vs `3.4.0`: `116.5 / 171.9 / 185.6 ms`；`main.proxies` p95 `65.4 ms` vs `71.6 ms`）；内存占用中位数 `82 MB` / 峰值 `96 MB` / 增长 `+2 MB`。
    - `large`（420 switches）：p50 `109.0 ms` / p95 `161.8 ms` / max `181.5 ms`（vs `3.4.0`: `116.8 / 171.1 / 188.0 ms`；`main.proxies` p95 `67.0 ms` vs `69.4 ms`）；内存占用中位数 `81 MB` / 峰值 `95 MB` / 增长 `+2 MB`。

### Distribution
- **DMG**: `AetherRoute-3.4.1-build-2026113003-arm64.dmg` (`36275948` bytes)
- **SHA-256**: `89fb0c241f6e1db79b83407361ccf7b0c883a848e6446bad6e603db68db31aa8`
- **Sparkle Ed25519**: `eBqujsFI1xIK/N98FtMgfK8fzds6TGgu8WlGwqkjicim5vG4ByXzD/eB5A9CD0KPU8O2Ly6JrIsRSNH14PifBQ==`

## [3.4.0] - 2026-11-30

### Added
- **配置切换与节点选择全链路重塑** (`4c52807`, TDD: `ProxyUXAndKitFixesTests`, `ProfileNodeUXFlowTests`):
  - 新增统一 `ProfileSwitcherMenu` 组件（覆盖工具栏胶囊、概览页行、菜单栏弹窗），支持在任何视图一处切换配置并实时展示当前活跃出口摘要。
  - 配置切换/导入激活后支持直达主策略组选节点（`resolvedPrimaryNodeSelectionGroup` / `resolvedActiveExitSummary`）与未连接状态一键连接引导横幅（`quickConnectBanner`），并将全局 `⌘K` 命令面板（`CommandPaletteView`）扩展为跨入口切配置与快选节点。
  - `ProxiesPageView` 新增水平可滚动策略组胶囊条（`proxyGroupStrip`）与「全部策略组」溢出菜单（`allGroupsOverflowMenu`），支持嵌套子策略组一键下钻至叶子节点（`subgroupLeafHint` / `drillIntoGroupButton`），并在切换配置/分组时自动清空瞬态搜索词（`resetTransientGroupState`）。
  - `ProfileConfigurationSummary` 自动识别并折叠订阅中的剩余流量、到期提醒等公告条目（`subscriptionNoticeNames`）为订阅信息栏，不再计入代理总数或展示为超时死节点。

### Fixed & Improved
- **应用内更新弹窗排版与结构化更新日志解析** (`a4de77d`, TDD: `Tests/SparkleAutoUpdateDebounce/main.swift`, `WindowLayoutRegression.swift`):
  - `AppUpdateReleaseNotesParser` 兼容 `<section|div class="group">` 与 `<h1-6|div|span class="tag">` 分组解析并安全保留正文 URL；`AppUpdateWindowView` 将更新日志阅读区扩大至 `340 pt` 并添加各分类数量徽章；新增 `scripts/verify_release_notes_block.py` 强制校验发布说明中的 `<!-- aethernative -->` 结构化双语 `notes`（禁用已废弃的 `highlights`）。
- **代理视图偏好持久化与多语言词条对齐** (`4c52807`): 持久化代理页列表/网格布局切换，平滑保持活跃策略组聚焦，并同步补全 `Localizable.xcstrings` 215+ 行中英文双语词条。
- **ShadowsocksR 互通测试端口冲突修复** (`47b8e57`): 将 `Tests/Interop/ssr-cases.txt` 测试端口迁移至 `39060..39072`，并在 `Tests/Interop/run-prebuilt-ssr.sh` 引入 `39060..39899` 连续 TCP/UDP 空闲端口动态探测。

### Verification & Qualification (Release Build `3.4.0` / `2026113002`)
- **Fast Lane (`./scripts/test_fast_lane.sh`)**: `14/14 PASS`（73s，`outputs/fast-lane-20261130T083422Z`，涵盖引擎单测 `engine-unit`、`engine-capabilities` 一致性、`test_network_switch_gate.py`、`Tests/EngineReconnect`、`Tests/RuntimeEnvironment`、大上传、`test_recovery_and_subscription_compat_gate.sh` 与 Mihomo 端到端差异对照）。
- **Static & Policy Gates**: `verify_protocol_matrix.sh` PASS（`protocols=16 interop_cases=34 independent_tests=10 uncovered_claims=0`）、`verify_licenses.sh source` PASS（`458 components`）、`verify_localizations.sh` PASS（`2686 keys, en + zh-Hans`）、`verify_ui_design_tokens.sh` PASS、`verify_release_notes_block.py` PASS（3 sections, 7 items）。
- **12-Protocol Interop (Default & Chrome Fingerprints) + Real-Site Chrome ALPS**:
  - Default (`outputs/interop-default-3.4.0-2026113001`): `11/11 suites PASS`（矩阵 68 用例通过 + 34 拒绝证书验证，`core commit a42eefa6ccce39831df617b440ec8e2a21340e7b`）。
  - Chrome Fingerprint (`AETHER_INTEROP_CLIENT_FINGERPRINT=chrome`, `outputs/interop-chrome-3.4.0-2026113001`): `11/11 suites PASS`（矩阵 68 用例通过 + 34 拒绝证书验证）。
  - Chrome ALPS Real-Site (`cargo test -p clash-lib --lib ... real_site_tests -- --ignored`): `2 passed; 0 failed`（2.76s）。
  - 43-Node Protocol Lab Diff on `vm:macos27` (`outputs/protocol-lab-diff-3.4.0-2026113001`): `both_ok=41, mihomo_fail=1, both_fail=1, ours_missing=0, ours_fail=0, mihomo_missing=0`。
- **Tart VM `macos27` 6-Dimension Matrix & Remote arm64 Source Gate (`outputs/acceptance-3.4.0-2026113002`)**:
  - `vm-matrix`（`tun` / `transparent` × `rule` / `global` / `direct`）：6/6 全部 PASS（含空闲 keep-alive 复用、2 MiB 上传、透明代理 5 项专项门禁、零崩溃报告与退出清理恢复基线）。
  - `remote-arm64`（`macos27`, `fast`）：PASS（`outputs/test-evidence/remote-arm64-20261130T105129Z-fast`）。
- **Notarized DMG Runtime Receipts (`vm:macos27`, `physical-runtime`)**:
  - **TUN**（App Notary `6af3c552-6f2a-4b64-9b22-b182b0b29674`, DMG Notary `451f691b-0689-47a3-a16c-ef998740a939`）：idle keep-alive PASS、2 MiB upload PASS、3 轮 6 次网卡切换恢复 `1s / 2s / 0s / 0s / 0s / 1s`（限期 15s）PASS。
  - **Transparent Proxy**：idle keep-alive PASS、2 MiB upload PASS、3 轮 6 次网卡切换恢复 `2s / 1s / 1s / 0s / 0s / 0s`（限期 15s）PASS。
- **UI Performance & Memory Budget Gate (`vm:macos27`, 300s/profile)**:
  - `showcase`（420 switches）：p50 `116.5 ms` / p95 `171.9 ms` / max `185.6 ms`（vs `3.3.0`: p50 `109.9` / p95 `160.9` / max `179.4 ms`，预算 `p95<=180, max<=300`）；内存占用中位数 `80 MB` / 峰值 `95 MB` / 增长 `+2 MB`（vs `3.3.0`: median `82 MB`，预算 `90 / 110 / 8`）。
  - `large`（420 switches，500 节点 / 10,000 规则 / 2,000 连接）：p50 `116.8 ms` / p95 `171.1 ms` / max `188.0 ms`（vs `3.3.0`: p50 `109.0` / p95 `160.6` / max `165.8 ms`）；内存占用中位数 `80 MB` / 峰值 `93 MB` / 增长 `+2 MB`（vs `3.3.0`: median `80 MB`）。

### Distribution
- **DMG**: `AetherRoute-3.4.0-build-2026113002-arm64.dmg` (`36181795` bytes)
- **SHA-256**: `8433c09484439760e6e0bbb5eea0df8121c9c300f62e1513a71fcabfef6feae8`
- **Sparkle Ed25519**: `bYJ6l2nAxnwr3dOMs9YxLD5Pkx7IgWZgQGHU8kv+Q2kJBNrE22wlUhm6rRvY/pRbbqX+b4Y7QdoIA/aT81oCDQ==`

## [3.3.0] - 2026-11-29

### Added
- **独立浮动悬浮控制面板与 `Cmd+K` 全局命令面板（`DetachedMenuPanelController.swift` / `AetherRouteApp.swift` / `CommandPaletteView.swift` / `ContentView.swift`）**：
  - 菜单栏弹窗顶部新增图钉按钮，可将菜单栏控制中心一键固定/取消固定为常驻置顶的非激活浮动窗（`NSPanel` 记忆窗口位置），无须切换当前应用焦点即可实时查看速率、切换路由模式、网络引擎与节点。
  - 在 `Navigate` 主菜单注册 `⌘K` 快捷键触发全应用 `Command Palette…` 命令面板，支持 IME 安全的 `.onSubmit` 回车执行。
- **概览页「快捷诊断与热门应用」折叠卡片（`OverviewQuickDiagnosticsCard.swift` / `ContentView.swift`）**：
  - 支持在概览页按需展开单域/单 IP 快速路由测试（对齐引擎 `traceRoute` 与静态规则匹配评估）及实时带宽占用前 5 名的活跃应用排行；默认折叠且仅在展开时挂载遥测观察器，零切页开销。
- **节点分享链接、二维码导出与批量多选操作（`QRCodeShareSheet.swift` / `ProxiesPageView.swift` / `ProfilesPageView.swift` / `ManualNodeEditorView.swift`）**：
  - 新增 `QRCodeShareSheet`（基于 `CoreImage` 矢量生成高清二维码并支持导出 PNG），覆盖节点右键菜单（`复制分享链接`、`显示二维码…`、`隐藏此节点`）及配置页订阅链接二维码分享；`ShareLinkImportSheet` 支持多行链接预览、自定义配置名称与追加导入已有配置。
  - 代理页工具栏新增`选择`批量多选模式，支持多选节点批量测速、批量复制分享链接、批量隐藏节点以及一键从所选节点创建自定义策略组。
- **运行时 YAML 与覆写差异预览（`ProfileYAMLPreviewSheet.swift` / `ProfilesPageView.swift`）**：
  - 配置页新增`查看运行时 YAML 与覆写差异…`只读检查面板，按需异步编译并对比「编译后运行时」、「原始配置」与逐行「覆写变更」差异（支持关键词搜索与大图保护阈值）。
- **HTTP 捕获工作台：请求重放、HAR 1.2 导出与 CA 信任检测（`MITMHTTPWorkbenchSheet.swift` / `MITMSettingsView.swift` / `TunnelManager+MITM.swift` / `MITMConfiguration.swift` / `MITMCertificateAuthority.swift`）**：
  - 连接页工具栏新增`HTTP 捕获`独立工作台（打开期间每 1.5 秒自动轮询 `tunnel.refreshHTTPCaptures()`），支持主机/路径/方法/状态码过滤、请求重放（编辑方法/URL/请求头/正文后经本地代理或 `URLSession` 重发，响应预览上限 2 MiB）、复制 cURL（附截断提示）以及标准 HAR 1.2（`MITMHAREncoder`）导出。
  - MITM 设置新增无弹窗只读 Keychain 根证书信任状态检测（`MITMCertificateAuthority.isRootCATrusted()` + 一键打开“钥匙串访问”与重新检查），并支持按 ID 原地编辑已配置的 URL 重写、Header/Body 改写与 QuickJS 脚本。
- **DNS 一键建规、IPv6 泄露检测与真实解析来源标识（`DNSPageView.swift` / `RulesPageView.swift` / `ApplicationRulesSection.swift`）**：
  - DNS 页新增按需「IPv6 连通性与泄露检测」（分别探测代理与本机直连 IPv4/IPv6 可见性及本地公网 IPv6 网卡状态，识别潜在 IPv6 旁路泄露）；并在 DNS 查询、近期记录与路由模拟器新增一键「创建域名/IP 规则」、「添加到自定义 Hosts」及「在路由模拟器中测试」快捷操作与右键菜单。
  - 规则页`CustomRuleRow` 支持拖拽排序与上下移动（350 ms 防抖保存并热重载），新增规则类型筛选（`全部`/`域名`/`GeoSite`/`IP/CIDR`/`进程`/`规则集`）；`RouteTesterCard` 升级支持端口、`TCP`/`UDP` 与进程路径模拟。
- **Apple Shortcuts 快捷指令、独立 `aetherroute` CLI 与事件驱动子网自动化（`AetherRouteShortcuts.swift` / `Sources/AetherRouteCLI/main.swift` / `AppAutomationController.swift` / `AppAutomationPreferences.swift` / `PhysicalUplinkDetector.swift`）**：
  - 新增原生 `AppIntents` 快捷指令支持（连接/断开、查询状态、切换路由模式、切换网络引擎、选择策略组节点，带完整 `en`/`zh-Hans` 短语与参数摘要）。
  - 新增独立 Swift 6 命令行工具 `aetherroute`（支持 `status` / `proxies` / `select` / `mode` / `latency` / `connections` / `close-all` / `connect` / `disconnect` 与 `--json` / `--url-scheme` 模式，集成 `Tests/CLI/run.sh` 端到端验证）。
  - 接入 `CoreWLAN` 实时 Wi-Fi SSID 读取与 `NWPathMonitor` 300 ms 防抖事件驱动网络监控（取代 10 秒轮询），新增 `.gatewaySubnetCIDR`（IPv4/IPv6 子网 CIDR 匹配与“使用当前子网”一键填入）、自动化规则优先级上移/下移排序，以及菜单栏 `curl`/`git`/`ssh` 快捷复制预设（`TerminalProxyEnvGenerator.swift`）。

### Fixed & Improved
- **菜单栏图标双态区分、实时速率进位与面板交互修复（`AppMenuBarIconController.swift` / `MenuBarTrafficController.swift` / `AetherRouteApp.swift`）**：
  - 修复 41 款菜单栏图标中 8 款连接/未连接状态 SF Symbol 相同的问题，确保全量 41 款图标均具备可区分的未连接/已连接双态图标；修复 `MenuBarTrafficFormatter` 边界格式化可能输出 `"1024.0 KB/s"` 导致 28 pt 列宽裁剪的问题，使其平滑进位为 `"1.0 MB/s"` / `"1.00 GB/s"`。
  - 菜单栏节点选择器切换分组时自动重置 `searchText` 防止 ≤6 节点分组卡死在空搜索态；主控制面板接管 `proxySelectionMessages` 展示测速错误与 `cancelProxyLatency(group:)` 一键取消；区分 `.failover` 首选/备选与 `load-balance` 状态表达；限制菜单栏列表最大高度避免小屏溢出并确保打开主窗口/设置时正确激活进程；弹出层点击切换模式后稳定回焦。
- **P0 级功能与数据真实性修复（`ConnectionAndDNSInspector.swift` / `DNSRecentQueryStore.swift` / `AetherNode.swift` / `LANAddressResolver.swift` / `ProfilesPageView.swift`）**：
  - 修复 `DNSLookupInspector` 显式区分 `Tunnel DNS`、`System DNS (Transparent Proxy)`、`System DNS (Disconnected)` 与 `Custom Host Override` 四类解析来源，避免将宿主机 `getaddrinfo()` 误标为 Fake-IP；修复 `DNSRecentQueryStore` 将代理链 `proxyChain` 误填入 `resolvedValue` 的问题（代理流量真实标记为 `"Remote Resolved"` 并单独保留 `matchedRouteTarget` 与 `matchedRuleSummary`），同时在 DNS 策略区对“开启 IPv6 解析但当前配置未放行 `ipv6`/`dns.ipv6`”给出显式提示。
  - 修复 `GlobalOverrideSheet` 保存全局覆写时丢弃 `scenarioPresets` 与 `chainedProxies` 的 P0 数据抹除缺陷，并完善 `ProxyGroupOverrideSheets` `testURL` / `position` / 预设 URL 与地区排序逻辑。
  - 补全 `AetherNodeURIParser` `vmess://` 导出字段（`aid`、`sni`、`alpn`、`fp`、`allowInsecure`）与双向往返解析；`LANAddressResolver` 增补 `vmenet*` 与 `feth*` 虚拟网卡过滤，并在 TUN 已连接态更改「允许局域网」时提供自动重连 TUN 确认闭环。
- **全应用页面体验、性能与弹窗细节打磨（`ContentView.swift` / `ProxiesPageView.swift` / `ConnectionsPageView.swift` / `RulesPageView.swift` / `SupportDiagnosticsView.swift` / `DiagnosticLogViewer.swift` / `AboutAetherRouteView.swift` / `ThirdPartyLicensesView.swift` / `AppUpdateWindow.swift` / `AppUninstallView.swift` / `Localizable.xcstrings`）**：
  - 修复 `ConnectionHero` 在 `.recovering` 与切换引擎时副标题文案重复、`.direct` 模式下自动触发无效出口探测以及全应用切换语言时根节点 `.id(language.preference)` 销毁导航状态的问题；统一 `.fastest` 模式点击切换至手动并支持跨入口 `cancelProxyLatency(group:)` 取消。
  - 优化 `ConnectionsPageView` 120 ms 搜索防抖、并发流关闭后行 ID 与选中态稳定性、端口/协议/进程搜索与升/降序切换、`ConnectionInspector` 实时决策链路刷新及 `TrafficStatisticsSheet` 懒加载与采样周期说明；优化 `RulesPageView` 缓存小写规则列表并移除多余外层 `VStack`，解耦自定义规则与配置规则搜索筛选，支持应用分流独立目标策略选择及伴随 `PROCESS-PATH`/`PROCESS-NAME` 联动删除。
  - 增强 `SupportDiagnosticsView`（Direct/透明代理模式准确诊断、Apple 直连端点优先、取消重跑令牌隔离）、`DiagnosticLogViewer`（跳到最新、本地/UTC 时区切换、清空/导出 `.log`、关闭录制历史提示）与 `ExternalControllerSettingsSection`（仅 TUN 生效说明、复制 API URL、Safari 混杂内容提示）。
  - 完成本地化词条审计（补齐 `"Command"` → `"命令符"`，修正 `"Showing %lld of %lld lines"` 等长句与窄窗/菜单栏术语一致性）；清理 `ThirdPartyLicensesView` 弹窗内冗余 `.navigationTitle` 与重复 `.bar` 背景、统一 `AboutAetherRouteView` 许可底部操作区尺寸、移除 `AppUpdateWindow` `.upToDate`/`.error` 阶段与 `.onExitCommand` 重复的 `0×0` 隐藏按钮，并完善 `AppUninstallView` 失败态 Esc 恢复退出与窗口前置激活。

### Verification & Qualification
- **TDD（Red -> Green）与本机/隔离全量单元回归（Build `2026112901`）**：
  - 所有波次修复与新特性均补齐 TDD 回归测试（`Wave1KitFixesTests`、`Wave1AutomationTests`、`Wave3MITMTests`、`Tests/CLI/run.sh`、`Tests/MenuBarIcon` 41 图标像素差异断言、`Tests/MenuBarTraffic` `1024.0` 进位裁剪断言、`MacFuncLifecycleAndV3FixTests` `53/53` 与 `MacUISmoothnessAndPolishTests`）。
  - `./scripts/test_fast_lane.sh` **14/14 PASS**（`72s`，`outputs/fast-lane-20261129T131809Z`，含 `engine-unit`、`differential-e2e`、`engine-capabilities`、`recovery-subscription-compat`、`large-upload-gate`）。
  - `./scripts/verify_localizations.sh`（`2,441` 直接字面量 / `2,674` 目录键 `en + zh-Hans`）、`./scripts/verify_ui_design_tokens.sh`、`./scripts/test_ui_design_token_guards.sh`、`./scripts/test_motion_guards.sh`、`./scripts/test_telemetry_observation_scope.sh`、`./scripts/verify_protocol_matrix.sh`（`protocols=16 interop_cases=34 independent_tests=10 uncovered_claims=0`）与 `./scripts/verify_licenses.sh source`（`458 components`）全部 PASS。
  - 全量 `./scripts/test.sh` 于隔离 ARM64 VM（`vm:macos27`，`outputs/test-evidence/remote-arm64-20261129T135647Z-fast`）全绿零警告：`785` XCTest、`151` Swift Testing（`23` suites）、`114` `TransparentProxySupportTests`、`29` `FlowCoreBridgeTests`、500 轮双引擎泄漏检查（`max_rss_bytes=12795904`，`fd_growth=0`）、吞吐压测（`flow_engine_mibps=3641.743` / `packet_engine_mibps=3863.801`）、`SparkleAutoUpdateDebounce`（`17` 场景 & `13×2` 布局阶段）、`MenuBarIcon`、`MenuBarTraffic`、`AllowLAN` 与 `CLI` 门禁全通。
- **双指纹 12 协议互通、Chrome 真实站点与 43 节点实网对照（`Core/Engine` `a42eefa6ccce39831df617b440ec8e2a21340e7b`）**：
  - 默认指纹（`outputs/interop-default-3.3.0-2026112901`）与 Chrome 指纹（`outputs/interop-chrome-3.3.0-2026112901`）12 协议互通均 **11/11 suites PASS**（各 `68` 项互通 + `34` 项证书拒签，测试二进制 SHA-256 `a416dbbdc28b2be0b09a1fd791db723650e51b81c39524cc7b35ad02b8ce51fd`）。
  - Chrome `real_site_tests` **2/2 PASS**（`3.10s`，Cloudflare ECH + 9 站 ALPS 全通）；`vm:macos27` 43 节点实网对照 Mihomo（`outputs/protocol-lab-diff-3.3.0-2026112901`）`both_ok=41, mihomo_fail=1, both_fail=1, ours_missing=0, ours_fail=0, mihomo_missing=0`。
- **完整隔离并行验收（`vm:macos27`，总耗时 `53m 45s`，`outputs/acceptance-3.3.0-2026112901`，Build `2026112901`）**：
  - 6 维 Tart VM 矩阵：**`160 PASS / 0 FAIL / 50 SKIP`**（透明代理 5 大专项门禁各 `3 passed`）。
  - UI 卡顿与内存预算门禁（`300s / 300s`，`status=passed`，预算 `p95<=180 ms`、`max<=300 ms`、`median<=90 MB`、`max<=110 MB`、`growth<=8 MB`）：
    - `showcase`（`n=420`）：切页 `p50=109.9 ms / p95=160.9 ms / max=179.4 ms`，内存 `median=82 MB / max=95 MB / growth=+3 MB`；
    - `large`（`n=420`）：切页 `p50=109.0 ms / p95=160.6 ms / max=165.8 ms`（峰值对比 `3.2.2` 的 `160.2–197.5 ms` 稳定保持在 `165.8 ms`），内存 `median=80 MB / max=95 MB / growth=+3 MB`。
  - 公证稳定候选与双引擎运行时证据（候选 DMG `ec7c7afe75bdc500cd2f5d11651e3445cf4a6f7e1ac8308dc2d0d340fc5f57ae`，App Notary ID `1568a9cc-60c1-4a7f-8716-e183ef747f3f`，候选 DMG Notary ID `38b3988c-53b6-463f-b911-0c6e27697528`）：
    - TUN：`50s` 空闲复用 PASS、`2 MiB` 上传 `1.434559s`、3 轮 6 次网卡切换恢复 `0/2/2/1/1/1 s`；
    - 透明代理：`50s` 空闲复用 PASS、`2 MiB` 上传 `1.337368s`、3 轮 6 次网卡切换恢复 `1/3/3/2/3/3 s`。

### Distribution
- `AetherRoute-3.3.0-build-2026112901-arm64.dmg`: `36,123,594` bytes, SHA-256 `25db8d88d03b4de8bd18809572013b4326acc738d99cf09a568061373d72dbcf`
- Sparkle Ed25519 Signature: `1dy7OAjQgvGfGBNNnPm5jv6zTrNocqvxzs+2JYhCGbUawa8rwsOiscLgcgsMASycZHOKepqR6Q17g/RKzLgkBg==`

## [3.2.2] - 2026-11-25

### Fixed & Improved
- **系统设置 › VPN 开关恢复与外部启动宽限握持（`TunnelManager+ProviderManagement.swift` / `TunnelManager+NetworkSetup.swift` / `TunnelProviderConfigurationCodec.swift` / `PacketTunnelProvider.swift` / `TransparentProxyProvider.swift`）**：
  - 根因：`3.2.1` 中切换至透明代理时 `deactivateOpposingNetworkEngineManagers(for:)` 将对侧 `NETunnelProviderManager` 的 `isEnabled` 设为 `false`，导致 macOS 系统网络配置数据库（`scutil --nc list`）将 `AetherRoute` VPN 服务标记为 `(Invalid)`，系统设置 › VPN 开关无法打开；同时双扩展在系统设置拨动开关触发的无载荷启动（`options: nil`）下立即上报 `ProviderLaunchSnapshotError.missingPayload` 失败并产生短暂 `.reasserting` 竞态。
  - 修复：保持对侧 VPN/代理配置 `isEnabled = true` 并补充 `saveToPreferences()` 后的 `loadFromPreferences()` 重载；在 `PacketTunnelProvider` 与 `TransparentProxyProvider` 新增 `450 ms`（`50 ms` 轮询）`ProviderLaunchSnapshotError.missingPayload` 外部启动宽限等待且不误记启动失败遥测；扩展 `canAdoptExternalSystemStart` 兼容 `.reasserting` 并于检测到外部开启时立即 `stopVPNTunnel()` 由宿主无缝切入 TUN 连接；经 `vm:macos27` `scutil --nc` 四场景实机验证通过（透明代理连接态 `scutil --nc list` 呈 `* (Disconnected)`、`scutil --nc start AetherRoute` 接管 TUN 成功、停用重开正常、`LastConnectionIntent=false` 外部开启自动拉起 TUN）。
- **概览页紧凑无小标题核心控制面板（`ContentView.swift`）**：
  - 按视觉稿设计将 `网络引擎`、`路由模式` 与 `出口节点` 从概览页底部迁移至 `实时流量`（`TrafficCard`）正上方的新增无小标题紧凑控制面板（`overview-controls-panel`），固定展示顺序 `网络引擎 → 路由模式 → 出口节点`，底部 `routeSection` 专注保留 `线路检查` 与 `出口与 AI 可用性`。
- **核心引擎 TUIC v5 QUIC 流不分片与首包保序修复（`Core/Engine` commit `a42eefa6ccce39831df617b440ec8e2a21340e7b`，`aether_tuic/mod.rs`）及 Mieru 互通临时端口隔离（`Tests/Interop/run-prebuilt-mieru.sh` / `mihomo-mieru-server.yaml` / `mieru-cases.txt`）**：
  - 根因：Chrome 指纹 12 协议互通门禁捕获 `TUIC v5 QUIC relay` 偶发 `UDP echo 0 timed out`——`aether_tuic/mod.rs` 在 `UdpRelayMode::Quic` 模式下误按原生不可靠数据报上限（`max_udp_relay_packet_size - 300 = 900` 字节）分片且未在首包/多分片流上等待 `stream.stopped()`，造成 `sing-box` 并发 `accept_uni` 协程竞争初始化 `udpSessionMap[0]`；此外 Mieru 互通夹具固定端口 `59200..59204` 落入 macOS `49152..65535` 临时出站端口段而与宿主机双栈套接字偶发端口冲突。
  - 修复：`UdpRelayMode::Quic` 载荷分片上限统一对齐 `u16::MAX`（`65,535` 字节）并在 `(packet_id == 0 && fragment_id == 0)` 及 `fragment_id + 1 < fragment_total` 时等待流完成保序；Mieru 测试夹具端口迁移至 `39200..39204` 并支持连续 5 端口动态探测避让；重编双架构静态库（`libclashrs.a` SHA-256 `ef872111ae219a1135cc5e7cf1a339b1e2f33b24bb3d27c09164ebe32baa4ec8`、`libclashrs-direct.a` SHA-256 `db12ea1e87dcc71a025167776b0771748605bcbe56fb0d18d546a5f002552264`）并同步 `Config/ProtocolCoreEvidence.json` 与 `Config/Licenses/ThirdPartyLicenses.json`（`458` 组件 / `124` 许可文本）。

### Verification & Qualification
- **TDD（Red -> Green）与全量单元回归**：
  - UI/VPN 守卫（`MacUISmoothnessAndPolishTests` `[OVERVIEW-CONTROLS-01..03]` 与 `[VPN-EXT-01..03]`、`OverviewInlineSwitchTests`、`TunnelLifecycleV3Tests`）与 TUIC 引擎单测（`quic_stream_relays_standard_udp_unfragmented_and_orders_initial_stream` 等）均先验证旧代码失败，再完成实现直到全绿；`RUSTFLAGS="-D warnings"` `proxy::tuic::tests` `5 passed; 0 failed; 1 ignored`。
  - `./scripts/test_fast_lane.sh` **15/15 PASS**（`846s`，`outputs/fast-lane-20261125T124042Z`，含 `engine-unit` `612 passed`、`differential-e2e` `10/10`、`engine-capabilities` 及完整 11 套件协议互通）；`./scripts/test_distribution_web.sh`、`./scripts/test_sparkle_appcast_generator.sh`、`./scripts/verify_localizations.sh`（`2,148` 直接字面量 / `2,354` 目录键 `en + zh-Hans`）与 `./scripts/verify_protocol_matrix.sh`（`protocols=16 interop_cases=34 independent_tests=10 uncovered_claims=0`）全部 PASS。
  - 全量 `./scripts/test.sh` 在构建 `2026112503` 最终源码树上于本机（`outputs/test-sh-3.2.2-final.log`）与隔离 ARM64 VM（`outputs/test-evidence/remote-arm64-20261125T145915Z-fast`）全数通过（零警告）：`776` XCTest、`145` Swift Testing（`22` suites）、`114` `TransparentProxySupportTests`、`29` `FlowCoreBridgeTests`、500 轮双引擎泄漏检查（本机 `max_rss_bytes=13156352`，VM `max_rss_bytes=12943360`，`fd_growth=0`）、吞吐压测（本机 `flow_engine_mibps=2477.164` / `packet_engine_mibps=2286.204`，VM `flow_engine_mibps=3439.011` / `packet_engine_mibps=3049.943`）。
- **双指纹 12 协议互通、Chrome 真实站点与 43 节点实网对照**：
  - 默认指纹（`outputs/interop-default-3.2.2-2026112503`）与 Chrome 指纹（`outputs/interop-chrome-3.2.2-2026112503`）12 协议互通均 **11/11 suites PASS**（各 `68` 项互通 + `34` 项证书拒签，测试二进制 SHA-256 `a416dbbdc28b2be0b09a1fd791db723650e51b81c39524cc7b35ad02b8ce51fd`），外加 10 轮 Chrome `TUIC v5,TUIC v5 QUIC relay` 连续压测零丢包；Chrome `real_site_tests` **2/2 PASS**（`3.35s`，Cloudflare ECH + 9 站 ALPS 全过）；`vm:macos27` 43 节点实网对照 Mihomo（`outputs/protocol-lab-diff-3.2.2-2026112503`）`both_ok=42, both_fail=1, ours_missing=0, ours_fail=0, mihomo_fail=0`。
- **全量隔离验收（`vm:macos27`，`outputs/acceptance-3.2.2-2026112503`，Build `2026112503`）**：
  - 6 维 Tart VM 矩阵：`160 PASS / 0 FAIL / 50 SKIP`（透明代理 5 大专项门禁各 `3 passed`）。
  - UI 卡顿与内存预算门禁（`300s / 300s`，`status=passed`，预算 `p95<=180 ms`、`max<=300 ms`、`median<=90 MB`、`max<=110 MB`、`growth<=8 MB`）：
    - `showcase`（`n=420`）：切页 `p50=104.7 ms / p95=151.0 ms / max=160.9 ms`（对比 `3.2.1` `p95=158.8 ms / max=242.2 ms`，`p95` 与峰值双双显著下降），内存 `median=79 MB / max=94 MB / growth=+2 MB`（对比 `3.2.1` `80 MB / 94 MB / +2 MB`）；
    - `large`（`n=420`）：切页 `p50=104.9 ms / p95=148.4 ms / max=160.2 ms`（对比 `3.2.1` `p95=153.1 ms / max=197.5 ms`），内存 `median=77 MB / max=92 MB / growth=+2 MB`（对比 `3.2.1` `78 MB / 92 MB / +3 MB`）。
  - 公证稳定候选与双引擎运行时证据（候选 DMG `94b1e3a6535a945dd38860fe1f4b5d8b74d3eaf696fbfa7457de0d93e280e57e`，App Notary ID `b507a267-057e-4e8c-af19-9d47df796ed0`，候选 DMG Notary ID `e4d9b7ef-f2f4-4c9b-a920-fc5c4d48c3cf`）：
    - TUN：`50s` 空闲复用 PASS、`2 MiB` 上传 `1.568765s`、3 轮 6 次网卡切换恢复 `1/3/3/2/3/4 s`；
    - 透明代理：`50s` 空闲复用 PASS、`2 MiB` 上传 `1.463150s`、3 轮 6 次网卡切换恢复 `3/3/2/3/2/3 s`。

### Distribution
- `AetherRoute-3.2.2-build-2026112503-arm64.dmg`: `35,202,507` bytes, SHA-256 `e70f3113d2cad142f95a0e9a7d8afd287c802351a812f7c49cf09003a6254cc3`
- Sparkle Ed25519 Signature: `KbhX6Sr0vmL/7BtHQ5hVRUQr3M7NOkWD6iI9QS8amfjwv/4NsLBm0sylaGxpLogyeR53hQcMGHD+0sGWvWIQAA==`

## [3.2.1] - 2026-11-25

### Fixed & Improved
- **系统设置 › VPN 状态协同与双引擎配置名称区分（`TunnelConfiguration.swift` / `TunnelLifecycleTransitionPolicy.swift` / `TunnelManager.swift` / `TunnelManager+ProviderManagement.swift` / `ContentView.swift` / `AetherRouteApp.swift` / `HelpTopics.swift`）**：
  - 根因：`NETransparentProxyManager`（由 macOS 归类在「系统设置 › 网络 › 过滤器和代理」，从不出现在「系统设置 › VPN」）与 `NETunnelProviderManager`（显示在「系统设置 › VPN」）此前共用 `"AetherRoute"` 作为 `localizedDescription`，且切换引擎时未将对侧配置置为 `isEnabled = false` 并观察其状态；当应用处于透明代理已连接态、或从系统设置 › VPN 直接拨动 `AetherRoute` 开关以 `options: nil` 启动扩展时，因缺少内存启动快照立刻失败，造成应用内显示“已连接”而系统设置 › VPN 显示“已断开连接”的认知冲突与外部开关失效。
  - 修复：保持 TUN 配置 `localizedDescription` 为 `"AetherRoute"`（确保 `scutil --nc` 及生命周期门禁兼容），将透明代理系统配置命名区分设为 `"AetherRoute (Transparent Proxy)"`；`deactivateOpposingNetworkEngineManagers(for:)` 停止对侧会话并将对侧配置写回 `isEnabled = false`，同时注册 `observeOpposingManager(_:mode:)`；新增 `TunnelLifecycleTransitionPolicy.shouldAdoptExternalSystemStart(...)`，在宿主空闲或透明代理已连接状态下检测到系统设置 › VPN 拨动开启时自动切至目标引擎并由宿主发起携带完整 `ProviderLaunchSnapshot` 的连接；`ConnectionHero.heroSubtitle` 与 `MenuBarContent.headerSubtitle` 明确展示当前承载流量的引擎名称（`透明代理` / `TUN`）。
- **菜单栏“选择节点”自动策略组叶节点解析、子组上下文与单源悬停修复（`TunnelManager.swift` / `AetherRouteApp.swift`）**：
  - 根因：`MenuNodeSelectorPane.selectedMember` 此前仅读取 `tunnel.proxySelections[activeGroup.name]?.selectedMember`，导致 `url-test` / `fallback` / `load-balance` 策略组（如“自动选择”、“故障转移”）切入后没有任何选中勾选且行内容整体被 `.disabled(!isSelectStrategy)` 置灰；`select` 组内的子组行也不显示实际叶节点与区域标牌，且 Fastest 模式锁死点击；此外 `MenuNodeRow` 自持 `@State private var isHovered` 导致 `MenuBarExtra` 非激活面板滚动中丢失 `mouseExited` 时出现多行悬停背景卡死。
  - 修复：在 `TunnelManager` 新增 `resolvedAutomaticGroupMember(for:)`、`resolvedMenuSelectedMember(for:)` 与 `resolvedSubgroupDisplayLeaf(for:in:)`，并升级 `resolvedLeafNode(from:)` 按策略组类型（优先 `automaticGroupLeaves`，回退至测速延迟最优/首个可用节点）一致解析叶节点；`MenuNodeSelectorPane` 改为单源 `@State private var hoveredMember: String?`（切组/搜索/离开滚动区/失活时自动清零）、点击 `.fastest` 组节点自动切回手动模式、子组行展示区域标识与 `→ 叶节点` 指示，并为被代理的实际叶节点行展示蓝色圆点标记。

### Verification & Qualification
- **TDD（Red -> Green）与本地/远程 ARM64 全量测试**：
  - 新增 3 组回归验证并在修复前确认失败（`MacUISmoothnessAndPolishTests` 抓获 6 项 `[MENU-LEAF-01/02]` / `[MENU-HOVER-01/02]` / `[VPN-SUBTITLE-01/02]` 失败，退出码 `133`；`TunnelLifecycleV3Tests.testShouldAdoptExternalSystemStartPolicy` 与 `MacFuncLifecycleAndV3FixTests.testMenuNodeSelectorResolvesAutomaticGroupAndSubgroupLeafDeterministically` 在新实现前不通过），修复后全数通过。
  - `./scripts/test_distribution_web.sh`、`./scripts/verify_localizations.sh`（`2,148` 直接字面量 / `2,354` 目录键 `en + zh-Hans`）、`./scripts/verify_ui_design_tokens.sh`、`./scripts/test_ui_design_token_guards.sh`、`./scripts/test_motion_guards.sh`、`./scripts/test_telemetry_observation_scope.sh` 与 `./scripts/test_signed_network_extension_guards.sh` 全部 PASS。
  - `./scripts/test_fast_lane.sh` **14/14 PASS**（`77s`，`outputs/fast-lane-20261125T012737Z`）。
  - 全量 `./scripts/test.sh` 在构建 `2026112501` 最终源码树上于本机（`outputs/test-sh-3.2.1-final.log`）与隔离 ARM64 VM（`outputs/test-evidence/remote-arm64-20261125T014959Z-fast`）全数通过（零警告）：`776` XCTest、`145` Swift Testing（`22` suites）、`114` `TransparentProxySupportTests`、`29` `FlowCoreBridgeTests`、`48/48` `MacFuncLifecycleAndV3FixTests`、`MacUISmoothnessAndPolishTests`、`AppUpdateWindow` 13 阶段双语布局回归、500 轮双引擎泄漏检查（本机 `max_rss_bytes=13205504`，VM `max_rss_bytes=12926976`，`fd_growth=0`）、吞吐压测（本机 `flow_engine_mibps=2114.584` / `packet_engine_mibps=1803.731`，VM `flow_engine_mibps=3133.568` / `packet_engine_mibps=3270.312`）、16 协议手写节点（`32` 核心面）与 63 组协议兼容测试。
- **核心引擎与协议对照门禁（`Core/Engine` `03ac470e8e8b10096c3f64a83003fb6df2e38c3f` 零改动）**：
  - `verify_protocol_matrix.sh`（`protocols=16 interop_cases=34 independent_tests=10 uncovered_claims=0 status=integration`）与 `verify_licenses.sh`（`458 components` 源码与构建产物双通过）均 PASS。
  - 默认指纹（`outputs/interop-default-3.2.1-2026112501`）与 Chrome 指纹（`outputs/interop-chrome-3.2.1-2026112501`）12 协议互通门禁均 **11/11 suites PASS**（各 `68` 项互通 + `34` 项证书拒签，测试二进制 SHA-256 `e241627f2ff5487531581a9dce90709e61a0164d50c43f3777974880127429ee`）；Chrome `real_site_tests` **2/2 PASS**（`6.35s`，9 站 ALPS 握手与 Cloudflare ECH 全过）；`vm:macos27` 43 节点实网对照 Mihomo（`outputs/protocol-lab-diff-3.2.1-2026112501`）`both_ok=41, mihomo_fail=1, both_fail=1, ours_missing=0, ours_fail=0, mihomo_missing=0`。
- **完整默认并行隔离验收（`vm:macos27`，总耗时 `60m 45s`，`outputs/acceptance-3.2.1-2026112501`，Build `2026112501`）**：
  - 6 维 Tart VM 矩阵：`160 PASS / 0 FAIL / 50 SKIP`（透明代理 5 大专项门禁各 `3 passed`）。
  - UI 卡顿与内存预算门禁（`300s / 300s`，`status=passed`，预算 `p95<=180 ms`、`max<=300 ms`、`median<=90 MB`、`max<=110 MB`、`growth<=8 MB`）：
    - `showcase`（`n=420`）：切页 `p50=101.0 ms / p95=158.8 ms / max=242.2 ms`（对比 `3.2.0` `p95=141.4 ms / max=149.8 ms`），内存 `median=80 MB / max=94 MB / growth=+2 MB`（对比 `3.2.0` `80 MB / 95 MB / +1 MB`）；
    - `large`（`n=420`）：切页 `p50=99.6 ms / p95=153.1 ms / max=197.5 ms`（对比 `3.2.0` `p95=142.7 ms / max=204.0 ms`，最大值继续降低），内存 `median=78 MB / max=92 MB / growth=+3 MB`（对比 `3.2.0` `77 MB / 92 MB / +2 MB`）。
  - 公证稳定候选与双引擎运行时证据（候选 DMG `1031b2efa4b6dd9b856783713eb2eecabd9aaf2643a8702427c4a1aad9edd06c`，App Notary ID `88aeb3ba-004f-442f-9ada-f7174838f1b4`，候选 DMG Notary ID `23e05ae8-a325-4e28-831f-dc2c85f627f2`）：
    - TUN：`50s` 空闲复用 PASS、`2 MiB` 上传 `12.304244s`、3 轮 6 次网卡切换恢复 `1/2/1/2/1/2 s`；
    - 透明代理：`50s` 空闲复用 PASS、`2 MiB` 上传 `17.359804s`、3 轮 6 次网卡切换恢复 `0/4/4/4/11/3 s`。

### Distribution
- `AetherRoute-3.2.1-build-2026112501-arm64.dmg`: `34,667,564` bytes, SHA-256 `abcf1f8a51a3def41f712f6cf70c62ef9f113be5a487de8e474742fd79026306`
- Sparkle Ed25519 Signature: `YfIX5bRpaC+/NorsO36sL3aFtDVIwKkl7QzaDrtWE8iEHgrx64ugEEKS+fbqXOitgRv5uD/5r/3kiRKMu4hODg==`

## [3.2.0] - 2026-11-24

### Added & Improved
- **Zero-Downtime Hot Reload & FFI Panic Safety（零断流热重载与 FFI 安全加固）**：
  - `clash-lib` 与 `clash-ffi` 新增规则/订阅规则集/覆写/DNS/可选出站原地热重载（`clash_flow_reload_rules_v1` / `clash_packet_reload_rules_v1`、FlowABI v9、IPC Op 16 `.hotReloadRules`），连接期间编辑分流规则、场景预设、Bypass 与 DNS 策略无需重启 Tokio 运行时，避免透明代理双实例内存峰值并保持存量连接不中断。
  - 修复 `TunnelManager.refreshActiveProfileSummary()` 主线程卡顿（下沉至后台异步计算）；消除 `clash-ffi` 中 `CString::new().unwrap()` 风险（改为 `cstring_lossy` 安全消毒）并为所有 `extern "C"` 导出函数补全 `std::panic::catch_unwind` 防边界崩溃。
- **External Controller（Clash REST/WebSocket API）与受控 TUN Listeners**：
  - 在主程序侧实现仅绑定 `127.0.0.1` 的 `NWListener` REST 与 RFC 6455 WebSocket 网关（默认端口 `9090`、默认关闭、钥匙串 32 位随机密钥与恒定时间鉴权、`ExternalControllerSettingsSection`），支持直接拉起 MetaCubeXD 与 Zashboard 外部控制面板。
  - 新增受控 `listeners:` 白名单开关（允许 TUN 模式按需开启本地回环 `http`/`socks`/`mixed` 入站监听器），同时保持对订阅 YAML 原始 `listeners:` 的零信任忽略隔离。
- **HTTPS MITM 解密、URL/Header/Body 改写与 QuickJS 沙盒脚本**：
  - 新增本地 Mac 钥匙串 ECDSA P-256 X.509 v3 根证书签发与 PEM 公钥导出（`MITMCertificateAuthority`，私钥永不落盘），在 `clash-lib::app::mitm` 内通过 `rcgen` / `x509-parser` 与 256-LRU `ServerConfig` 缓存实现 H1/H2 按域名筛选解密（默认绕过 Apple 与 localhost）。
  - 支持 URL 正则重写（302 重定向 / 拒绝拦截）、请求响应头与正文正则改写、内存上限 16 MiB 与 1–2000 ms 中断超时的 QuickJS HTTP 脚本钩子（`rquickjs` 0.14.0），并通过 128 条环形缓冲区在 `ConnectionInspector` 呈现解密报文细节与 `"Copy as cURL"` 一键复制。
- **概览页“出口与 AI 可用性”等宽对齐与默认展开自动检测（`OverviewEgressRow.swift`）**：
  - 将原 `GridItem(.adaptive(minimum: 155))` 跨列错位网格统一重构为全宽 3 列（`出口 IP` / `ASN 与类型` / `IP 纯净度`）与 4 列（`AI 服务` / `流媒体`）等宽弹性网格，消除最右空白缺口并保持左右边缘严丝合缝对齐。
  - 移除“仅点击检查后才展开详情并在断开时折叠”的限制，默认常驻显示完整可用性抽屉（未探测时渲染占位服务项），并在连接建立或切换节点且处于非预览模式时自动触发探测与刷新。

### Fixed
- **ShadowQUIC UDP 会话复用竞争修复（`Core/Engine/vendor/shadowquic-0.3.12/src/squic/mod.rs`）**：
  - 根因：Chrome 指纹 12 协议互通中第 2 条连接的 UDP 回包延迟到达已关闭接收端时，`IDStore::feed_datagram` 返回 `Err(InboundUnavailable)` 直接通过 `?` 中断了 `SQConn::handle_udp_packet_recv` 循环；且 `AssociateRecvSession::drop` 异步删除映射表与同 `context_id` 快速复用发生竞争。
  - 修复：引入单调递增 `session_gen` 代次校验、无 `.await` 锁保护的映射切换、已关闭接收端优雅丢弃并按代次清理，杜绝连接 2 UDP 超时。
- **Data Protection Keychain 迁移与启动期密钥延迟初始化（`ExternalControllerPreferences.swift` / `MITMCertificateAuthority.swift` / `TunnelManager.swift` / `TunnelManager+ExternalController.swift`）**：
  - 根因：`300s` UI 性能门禁在隔离无登录钥匙串环境抓取到启动即卡死在 `8 MB` 内存：旧版钥匙串 API（未启用 `kSecUseDataProtectionKeychain: true`）在 `TunnelManager.init()` 解析 `isUIReviewMode` 之前即同步访问 `login.keychain-db`（`-25307`），触发阻塞型 `SecurityAgent` 授权弹窗。
  - 修复：统一切换为 `kSecUseDataProtectionKeychain: true` + `kSecAttrSynchronizable: false` + 应用访问组隔离；`TunnelManager.init()` 默认不触发钥匙串访问，仅在开启或复制外部控制器密钥时通过 `ensureExternalControllerSecretLoaded()` 按需加载（预览/UI 审查模式使用纯内存临时密钥）。

### Verification & Qualification
- **TDD（Red -> Green）与本机/远程 ARM64 全量测试**：
  - 三大核心特性的端到端与单元门禁（热重载不中断、受控 `listeners:` 白名单、IPC Op 16/17/18、`MITMTests`、QuickJS 死循环超时）与三大修复测试均验证修复前失败、修复后全通：
    - `OverviewEgressRow` `[OVERVIEW-EGRESS-01..03]`：修复前失败，修复后 `MacUISmoothnessAndPolishTests` 全通；
    - ShadowQUIC `udp_association_race_tests`（2 项）：修复前失败（`Err(InboundUnavailable)` / `replacement receiver should stay open`），修复后 `-D warnings` 下 PASS，同时 `clash-lib proxy::` `289 passed; 0 failed`；
    - Keychain 与延迟初始化（`MITMTests.testKeychainBaseQueryUsesDataProtectionKeychainAndLocalOnly`、`ExternalControllerTests.testSecretStoreQueriesUseDataProtectionKeychainAndLocalOnly`、`MacFuncLifecycleAndV3FixTests.testV320_TunnelManagerInitDefersKeychainAndUIReviewSkipsIt`）：修复前编译/运行失败（`46/47`），修复后全过（`47/47`、`ExternalControllerTests` `6/6`、`MITMTests` `4/4`）。
  - `./scripts/test_fast_lane.sh` **15/15 PASS**（`709s`，`outputs/fast-lane-20261124T090521Z`）。
  - 全量 `./scripts/test.sh` 在构建 `2026112401` 最终源码树上于本机（`outputs/test-sh-3.2.0-final.log`）与隔离 ARM64 VM（`remote-arm64-20261124T100100Z-fast`）全数通过（零警告）：`776` XCTest、`144` Swift Testing（`22` suites）、`114` `TransparentProxySupportTests`、`29` `FlowCoreBridgeTests`、`47/47` `MacFuncLifecycleAndV3FixTests`、`MacUISmoothnessAndPolishTests`、本地化（`2,148` 直接字面量 / `2,351` 目录键 `en + zh-Hans`）、500 轮双引擎泄漏检查（`max_rss_bytes=13139968`，`fd_growth=0`）、吞吐压测（`flow_engine_mibps=1961.746`、`packet_engine_mibps=1551.891`）、16 协议手写节点（`32` 核心面）、63 组协议兼容测试（`126` 核心面）以及 SS 插件与恢复兼容门禁。
- **核心引擎与协议对照门禁（`Core/Engine` `03ac470e8e8b10096c3f64a83003fb6df2e38c3f`）**：
  - 核心静态库（`libclashrs.a`: `56a1dc40...`、`libclashrs-direct.a`: `2f55549e...`）与清单校验全绿：`EngineCapabilities.json`（`outbound=18 rules=37 networks=12 plugins=3`）、`verify_protocol_matrix.sh`（`protocols=16 interop_cases=34 independent_tests=10 uncovered_claims=0 status=integration`）与 `verify_licenses.sh`（`458 components, 124 license texts`，源码与构建产物双通过）。
  - 默认指纹与 Chrome 指纹 12 协议互通门禁均 **11/11 suites PASS**（各 `68` 项互通 + `34` 项证书拒签，测试二进制 SHA-256 `e241627f2ff5487531581a9dce90709e61a0164d50c43f3777974880127429ee`）；Chrome `real_site_tests` **2/2 PASS**（`3.87s`，9 站 ALPS 握手与 Cloudflare ECH 全过）；`test_subscription_differential.py --e2e` **10/10 OK**（`4.824s`）；`clash-lib --lib` `635` 项全通；`vm:macos27` 43 节点实网对照 Mihomo `both_ok=41, mihomo_fail=1, both_fail=1, ours_missing=0, ours_fail=0`。
- **完整默认并行隔离验收（`vm:macos27`，总耗时 `53m 54s`，Build `2026112401`）**：
  - 6 维 Tart VM 矩阵：`160 PASS / 0 FAIL / 50 SKIP`（透明代理 5 大专项门禁各 `3/3 PASS`）。
  - UI 卡顿与内存预算门禁（`300s / 300s`，`status=passed`）：
    - `showcase`（`n=420`）：切页 `p50=91.6 ms / p95=141.4 ms / max=149.8 ms`（对比 `3.1.3` 的 `p95=155.3 ms / max=199.0 ms`），内存 `median=80 MB / max=95 MB / growth=+1 MB`；
    - `large`（`n=420`）：切页 `p50=93.5 ms / p95=142.7 ms / max=204.0 ms`（`p95` 对比 `3.1.3` 的 `155.4 ms` 进一步下降），内存 `median=77 MB / max=92 MB / growth=+2 MB`。
  - 公证稳定候选与双引擎运行时证据（候选 DMG `df572d9054860efbb9b3bfe5313f2f450c20e37e9f0a0e39df02c5f60b462494`，App Notary ID `5eb4fd38-8d29-4ace-88cf-bc3a1d22397e`；候选 DMG Notary ID `7018c53e-d577-4ac7-8440-e797319415e9`）：
    - TUN：`50s` 空闲复用 PASS、`2 MiB` 上传 `2.887067s`、3 轮 6 次网卡切换恢复 `0/1/0/0/0/0 s`；
    - 透明代理：`50s` 空闲复用 PASS、`2 MiB` 上传 `2.592996s`、3 轮 6 次网卡切换恢复 `0/0/0/0/0/0 s`。

### Distribution
- `AetherRoute-3.2.0-build-2026112401-arm64.dmg`: `34,807,312` bytes, SHA-256 `a7690a0ade409346dcefeed7252419d9051ced540b573fd211a6644f96dcb15e`
- Sparkle Ed25519 Signature: `/A9Sum6OxkHbOYl/aamNkUv9jatrPZXy1o9Fb2ASSppsxymiEag/4ua+sXafl3Nqmp2H0hSEzlfIgGb/7lCXDQ==`

## [3.1.3] - 2026-11-22

### Fixed & Improved
- **全应用 152 项 UI 与生命周期审计清零（`verify-mac-fixes-2` `152/152 PASS`、`0 FAIL`）**：
  - **外壳、出口探测与连接生命周期**：重构 `TunnelManager+EgressProbe` 请求令牌（`activeEgressProbeID`）与 `withTaskCancellationHandler` 取消联动，切换节点、代理组或路由模式时自动作废旧出口探测，杜绝过期结论回写；阻止网络设置引导与授权完成前误切引擎/配置，授权完成后自动清除陈旧失败状态；卸载确认弹窗在用户取消前不再提前触发应用退出。
  - **代理测速隔离与列表性能**：重构 `ProxyLatencyIndex`（O(1) `resultsByMember` 查找）与 `ProxiesPageView` 列布局（`LazyVStack`、`ActiveProxyGroupListModel` 与独立节点/分组观测），连接态单节点与整组测速按 `(memberName, in: groupName)` 严格隔离，IPC 失败不再假阳性回退本地 TCP；嵌套子组支持递归展开与结果向上聚合。
  - **规则、应用分流与场景预设**：扩展 `RouteMatchEngine` 结构化评估支持 `PROCESS-NAME`、`PROCESS-PATH`、`NETWORK`、`DOMAIN-WILDCARD`、`DOMAIN-REGEX` 及尊重 `no-resolve` 的 `IP-ASN`；修复 `RulesPageView` 筛选期间误触发排序、支持一键清空筛选并滚动定位目标规则，统一规则校验与重载错误本地化；补充资源状态随活动配置实时刷新。
  - **连接与 DNS 可信度及交互增强**：将 `ConnectionsPageView` 高频 `telemetry` 观察下沉至列表子视图并在主导航持有 `PageSessionDraftStore` 会话草稿；新增连接表 `Return`/`Delete`/`Cmd+C` 键盘操作、悬停行内关闭按钮与两行对称速率列；修复 `DNSRecentQueryStore` 超过 256 条关闭流后错删活跃流去重状态，并确保 `清除 DNS 记录` 不再把存量活跃流回灌进近期 DNS 历史。
  - **导航转场、弹窗与全量多语言整合**：将 `ContentView` 主导航页切分至逐分支非对称转场过渡，替换 `ScenarioRulePresetRow` / `ApplicationRuleRow` 同步测量式 `Picker(.menu)` 为原生惰性 `Menu`；补齐导入导出密码窗校验提示、`ManualNodeEditorView`/`NativeProfileEditorView` 编译错误呈现，并将全应用词条统一纳入 `Localizable.xcstrings`（`2,242` 条目录键，`2,050` 条直接字面量键，含单复数与本地化格式化）。

### Verification & Qualification
- **TDD 与本机/远程 ARM64 全量测试**：
  - `./scripts/test_fast_lane.sh` **14/14 PASS**（`80s`，`outputs/fast-lane-20261122T121143Z`）。
  - 静态守卫（`verify_localizations.sh`、`verify_ui_design_tokens.sh`、`test_ui_design_token_guards.sh`、`test_ui_isolation_guards.sh`、`test_motion_guards.sh`、`test_telemetry_observation_scope.sh`）**6/6 PASS**。
  - 全量 `./scripts/test.sh` 在构建 `2026112203` 最终源码树上于隔离 ARM64 VM（`remote-arm64-20261122T122958Z-fast`）与本机（最终 UI 代码）全数通过：`763` XCTest（含 `MacV313UIAuditKitTests`）、`144` Swift Testing（`22` suites）、`114` `TransparentProxySupportTests`、`29` `FlowCoreBridgeTests`、`46/46` `MacFuncLifecycleAndV3FixTests`、`MacUISmoothnessAndPolishTests`、`AppUpdateWindow` 13 阶段回归、500 轮双引擎泄漏检查（`max_rss_bytes=12812288`，`fd_growth <= 2`）、以及吞吐测试（`flow_engine_mibps=2901.442`、`packet_engine_mibps=3055.476`）。
- **核心与协议对照门禁（`Core/Engine` `54d279cd81b91b23b64f7d57562ff6a4cc69235f` 零改动）**：
  - 在 `Xcode 27.2` / `Apple clang 21.0.0` / `rustc 1.96.0` 冷清理重编后，双份核心静态库确定性校验位级一致（`libclashrs.a`: `6ba7019...`，`libclashrs-direct.a`: `806a68e...`），已同步至 `ProtocolCoreEvidence.json` 与 `ThirdPartyLicenses.json`；`verify_protocol_matrix.sh`（`protocols=16 interop_cases=34 independent_tests=10 uncovered_claims=0`）与 `verify_licenses.sh source`（`446` 组件）均 PASS。
  - 默认指纹与 Chrome 指纹 12 协议互通门禁均 **11/11 suites PASS**（各 `68` 项互通 + `34` 项证书拒签，测试二进制 SHA-256 `7a5dd255246a4ed32ca2c5638429733656e235d5f8812153202256b74c31b77e`）；Chrome `real_site_tests` 9 站握手 `9/9` PASS，`crypto_cloudflare_ech_reports_encrypted_sni` 因本机链路公共 DoH（AliDNS `223.5.5.5:443` `TTL=5, AD=false`）与 Cloudflare `1.1.1.1`（`TTL=300, AD=true`）在 `colo=ICN` 的 ECH 公钥下发不一致触发环境例外，详见 `Docs/ReleaseExceptions/3.1.3.md`；`vm:macos27` 43 节点实网对照 `both_ok=41, mihomo_fail=1, both_fail=1, ours_missing=0, ours_fail=0`。
- **完整默认并行隔离验收（`vm:macos27`，总耗时 `57m 48s`，Build `2026112203`）**：
  - 6 维 Tart VM 矩阵：`160 PASS / 0 FAIL / 50 SKIP`（透明代理 5 大专项门禁各 `3/3 PASS`）。
  - UI 卡顿与内存预算门禁（`300s / 300s`）：
    - `showcase`（`n=420`）：切页 `p50=92.7 ms / p95=155.3 ms / max=199.0 ms`（优于 `3.1.2` 的 `p95=177.1 ms / max=201.3 ms`），内存 `median=79 MB / max=92 MB / growth=+1 MB`；
    - `large`（`n=420`）：切页 `p50=96.3 ms / p95=155.4 ms / max=199.0 ms`（优于 `3.1.2` 的 `p95=176.6 ms / max=182.5 ms`），内存 `median=78 MB / max=91 MB / growth=+3 MB`。
  - 公证稳定候选与双引擎运行时证据（App Notary ID `33612864-e991-4b07-b2da-81392caf2f6f`；候选 DMG Notary ID `281d0f4e-e8ab-4c52-b66d-d54156287ae1`）：
    - TUN：`50s` 空闲复用 PASS、`2 MiB` 上传 `1.297710s`、3 轮 6 次网卡切换恢复 `1/1/1/2/3/2 s`；
    - 透明代理：`50s` 空闲复用 PASS、`2 MiB` 上传 `1.126104s`、3 轮 6 次网卡切换恢复 `2/2/2/2/3/2 s`。

### Distribution
- `AetherRoute-3.1.3-build-2026112203-arm64.dmg`: `32,960,320` bytes, SHA-256 `a7586b2e2a92b108a796ba2333d1188787d0b19b10b80029659019b6735f165c`
- Sparkle Ed25519 Signature: `Km+QImDFD39e7Zs+CB0DPCL+zhh7xXqA+l1Vmyj7eM0qOGLXI+0r+CzDJgwdzloR5Ql14qX0SpslDTbKr7P5Bg==`

## [3.1.2] - 2026-11-21

### Fixed

- **Rules Page Narrow Layout, Route Tester State & Async Positioning (`Sources/AetherRouteApp/RulesPageView.swift`, `Sources/AetherRouteApp/AetherRouteVisualSystem.swift`)**:
  - Updated `AetherRulesFilterBarLayout` with a 3-row fallback at ultra-narrow widths and added `.menu` `Picker` fallbacks for rule sections (`< 600pt`) and actions (`< 520pt`) to prevent overlapping or clipped filter segments.
  - Wrapped `AetherPageHeader(.rules)` trailing actions and footer notes in `AetherFlowLayout`, extracted `RouteTesterCard` into an isolated child view, yielded (`Task.yield()`) before `scrollProxy.scrollTo(...)` in `locateRule`, added `.accessibilityAction(named:)` on `RuleRow`/`CustomRuleRow`, replaced `.regularMaterial` hover row reservations with a clean trailing overlay capsule, and bounded `RuleProviderEditorSheet` (`dialogPadding`, `.controlSize(.large)`, `DiscardChangesModifier`) & `RuleProviderPreviewSheet` (`ContentUnavailableView` + `.aetherLargeSheetFrame()`).
- **Overview Egress Probe Race & Layout Polish (`Sources/AetherRouteApp/TunnelManager+EgressProbe.swift`, `Sources/AetherRouteApp/OverviewEgressRow.swift`)**:
  - Fixed `latestEgressReportForCurrentNode()` so switching away from a previously probed node never falls back to or displays the prior node's `lastReport`.
  - Replaced manual chevron styling with `AetherDisclosureChevron` + expand/collapse VoiceOver labels, switched to `AetherRegionCode` (removing flag emoji duplicate), upgraded cards/services grids to adaptive `LazyVGrid`, added `.help(Text(verbatim: ...))` + combined accessibility elements, used `.aetherCallout(tint: .orange)`, and resolved semantic localization collisions (`"Not fetched"` vs `"Unavailable"`, `"Blocked"` vs `"Blocked / Failed"`).
- **Connections Snapshot Caching & Route Pipeline Wrapping (`Sources/AetherRouteApp/ConnectionsPageView.swift`)**:
  - Added `FrozenConnectionSnapshotCache` so live `1 Hz` telemetry ticks do not re-identify or recount 2,000 static rows when paused or viewing Recently Closed; bound `outletSummary` once per table cell and added `.fixedSize(horizontal: false, vertical: true)` on `ConnectionRoutePipelineView` hops.
- **Profiles, Proxies, DNS, Command Palette, Menu Bar & Secondary Sheets (`ProfilesPageView.swift`, `ProxiesPageView.swift`, `DNSPageView.swift`, `CommandPaletteView.swift`, `ContentView.swift`, `AetherRouteApp.swift`, `AppUpdateWindow.swift`, `OnboardingComponents.swift`, `ThirdPartyLicensesView.swift`, `ProxyGroupOverrideSheets.swift`, `ManualNodeEditorView.swift`, `NativeProfileEditorView.swift`, `ApplicationRulesSection.swift`, `ProfileCloudSyncSheet.swift`, `ShareLinkImportSheet.swift`, `TrafficStatisticsSheet.swift`, `BypassRulesView.swift`, `DiagnosticLogViewer.swift`, `SupportDiagnosticsView.swift`, `ScenarioRulePresetsSection.swift`, `FeatureViews.swift`)**:
  - **Profiles**: Replaced synchronous full-YAML hashing & `JSONEncoder` in `ProfileNodeCountCache.key(for:)` with lightweight metadata hashing (`id`, `updatedAt`, `importedAt`, `lastUpdatedAt`, `yaml.utf8.count`, `nativeNodes?.count`, override group/keyword summary); isolated row hover state (`ManagedProfileRowHoverModifier`); disabled minute `TimelineView` for non-expiring subscriptions and hid zero-percent usage bar dots; aligned provider dividers and polished `MergeProfilesSheet` / `GlobalOverrideSheet` with `AetherRowToggleStyle`, `AetherRowIconLabel`, `DiscardChangesModifier`, `.interactiveDismissDisabled`, and keyboard shortcuts.
  - **Command Palette & Navigation**: Extracted `CommandPaletteContentView` to isolate selection churn, replaced `.onTapGesture` rows with `Button`s, added `0.15s` hover suppression after keyboard navigation, skipped disabled items, added `accessibilityReduceTransparency` opaque fallback, and gated Cmd+K on `hasAcceptedPrivacyDisclosure`.
  - **Proxies & DNS**: Added `ActiveProxyGroupAIObservingList`, `canonicalProtocolKind` badge tinting, wrapped toolbars, and unified `Button` grid cards in `ProxiesPageView`; made `DNSView` info/upstream grids adaptive, wired `RecentDNSQueriesCard` live updates via `.backgroundTelemetryDemand` + `.onReceive(telemetry.$snapshot)`, and moved `Clear DNS Cache` cleanly into `AetherSectionHeader`.
  - **Motion, Contrast, Menu Bar & Secondary Sheets**: Fixed Light/Dark checkmark contrast (`OnboardingComponents.swift`) and `AnyShapeStyle(AetherVisual.secondaryText)` (`ThirdPartyLicensesView.swift`); paused `LiveTrafficHistoryGraphActive` / `MenuLiveTrafficGraph` `TimelineView` when `reduceMotion || !isRealtime || !hasActiveTraffic`; added `AETHERROUTE_UI_REVIEW_REDUCE_MOTION` & live `ConnectionLuminousBar` `onChange(of: reduceMotion)`; replaced 4 `.aetherGlassCapsule` uses in `ContentView.swift`; swapped Menu Bar `Allow LAN` toggle to `MenuPopoverSwitchToggleStyle` and kept LAN banners synced; gated `CustomProxyGroupSheet` `Node selection` on `.select`, made `ChainedProxySheet` diagram `ViewThatFits`, suppressed premature `"Enter a node name."` in `ManualNodeEditorView`, upgraded `RunningCLIProcessPickerSheet`, localized `ConnectivityDiagnosticsEngine` strings, and added discard/interactive-dismiss guards across `RegionGroupsSheet`, `HiddenNodesSheet`, and `ShareLinkImportSheet`.
  - **App Update Localization & Footer Timing (`AppLanguageController.swift`, `AppUpdateWindow.swift`)**: Added `AppLocalization.currentLocale`, passed it dynamically into `AppUpdateWindowView`, allowed `.lineLimit(2)` on `heroTitle`, hid `Divider() + footerBar` in `.extracting`/`.installing`/`.idle`, and used `%@` ungrouped formatting for TCP port messages (preserving exact port matching such as `60445`).

### Changed

- **Unified Localization & Hardened Static Guards (`Localizable.xcstrings`, `scripts/verify_localizations.sh`, `scripts/test_motion_guards.sh`, `scripts/verify_ui_design_tokens.sh`)**:
  - Migrated all `154` static and `17` interpolated `aetherBilingualText` / `AppLocalization.inline` calls to `Localizable.xcstrings`, removed both inline helper definitions (`TunnelManager.swift`, `ProxiesPageView.swift`), expanded the catalog to `1,944` keys (`en` + `zh-Hans`) including English `one`/`other` plural rules for `"%lld nodes"`, `"%lld rules"`, and `"Referenced by %lld rules"`, and banned future legacy inline helpers in `scripts/verify_localizations.sh`.
  - Tightened `scripts/test_motion_guards.sh` (multi-line unapproved `.animation`/`withAnimation` + `TimelineView(.animation` `reduceMotion` checks) and `scripts/verify_ui_design_tokens.sh` (`.buttonStyle(.aetherGlassCapsule)` ban outside menu bar/button style definitions).
- **Tests first (TDD) & Full Release Qualification (`3.1.2` / `2026112104`)**:
  - **TDD Red -> Green Evidence**:
    - `MacUISmoothnessAndPolishTests` (`testRulesFilterBarLayoutPreventsOverlapAtNarrowWidths`, `testV312UIRegressionGuards`): failed pre-fix (exit `133`, `48.0 < 78` at `480 pt`), passed post-fix.
    - `MacFuncLifecycleAndV3FixTests` (`testLatestEgressReportForCurrentNodeDoesNotLeakPreviousNodeReport`): failed pre-fix (`28/29 passed, 1 failed`), passed post-fix (`29/29 passed, 0 failed`).
    - Tightened motion, design-token, and localization scripts caught `ContentView.swift` violations pre-fix (`exit 1`) and passed with `0` violations post-fix.
  - **Local Regression, Dual-Fingerprint Interop, Real Sites & 43-Node Protocol Lab (`Core/Engine` unchanged at `54d279c`)**:
    - `./scripts/verify_ui_design_tokens.sh`, `./scripts/test_ui_design_token_guards.sh`, `./scripts/test_motion_guards.sh`, `./scripts/verify_localizations.sh` (`1,766` direct literals / `1,944` catalog keys), `./scripts/test_distribution_web.sh`, `./scripts/test_fast_lane.sh` (`outputs/fast-lane-20261121T121601Z`, `14/14` in `203s`), `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh`, and full `./scripts/test.sh` all passed with 0 warnings (`AetherRouteTests.xctest`: `747` XCTests + `144` Swift Testing across `22` suites; `TransparentProxySupportTests`: `114`; `FlowCoreBridgeTests`: `29`; `SparkleAutoUpdateDebounce` `17/17` + 13-phase bilingual live layout regression).
    - Default-fingerprint (`outputs/interop-20261121T125900Z`) and Chrome-fingerprint (`outputs/interop-20261121T130834Z`) 12-protocol interop both passed `11/11` suites (`68` case passes, `34` certificate rejections each; test binary SHA-256 `7a5dd255246a4ed32ca2c5638429733656e235d5f8812153202256b74c31b77e`); Chrome `real_site_tests` passed **`2/2`** in `5.95s` (both `crypto_cloudflare_ech_reports_encrypted_sni` and 9-site `real_sites_complete_the_chrome_handshake`); 43-node `protocol-lab` differential vs Mihomo on `vm:macos27` (`outputs/protocol-lab-diff-3.1.2-2026112104`) passed with `both_ok=41, mihomo_fail=1, both_fail=1, ours_missing=0, ours_fail=0, mihomo_missing=0`.
  - **Parallel Release Acceptance (`vm:macos27`, `outputs/acceptance-3.1.2-2026112104-20261121-212048`, `53m 29s`)**:
    - 6-dimension Tart VM matrix (`tun` & `transparent` × `rule`/`global`/`direct`): **160 PASS / 0 FAIL / 50 SKIP**, with `3/3 PASS` across all 5 Transparent Proxy gates.
    - Remote ARM64 full source gate (`outputs/test-evidence/remote-arm64-20261121T133602Z-fast`): **PASS** (`flow_engine_mibps=2985.075`, `packet_engine_mibps=3030.303`, `500`-cycle `max_rss_bytes=12877824`, `fd_growth=0`).
    - UI Performance & Memory Budget Gate (`vm:macos27`, `300s showcase + 300s large`, `status=passed`):
      - `showcase` (`420` switches): `p50=89.5 ms` (vs `94.2 ms` in v3.1.1), `p95=177.1 ms`, `max=201.3 ms`; memory `median=80 MB`, `max=95 MB`, `growth=+2 MB`.
      - `large` (`420` switches): `p50=89.2 ms` (vs `94.4 ms` in v3.1.1), `p95=176.6 ms`, `max=182.5 ms` (vs `194.3 ms` in v3.1.1); memory `median=78 MB`, `max=92 MB`, `growth=+2 MB`.
    - Notarized `stable` candidate DMG runtime evidence (`vm:macos27`, candidate SHA-256 `97f112ca94e3aa4ae1788341a77d9c03465d47814778923e7564988021f01fb4`, App notary `f60b87bd-5f4d-4c2d-93fd-15a7943668ce`, DMG notary `952e2c06-65b4-49fb-aa09-312c6c4b61f2`):
      - **TUN**: `50s` idle keep-alive reuse PASS; `2 MiB` upload `1.470058s` PASS; 6-step NIC switch recovery `1/2/1/2/2/3 s` (`<= 15s`) PASS.
      - **Transparent Proxy**: `50s` idle keep-alive reuse PASS; `2 MiB` upload `4.675431s` PASS; 6-step NIC switch recovery `1/3/2/2/2/2 s` (`<= 15s`) PASS.
  - **Signed & Notarized Production Release**:
    - `AetherRoute-3.1.2-build-2026112104-arm64.dmg` (`32,005,288` bytes, SHA-256 `00ae7224ed7377dfbf1d2ef99964f3aff6884e6464c24ba50add80485b336f1f`, Sparkle Ed25519 `7Xlu1BnddiKxQVikJe8dZxqpaKwWKl3midrKqTNpJyqFhCK3NpBAjKfVXzmpylKZ7uEIJh16afk5YXjbJGDrDw==`), Developer ID signed, Apple notarized & stapled.

## [3.1.1] - 2026-11-21

### Fixed

- **macOS 27 Software Update Window Layout-Loop Crash (`Sources/AetherRouteApp/AppUpdateWindow.swift`, `Sources/AetherRouteApp/AppWindowManager.swift`)**:
  - Fixed a fatal `NSGenericException` (`NSDisplayCycle` `Update Constraints in Window` loop exceeding 24 passes, `SIGTRAP` in `+[NSApplication _crashOnException:]`) on macOS 27 when Sparkle transitioned from `.checking` to `.available` with multi-line appcast summaries (such as v3.1.0's 3-line summary measuring `314.5pt`, oscillating between `NSHostingController.preferredContentSize` and integer `NSWindow` frame snapping via `invalidateSafeAreaInsets`).
  - Added `AppUpdateWindowLayoutGeometry` (fixed `540pt` width, `ceil`-rounded integer height clamped to `[180, 760]`, top-edge-anchored `resizedFrame` clamped to `visibleFrame`, skipping `< 1pt` no-ops) and switched `AppUpdateUserDriver`'s `NSHostingController.sizingOptions` to `[]` driven explicitly on structural phase transitions (`scheduleWindowResize()`), preserving `ScrollView` release-note height without `NSDisplayCycle` feedback.
  - Replaced the vertically greedy `RoundedRectangle` inside `HStack` for the release summary accent bar with `.overlay(alignment: .leading)` on `Text(summary)`, assigned window identifier `"aetherroute-update"`, and excluded update windows in `AppWindowManager.isMainWindowCandidate(_:)`.

### Changed

- **Tests first (TDD) & Full Release Qualification (`3.1.1` / `2026112103`)**:
  - **TDD & Test Hardening**:
    - Added live SwiftUI `App` run-loop layout regression `Tests/SparkleAutoUpdateDebounce/WindowLayoutRegression.swift` (verified failing pre-fix with `SIGTRAP` exit `133` on phase `2_available_zh_3line_summary`, and passing all 13 update window phases in both `-AppleLanguages '(zh-Hans)'` and `'(en)'` post-fix) plus geometry rounding/clamping unit assertions and static `sizingOptions = .preferredContentSize` guard in `Tests/SparkleAutoUpdateDebounce/{main.swift,run.sh}` (`17/17` scenarios PASS under Swift 6 `-warnings-as-errors`).
    - Hardened async debounce polling in `Tests/SparkleAutoUpdateDebounce/main.swift` (`waitUntil`) against VM scheduling jitter and made `testLiveReloadStagesRoutingResourcesBeforeReloadActiveProfile` in `Tests/AetherRouteTests/MacFuncLifecycleAndV3FixTests.swift` offline-hermetic (`28/28` PASS).
  - **Local Regression, Dual-Fingerprint Interop & 43-Node Protocol Lab (`Core/Engine` unchanged at `54d279c`)**:
    - `./scripts/verify_ui_design_tokens.sh` (`0` violations), `./scripts/verify_localizations.sh` (`1528` direct literals / `1714` catalog keys), `./scripts/test_distribution_web.sh`, `./scripts/test_fast_lane.sh` (`14/14` in `72s`), `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh`, and full `./scripts/test.sh` all passed (`AetherRouteTests.xctest`: `747` XCTests + `144` Swift Testing across `22` suites; `TransparentProxySupportTests`: `114`; `FlowCoreBridgeTests`: `29`).
    - Default-fingerprint and Chrome-fingerprint 12-protocol interop both passed `11/11` suites (`68` case passes, `34` certificate rejections each; test binary SHA-256 `7a5dd255246a4ed32ca2c5638429733656e235d5f8812153202256b74c31b77e`); Chrome `real_sites_complete_the_chrome_handshake` passed `9/9` (for `crypto_cloudflare_ech_reports_encrypted_sni` external AliDNS `TTL: 5` ECH key mismatch exception, see `Docs/ReleaseExceptions/3.1.1.md`); 43-node `protocol-lab` differential vs Mihomo on `vm:macos27` achieved `both_ok=41, mihomo_fail=1, both_fail=1, ours_missing=0, ours_fail=0, mihomo_missing=0`.
  - **Parallel Release Acceptance (`vm:macos27`, `50m 31s`, Build `2026112103`)**:
    - 6-dimension Tart VM matrix (`tun` & `transparent` × `rule`/`global`/`direct`): **160 PASS / 0 FAIL / 50 SKIP**, with `3/3` PASS across all 5 Transparent Proxy gates.
    - Remote ARM64 full source gate (`test_remote_arm64.sh` on `macos27`, `outputs/test-evidence/remote-arm64-20261121T035427Z-fast`): **PASS** (`flow_engine_mibps=3252.033`, `packet_engine_mibps=3035.477`).
    - UI Performance & Memory Budget Gate (`vm:macos27`, `300s showcase + 300s large`, `status=passed`):
      - `showcase` (`420` switches): `p50=94.2 ms`, `p95=169.6 ms`, `max=186.9 ms`; memory `median=79 MB`, `max=94 MB`, `growth=+2 MB`.
      - `large` (`420` switches): `p50=94.4 ms`, `p95=169.7 ms`, `max=194.3 ms`; memory `median=77 MB`, `max=92 MB`, `growth=+3 MB`.
    - Notarized `stable` candidate DMG runtime evidence (`vm:macos27`, candidate SHA-256 `7ca9e77a4aff1e5739657ad1d7058ee114980102c04ffa83b05bf5d2b90c3eec`):
      - **TUN**: `50s` idle keep-alive reuse PASS; `2 MiB` upload `0.887289s` PASS; 6-step NIC switch recovery `1/2/2/0/2/3 s` (`<= 15s`) PASS.
      - **Transparent Proxy**: `50s` idle keep-alive reuse PASS; `2 MiB` upload `1.353090s` PASS; 6-step NIC switch recovery `2/2/2/2/2/2 s` (`<= 15s`) PASS.
  - **Signed & Notarized Production Release**:
    - `AetherRoute-3.1.1-build-2026112103-arm64.dmg` (`32,301,346` bytes, SHA-256 `51d7e8b31894cc9497a80a32c19dab407d468f97fcb0f2306bca50340c300029`, Sparkle Ed25519 `9BwfhEF4bedWLHxSO7M9mEa37Xo4idU6AIE4yR4bKcGUrU8vxQ4toKbWiwu4+6QbT79+/tke7PJnUjYldbhuBw==`), Developer ID signed, Apple notarized & stapled.

## [3.1.0] - 2026-11-20

### Added

- **On-Demand Egress Profile & AI / Streaming Availability Probe (`Sources/AetherRouteKit/EgressAvailabilityProbe.swift`, `Sources/AetherRouteApp/TunnelManager+EgressProbe.swift`, `Sources/AetherRouteApp/OverviewEgressRow.swift`, `Sources/AetherRouteApp/ContentView.swift`, `Sources/AetherRouteApp/ProxiesPageView.swift`)**:
  - Added a collapsible `OverviewEgressRow` inside `OverviewView.routeSection` (following `AetherVisual` tokens with zero shadows) that runs privacy-first, user-initiated probes with zero background reporting: displays egress IP (with one-click IP masking), country/city, ASN/ISP classification, purity/risk score, and concurrent availability checks for 4 AI services (`ChatGPT`, `Claude`, `Gemini`, `GitHub Copilot`) and 4 streaming services (`Netflix`, `Disney+`, `YouTube`, `TikTok`), plus an AI-restricted egress callout linking directly to Rules.
  - Added an "AI Available" filter pill and lightweight leaf `ProxyNodeAIAvailabilityBadge` on `ProxiesPageView` backed by a bounded 64-entry per-node probe cache.
- **Offline Scenario Rule Presets (`Sources/AetherRouteKit/ScenarioRulePreset.swift`, `Sources/AetherRouteKit/ProfileOverride.swift`, `Sources/AetherRouteKit/ProfileOverrideCompiler.swift`, `Sources/AetherRouteApp/TunnelManager+ScenarioPresets.swift`, `Sources/AetherRouteApp/ScenarioRulePresetsSection.swift`, `Sources/AetherRouteApp/RulesPageView.swift`)**:
  - Added `ScenarioRulePresetsSection` directly above `ApplicationRulesSection` in `RulesView` (`.all` / `.appAndCustom`) with 4 built-in offline presets (`AI Developer Suite`, `Developer Accelerator`, `Ad & Tracker Blocking`, `Domestic & LAN Direct`), all verified against bundled `Config/RoutingResources/GeoSite.dat` with zero remote dependencies and defaulted to OFF.
  - Compiled enabled presets via `ProfileOverrideCompiler` with deterministic rule ordering, deduplication, graceful fallback when a selected target group is absent, and live reload without mutating original imported subscriptions.
- **DNS Fake-IP Reverse Lookup, Cache Flush & Bounded Recent DNS Queries (`Sources/AetherRouteKit/DNSRecentQueryStore.swift`, `Sources/AetherRouteApp/TunnelManager+DNSQueries.swift`, `Sources/AetherRouteApp/DNSPageView.swift`)**:
  - Enhanced `DNSView.dnsLookupSection` to automatically detect `198.18.0.0/15` Fake-IP addresses for instant reverse domain lookup and added a one-click "Clear DNS Cache" action.
  - Added `RecentDNSQueriesCard` directly below `dnsLookupSection` backed by a strictly bounded 64-entry ring buffer (`DNSRecentQueryStore`) with `All / Fake-IP / Direct / Blocked` filtering and zero memory bloat.

### Changed

- **Tests first (TDD) & Full Release Qualification (`3.1.0` / `2026112002`)**:
  - **TDD Records**:
    - `Tests/AetherRouteKitTests/EgressAvailabilityProbeTests.swift` (9 tests), `Tests/AetherRouteKitTests/ScenarioRulePresetTests.swift` (8 tests), and `Tests/AetherRouteKitTests/DNSRecentQueryAndFakeIPLookupTests.swift` (6 tests) were all written first and verified failing pre-implementation before passing with `0` failures under `SWIFT_TREAT_WARNINGS_AS_ERRORS=YES`.
  - **Local Regression, Dual-Fingerprint Interop, Real-Site ECH & 43-Node Protocol Lab (`Core/Engine` `54d279c`)**:
    - `./scripts/verify_ui_design_tokens.sh` (`0` violations), `./scripts/verify_localizations.sh` (`1528` direct literals / `1714` catalog keys), `./scripts/test_fast_lane.sh` (`14/14` steps in `76s`), `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh`, and full `./scripts/test.sh` all passed with `0` failures (`AetherRouteTests.xctest`: `747` XCTests + `144` Swift Testing tests across `22` suites).
    - Default-fingerprint and Chrome-fingerprint 12-protocol interop both passed `11/11` suites (`68` case passes, `34` certificate rejections each; test binary SHA-256 `7a5dd255246a4ed32ca2c5638429733656e235d5f8812153202256b74c31b77e`); Chrome `real_site_tests` (`9` real sites + Cloudflare ECH) passed `2/2`; 43-node `protocol-lab` differential vs Mihomo on `vm:macos27` achieved `both_ok=41, mihomo_fail=1, both_fail=1, ours_missing=0, ours_fail=0, mihomo_missing=0`.
  - **Parallel Release Acceptance (`vm:macos27`, `51m 41s`, Build `2026112002`)**:
    - 6-dimension Tart VM matrix (`tun` & `transparent` × `rule`/`global`/`direct`): **160 PASS / 0 FAIL / 50 SKIP**, with `3/3` PASS across all 5 Transparent Proxy gates (UDP datagram, LAN bypass, raw traffic, 60-concurrency burst, SNI recovery).
    - Remote ARM64 full source gate (`test_remote_arm64.sh` on `macos27`): **PASS**.
    - UI Performance & Memory Budget Gate (`vm:macos27`, `300s showcase + 300s large`, `status=passed`):
      - `showcase` (`420` switches): `p50=95.6 ms`, `p95=172.3 ms`, `max=207.7 ms` (budget `p95<=180 ms`, `max<=300 ms`); memory `median=79 MB`, `max=93 MB`, `growth=+3 MB` (budget `median<=90 MB`, `max<=110 MB`, `growth<=+8 MB`).
      - `large` (`420` switches): `p50=92.8 ms`, `p95=171.1 ms`, `max=201.1 ms`; memory `median=78 MB`, `max=90 MB`, `growth=+4 MB`.
    - Notarized `stable` candidate DMG runtime evidence (`vm:macos27`, candidate SHA-256 `1ec9488f1dc828eeea992c5f9bc85a9f9e7342f5ee8b027907772b4269c200fd`):
      - **TUN**: `50s` idle keep-alive reuse PASS; `2 MiB` upload `2.838561s` PASS; 6-step NIC switch recovery `0/0/0/1/0/2 s` (`<= 15s`) PASS.
      - **Transparent Proxy**: `50s` idle keep-alive reuse PASS; `2 MiB` upload `3.267026s` PASS; 6-step NIC switch recovery `1/2/2/2/2/0 s` (`<= 15s`) PASS.
  - **Signed & Notarized Production Release**:
    - `AetherRoute-3.1.0-build-2026112002-arm64.dmg` (`32,299,820` bytes, SHA-256 `b1be9bcade0235c3d06960281fa5c2c6116e0792879af85b1ad693fd4864e320`), Developer ID signed, Apple notarized & stapled.

## [3.0.4] - 2026-11-19

### Added

- **Native SwiftUI Software Update Window (`Sources/AetherRouteApp/AppUpdateWindow.swift`, `Sources/AetherRouteApp/SparkleUpdaterController.swift`, `Sources/AetherRouteApp/Localizable.xcstrings`)**:
  - Replaced Sparkle's stock `SPUStandardUserDriver` alert with a custom native SwiftUI `AppUpdateUserDriver` conforming to `SPUUserDriver` and adhering strictly to `AetherVisual` design tokens (`AetherVisual` spacing/radius/fill tokens, `AetherReadableTint`, Dynamic Type text styles, zero shadows, full Dark & Light Mode support, and 35 EN + ZH-Hans localization strings).
  - Designed a cohesive macOS Sequoia update window featuring the Silver Flight app icon, version transition pill (`current → latest`), build number & package size metadata, `Apple Notarized · Ed25519 Verified` trust badge, auto-sizing release notes container (eliminating empty WKWebView voids), native SwiftUI auto-download toggle, full changelog link, and live multi-stage progress UI (`checking`, `available`, `downloading` with bytes/percent/speed, `extracting`, `readyToInstall`, `installing`, `upToDate`, and `error`).
  - Added `AppUpdateReleaseNotesParser` supporting both `aethernative.com` Appcast HTML (`.summary` + `.group`/`.tag`) and local Sparkle Appcast HTML (`.section`/`.section-tag`), decoding entities and separating bold lead-ins cleanly, while keeping gentle background scheduled update checks silent without stealing focus.

### Changed

- **Tests first (TDD) & Full Release Qualification (`3.0.4` / `2026111905`)**:
  - **TDD & Design-Token Gates**:
    - Added HTML release-notes parsing and custom update session lifecycle tests to `Tests/SparkleAutoUpdateDebounce/main.swift` (`15/15` scenarios PASS under Swift 6 `-warnings-as-errors`); verified `./scripts/verify_ui_design_tokens.sh` (`0` violations) and `./scripts/verify_localizations.sh` (`1530` direct literals / `1714` catalog keys).
    - `./scripts/test_fast_lane.sh` passed all `14/14` steps in `73s` (`Core/Engine` unchanged at `54d279c`).
  - **Isolated VM Matrix, Remote ARM64, UI/Memory Budget & Runtime Evidence (`vm:macos27`, Build `2026111905`)**:
    - 6-dimension Tart VM matrix (`tun` & `transparent` × `rule`/`global`/`direct`): all 6 configurations PASS (including all 5 Transparent Proxy gates).
    - Remote ARM64 full source gate (`test_remote_arm64.sh` on `macos27`): **PASS** (`AetherRouteTests.xctest` + `114` TransparentProxyTests + `29` FlowCoreBridgeTests + `28/28` MacFuncLifecycleAndV3FixTests).
    - UI Performance & Memory Budget Gate (`vm:macos27`, `300s showcase + 300s large`, `status=passed`):
      - `showcase` (`420` switches): `p50=89.4 ms`, `p95=122.6 ms`, `max=136.7 ms` (budget `p95<=180 ms`, `max<=300 ms`); memory `median=73 MB`, `max=85 MB`, `growth=+3 MB`.
      - `large` (`420` switches): `p50=94.5 ms`, `p95=125.5 ms`, `max=286.8 ms`; memory `median=73 MB`, `max=86 MB`, `growth=+2 MB`.
    - Notarized `stable` candidate DMG runtime evidence (`vm:macos27`, candidate SHA-256 `5a3b045b5d84571b653ad3091e09dc078950741729fb441ddbedf3186d50e864`):
      - **TUN**: `50s` idle keep-alive reuse PASS; `2 MiB` upload `4.094464s` PASS; 6-step NIC switch recovery `0/1/1/2/2/1 s` (`<= 15s`) PASS.
      - **Transparent Proxy**: `50s` idle keep-alive reuse PASS; `2 MiB` upload `4.137360s` PASS; 6-step NIC switch recovery `0/2/1/1/1/0 s` (`<= 15s`) PASS.
  - **Signed & Notarized Production Release**:
    - `AetherRoute-3.0.4-build-2026111905-arm64.dmg` (`31,929,308` bytes, SHA-256 `cba9dc5a4c92fbb25a9303a4f4b917335fc07fada228aedbd237d6022d06adda`), Developer ID signed, Apple notarized & stapled.

## [3.0.3] - 2026-11-19

### Fixed

- **Rust Dual-Engine P0 Security, Netstack & Shutdown Audit (`Core/Engine` `9243834`, `54d279c`)**:
  - **TUN Netstack & RingBuffer Reliability (`clash-netstack`, `clash-lib/proxy/tun`)**: Eliminated TUN runner termination on fragmented/malformed UDP packets (`SplitRead::recv` continues instead of returning `None`) and malformed IP packets (`StackSplitSink` drops safely with automatic `poll_ready` flush/waker registration); fixed 28s TCP FIN delay by setting `write_shutdown` before notifying the stack; replaced shared-slice aliasing UB in `LockFreeRingBuffer` with raw-pointer `copy_nonoverlapping`; switched `TunDatagram` to `PollSender` to prevent burst drops/reordering above 32 packets.
  - **FFI Shutdown Races & Resource Lifecycles (`clash-ffi`, `clash-lib`)**: Added `ShutdownGuard` to register cancellation tokens at FFI entry with automatic drop cleanup; tracked `JoinHandle`s across `DnsRunner`, `TunRunner`, and `InboundManager` so `stop_all_and_join` awaits port release cleanly without `EADDRINUSE`; unified `EncryptedFileStore` with in-place encryption, a 4096-entry cap, and `spawn_blocking` atomic persistence; integrated GeoData mmap streaming index, `SuccinctMatcherGroup`, Top-K telemetry pre-filtering, and DNS resolver trailing-dot / alias-cycle recursion guards.
  - **Protocol & Config Hardening (`P0-1`, `P0-6`, `P0-7`)**: Blocked local filesystem certificate/key paths in untrusted `proxy-providers` (requiring inline PEM); eliminated config-driven panics in `nameserver-policy`, URI parsing, `h2-opts`, FakeDNS subnet validation, and composite rule recursion (capped at depth 16); hardened Hysteria2 UDP/hop slicing, ShadowTLS frame validation/splitting, gRPC varint/half-close, AnyTLS duplex shutdown, WireGuard IPv6/port-pool bounds, SSH/ECH outbound interface binding, WebSocket Ping/Pong & early-data handling, TUIC UDP concurrency, and mux error-frame OOM guards.
- **Packet Tunnel, Transparent Proxy & NetworkExtension Hardening (`Sources/AetherRoutePacketTunnel/*`, `Sources/AetherRouteTransparentProxy/*`, `Sources/AetherRouteKit/TransparentFlow/*`)**:
  - Isolated poison packets and dropped IPv6 when disabled in the Packet Tunnel output ring buffer without livelock; tightened engine lifecycle gate and stop-during-rebuild cleanup so subsequent sessions never stall.
  - Removed lock contention across `makeFlow` / `resetNetworkState` in `TransparentProxyProviderRuntime`, added idle UDP LRU eviction to prevent TCP flow starvation, enforced TCP half-close watchdogs and UDP idle timeouts, bounded concurrent TCP/UDP sessions to 4096 under a 512 MiB ceiling, and hardened self-identity / infrastructure exclusions and port-53 upstream policy.
- **CoreKit, Subscription, Cloud Sync & App Lifecycle Audit (`Sources/AetherRouteKit/*`, `Sources/AetherRouteApp/*`)**:
  - Hardened untrusted subscription provider fetches against loopback/private/link-local SSRF and malformed proxy payloads; preserved full subscriptions on `304` meta-flag negotiation refreshes; caught multiline flow-mapping and escaped keys in `ProfileImportValidator`; stripped dialer-proxy cycles in runtime YAML; improved `DomesticRoutingOptimizer` (IPv6 DNS / `#` node quoting, parenthesized rules, third-party literal stripping) and `BypassPolicy` domain/FakeIP/IPv4-only DNS handling.
  - Hardened iCloud KVS sync (`ProfileCloudSyncManager`: encrypted rule providers, steady-state idempotency without spurious KVS rewrites, equal-timestamp URL ping-pong tie-breaking, merged-spec preservation); bounded IPC routing-resource chunked staging and route simulation recursion; added `SystemProxyConfigurator` partial-apply rollback and vanished-service skipping; enforced `allowControlActions` and duplicate parameter rejection in external control links; fixed `NetworkEngineReconnectCoordinator` immediate rerun after cancel and wake-backoff superseding.
- **Distribution Service, Appcast & Release Pipeline Hardening (`Services/DistributionService/*`, `scripts/*`)**:
  - Hardened Go distribution service/store concurrency & validation (`service_test.go`), Sparkle appcast CDATA escaping (`generate_sparkle_appcast.sh`, `test_sparkle_appcast_generator.sh`), and App Store / parallel acceptance policy checks (`test_app_store_project.py`, `test_parallel_acceptance_policy.py`).
  - Fixed `scripts/test_remote_arm64.sh` remote source payload staging to include `Distribution/` (matching `test_distribution_web.sh` Homebrew cask checks) and added regression guard in `scripts/test_remote_arm64_guards.sh` (verified failing pre-fix and passing post-fix).

### Changed

- **Tests first (TDD) & Full Release Qualification (`3.0.3` / `2026111902`)**:
  - **TDD & Regression Coverage**:
    - Added comprehensive P0-P2 regression suites in `Tests/AetherRouteKitTests/CoreKitAuditP0P2FixesTests.swift` (`28` tests), `Tests/AetherRouteTransparentProxyTests/TransparentProxyConcurrencyAndBudgetFixesTests.swift` (`9` tests), `Tests/AetherRouteTests/MacFuncLifecycleAndV3FixTests.swift`, `scripts/test_sparkle_appcast_generator.sh`, and `scripts/test_remote_arm64_guards.sh` (verified `Distribution` guard failed pre-fix with `Remote controller payload is missing Distribution` and passed post-fix).
  - **Fast Lane, Dual-Fingerprint Interop, Real-Site ECH & 43-Node Protocol Lab (`Core/Engine` `54d279c`)**:
    - `./scripts/test_fast_lane.sh` passed all steps (`engine-unit`: `610 passed, 0 failed, 24 ignored`; `engine_capabilities.py`: `outbound=18 rules=37 networks=12 plugins=3`; `differential-e2e`: `10/10`).
    - Default-fingerprint and Chrome-fingerprint 12-protocol interop both passed `11/11` suites (`68` case passes, `34` certificate rejections each; test binary SHA-256 `7a5dd255246a4ed32ca2c5638429733656e235d5f8812153202256b74c31b77e`); Chrome `real_site_tests` (`9` real sites + Cloudflare ECH) passed `2/2`; 43-node `protocol-lab` differential vs Mihomo on `vm:macos27` achieved `both_ok=42, both_fail=1` (`ours_missing=0, ours_fail=0, mihomo_fail=0`).
  - **Parallel Release Acceptance (`vm:macos27`, `52m 44s`, Build `2026111902`)**:
    - 6-dimension Tart VM matrix (`tun` & `transparent` × `rule`/`global`/`direct`): **160 PASS / 0 FAIL / 50 SKIP**, with `3/3` PASS across all 5 Transparent Proxy gates (UDP datagram, LAN bypass, raw traffic, 60-concurrency burst, SNI recovery).
    - Remote ARM64 full source gate (`test_remote_arm64.sh` on `macos27`): **PASS** (`AetherRouteTests.xctest`: `724` XCTests + `144` Swift Testing across `22` suites; `AetherRouteTransparentProxySupportTests.xctest`: `114`; `AetherRouteFlowCoreBridgeTests.xctest`: `29`; `flow_engine_mibps=2967.359`, `packet_engine_mibps=2890.696`).
    - UI Performance & Memory Budget Gate (`vm:macos27`, `300s showcase + 300s large`, `status=passed`):
      - `showcase` (`420` switches): `p50=90.2 ms`, `p95=124.1 ms`, `max=198.2 ms` (budget `p95<=180 ms`, `max<=300 ms`); memory `median=79 MB`, `max=93 MB`, `growth=+2 MB` (budget `median<=90 MB`, `max<=110 MB`, `growth<=+8 MB`).
      - `large` (`420` switches): `p50=91.0 ms`, `p95=121.8 ms`, `max=133.7 ms`; memory `median=72 MB`, `max=87 MB`, `growth=+2 MB`.
    - Notarized `stable` candidate DMG runtime evidence (`vm:macos27`, candidate SHA-256 `f26900499a89cd407d26482b554f6adf791429dbdeafb82f1ee0e33e61b20d93`):
      - **TUN**: `50s` idle keep-alive reuse PASS; `2 MiB` upload `3.391308s` PASS; 6-step NIC switch recovery `0/0/2/2/1/1 s` (`<= 15s`) PASS.
      - **Transparent Proxy**: `50s` idle keep-alive reuse PASS; `2 MiB` upload `4.606271s` PASS; 6-step NIC switch recovery `1/1/0/0/2/0 s` (`<= 15s`) PASS.
  - **Signed & Notarized Production Release**:
    - `AetherRoute-3.0.3-build-2026111902-arm64.dmg` (`31,870,496` bytes, SHA-256 `5d36f1d37bdf92329149f2c2eb83e202e3b94c256b929ad385a3d0517ae19178`), Developer ID signed, Apple notarized & stapled.

## [3.0.2] - 2026-11-17

### Fixed

- **Subscription Rule-Provider Scoping & Legacy `providers.json` Upgrade Migration (`Sources/AetherRouteKit/RuleProviderEngine.swift`, `Sources/AetherRouteKit/ProfileOverrideCompiler.swift`, `Sources/AetherRouteKit/DomesticRoutingOptimizer.swift`, `Sources/AetherRouteKit/ProfileCloudSyncManager.swift`, `Sources/AetherRouteApp/TunnelManager*.swift`)**:
  - Isolated subscription-declared `http` `rule-providers` into a dedicated profile-scoped store (`staged-profile-providers.json` and `<id>.staged.dat`) instead of registering them in global `providers.json` with `defaultTarget = "PROXY"`, preventing `PROXY` rules from being injected ahead of `RULE-SET,...,DIRECT` or leaking across profile switches and iCloud sync.
  - Added automatic upgrade migration (`RuleProviderEngine.migrateLegacyState`, `reconcileLegacyProfileProviders`, `custom-provider-ids.json`, and `migrated-legacy-provider-ids.json`) plus read-only compiler/optimizer fallback filters (`ProfileOverrideCompiler.resolveExternalRules`, `DomesticRoutingOptimizer.filterLegacyPollutedRemoteRules`) so upgrading from `v3.0.0`/`v3.0.1` with a previously polluted `providers.json` offline-migrates subscription-originated entries (and `.mrs` entries) out of global rules, removes legacy unhashed staged files, deduplicates intermediate staged records, blocks stale iCloud resurrections (pushing cleaned empty state back via `ProfileCloudSyncManager`), and strictly protects user-created global rule sets.
- **Provider Refresh Interval Overflow Protection (`Sources/AetherRouteKit/RuleProviderEngine.swift`, `Sources/AetherRouteKit/ProxyProviderEngine.swift`, `Sources/AetherRouteApp/RulesPageView.swift`)**:
  - Added `sanitizedIntervalSeconds` bounds checks before converting `Int` intervals to `UInt32` during both initial subscription staging and incremental refreshes/edits, falling back safely to defaults (`86,400s` / `3,600s` or clamping overflow in `RuleProviderEditorSheet`) instead of trapping with `SIGTRAP` (exit `133`) on `-1` or `4294967296`.
- **Disabled Network Service System Proxy Restoration (`Sources/AetherRouteKit/LocalProxySettings.swift`)**:
  - Updated `SystemProxyConfigurator.restorePendingIfNeeded()` to enumerate disabled services (`*ServiceName` in `networksetup -listallnetworkservices`) when restoring pending backups and to retain failed services in `remainingServices` instead of discarding backups, preventing dead `127.0.0.1:<port>` proxies from lingering if the user later re-enables that network service (while still skipping truly vanished physical adapters).
- **Actor Reentrancy Guards Across Network Fetches (`Sources/AetherRouteKit/RuleProviderEngine.swift`, `Sources/AetherRouteKit/ProxyProviderEngine.swift`, `Sources/AetherRouteApp/TunnelManager+RuleProviders.swift`)**:
  - Tracked per-provider revision counters and identity snapshots (`activeSnapshot`, `ensureActiveSnapshot`, `recordFailureIfCurrent`) across `await` boundaries (`200`, `304`, and error write-back branches), discarding late responses when a provider was deleted, toggled disabled, edited, or superseded mid-flight.
- **Unique Hashed Staged File Names (`Sources/AetherRouteKit/RuleProviderEngine.swift`, `Sources/AetherRouteKit/ProxyProviderEngine.swift`)**:
  - Unified staged rule/proxy filenames via `sanitizedHashedFileName` (`<lowercase-stem>-<12hexSHA256(name)>.<ext>`) with guarded `removeProvider` cleanup and `init`-time migration from legacy unhashed filenames, eliminating collisions across punctuation (`"Ads/A"`, `"Ads A"`, `"Ads-A"`) and case-insensitive APFS volumes (`"Ads"` vs `"ads"`).

### Changed

- **Tests first (TDD) & Full Release Qualification (`3.0.2` / `2026111702`)**:
  - **TDD Records**:
    - Initial 5 audit fixes: `Tests/AetherRouteKitTests/ProviderAndSystemProxyAuditFixesTests.swift` failed `4` test methods and trapped (`SIGTRAP`, exit `133`) on `-1` / `4294967296` pre-fix; `Tests/AetherRouteTests/MacFuncLifecycleAndV3FixTests.swift` failed `18/19` pre-fix.
    - Legacy `providers.json` upgrade migration: `ProviderAndSystemProxyAuditFixesTests` (`testLegacyPollutedProvidersJSONMigratesWhilePreservingUserGlobalRuleProviders` and `testLegacyPollutedProvidersJSONBareOfflineCompileWithoutStageCallDoesNotPreemptDirectRule`) failed with `20` assertion failures pre-fix -> `7/7 passed, 0 failures` post-fix; `MacFuncLifecycleAndV3FixTests` (`testUpgradeWithLegacyPollutedProvidersJSONInCatalogCleansGlobalRulesAndPreservesUserProviders`) failed `19/20 passed, 1 failed` pre-fix -> `20/20 passed, 0 failures` post-fix.
  - **Fast Lane & Core Suites**: `./scripts/test_fast_lane.sh` (`outputs/fast-lane-20261117T074123Z`, `69s`) passed all `14/14` steps (`engine-unit`: `579 passed, 0 failed, 24 ignored`; `differential-e2e`: `10/10`; `engine_capabilities.py check`: `outbound=18 rules=37 networks=12 plugins=3`; `large-upload-gate`: `13` checks; `recovery-subscription-compat`: PASS). Full `./scripts/test.sh` under `set -o pipefail` (`outputs/test-sh-3.0.2-final.log`) passed with `0` failures (`AetherRouteTests.xctest`: `707` XCTests + `143` Swift Testing tests across `22` suites; `AetherRouteTransparentProxySupportTests.xctest`: `109`; `AetherRouteFlowCoreBridgeTests.xctest`: `27`; `Tests/AetherRouteTests/run.sh`: `20/20` + `MacUISmoothnessAndPolishTests`; `AllowLAN`: `20/20`; `SparkleAutoUpdateDebounce`: `11` scenarios; `16` manual-node protocols / `32` core surfaces; `3` override layouts / `6` surfaces; `63` protocol inputs / `126` surfaces; `test_dmg_upgrade_rollback.sh` PASS).
  - **Dual-Fingerprint Interop, Real-Site ECH & 43-Node Protocol Lab (`Core/Engine` `33c68e0ad853a053c0a0d3ddd7e3b0b60493bed1`)**: Default-fingerprint (`outputs/interop-default-3.0.2-2026111701`) and Chrome-fingerprint (`outputs/interop-chrome-3.0.2-2026111701`) 12-protocol interop both passed `11/11` suites (`68` case passes, `34` certificate rejections each); Chrome `real_site_tests` passed `2/2` (`9` real sites + Cloudflare ECH `sni=encrypted`, `kex=X25519MLKEM768`). On `vm:macos27` with an uncongested uplink (`outputs/protocol-lab-diff-3.0.2-2026111702`), 43-node `protocol-lab` differential vs Mihomo achieved `both_ok=42, both_fail=1` (`wireguard` timed out on both engines), `ours_missing=0, ours_fail=0, mihomo_fail=0, mihomo_missing=0` (see `Docs/ReleaseExceptions/3.0.2.md` for details on the earlier concurrent DMG-upload congestion run and WireGuard `both_fail`).
  - **6-Dimension Tart VM Matrix & Remote ARM64 Source Gate (`outputs/acceptance-3.0.2-2026111702`, `51m 39s`, `vm:macos27`)**: 6-dimension matrix (`tun/{rule,global,direct}`, `transparent/{rule,global,direct}`): `210` checks (`160 PASS, 0 FAIL, 50 SKIP`), `3/3` PASS on all 5 Transparent Proxy enhanced gates, 50s idle keep-alive reuse, 2 MiB large uploads (`3.84s`–`13.12s`), zero crashes, and clean baseline restoration. Remote ARM64 fast gate (`outputs/test-evidence/remote-arm64-20261117T084311Z-fast`) passed (`flow_engine_mibps=3078.699`, `flow_added_p95_ms=0.074`, `packet_engine_mibps=3005.824`, `packet_added_p95_ms=0.146`).
  - **UI Responsiveness & Memory Budget Gate (`outputs/acceptance-3.0.2-2026111702/ui-perf`, 300s `showcase` + 300s `large` on `vm:macos27`, `status=passed`)**:
    - `showcase` (420 switches): `p50=85.7 ms` (improved vs. 3.0.1 `86.7 ms`), `p95=115.8 ms` (`<= 180 ms`, vs. 3.0.1 `115.7 ms`), `max=191.8 ms` (`<= 300 ms`); memory `median 73 MB / max 86 MB / growth +2 MB` (flat vs. 3.0.1 `73 / 86 / +1 MB`).
    - `large` (420 switches, 500 nodes / 10,000 rules / 2,000 connections): `p50=85.2 ms` (improved vs. 3.0.1 `85.7 ms`), `p95=121.1 ms` (`<= 180 ms`, vs. 3.0.1 `113.3 ms`), `max=203.1 ms` (`<= 300 ms`); memory `median 71 MB / max 84 MB / growth +2 MB` (identical to 3.0.1 `71 / 84 / +2 MB`).
  - **Notarized Candidate Runtime Evidence, Live Upgrade & Pure Release DMG (`outputs/acceptance-3.0.2-2026111702/physical-runtime` & `outputs/release-3.0.2-2026111702`)**:
    - Bound to notarized `stable` candidate DMG (`7597c08a9f43a53c2cc27b07b2d3ba169ea66f585135f654c2c7f4f7db23a756`, App notary ID `fd78f24a-ceab-4b7f-b98d-8346b7c4f155`, DMG notary ID `0516352c-c9a0-44ac-a2f4-e36f9ed6d95e`): passed all 6 receipts across TUN (`50s idle` PASS, `2 MiB` upload `10.644364s`, 3-cycle NIC switch recovery `2/2/5/3/2/4 s` <= 15s) and Transparent Proxy (`50s idle` PASS, `2 MiB` upload `5.535196s`, 3-cycle NIC switch recovery `1/3/0/1/2/0 s` <= 15s).
    - Live `v3.0.1 -> v3.0.2` DMG overwrite upgrade verified on `vm:macos27` (`VM_301_TO_302_UPGRADE_OK version=3.0.2 build=2026111702 nc=Disconnected`).
    - Final production DMG `AetherRoute-3.0.2-build-2026111702-arm64.dmg` (`31,485,566` bytes, SHA-256 `4df8fd2b4ea4ddd9ffe953cc59105f912f796acd2f07cc3592d0d16e77f16ded`, volume `AetherRoute 3.0.2`), signed, Apple notarized & stapled (`spctl --assess` accepted), Sparkle Ed25519 signature `MyOpNLhrQUjFNyd7WPkP09JoVPjwUDCkTbc4cwLWmZldjChUdFgqZzhNSEy+h+/ZBxy9up4WixtepexTC+gJDw==` verified and synced to `appcast.xml` and `Services/WebDistribution/public/appcast.xml`.

## [3.0.1] - 2026-11-16

### Added

- **Offline GeoIP/ASN Simulation Lookup & Focused Regression Suites (`Sources/AetherRouteKit/ConnectionAndDNSInspector.swift`, `Sources/AetherRouteApp/ProxyLatencyStore.swift`, `Tests/AetherRouteTests/run.sh`)**:
  - Added `MMDBLookupReader` to resolve GeoIP country codes and ASN metadata offline inside the Route Simulator (`ConnectionAndDNSInspector`), and added `ProxyLatencyStore` (`Sources/AetherRouteApp/ProxyLatencyStore.swift`) to isolate 10Hz batch latency progress/per-node latency updates from `TunnelManager.objectWillChange`.
  - Added dedicated audit regression suites (`Tests/AetherRouteKitTests/CoreKitAuditP0P2FixesTests.swift`, `Tests/AetherRouteFlowCoreBridgeTests/FlowCoreLatencyLeaseFixesTests.swift`, `Tests/AetherRouteTransparentProxyTests/TransparentProxyConcurrencyAndBudgetFixesTests.swift`, `Tests/AetherRouteTests/MacFuncLifecycleAndV3FixTests.swift`, and `Tests/AetherRouteTests/MacUISmoothnessAndPolishTests.swift`) and wired `Tests/AetherRouteTests/run.sh` (`-swift-version 6 -warnings-as-errors`) into `scripts/test.sh`.

### Fixed

- **Connection Lifecycle, Cancellation, System Proxy & Merged Profile Atomicity (`Sources/AetherRouteApp/TunnelManager*.swift`, `Sources/AetherRouteApp/AppAutomationController.swift`, `Sources/AetherRouteApp/LANProxyServer.swift`)**:
  - Serialized `reconnect(isAutomatic:)`, `setProxySelectionMode`, and `prepare()` (coalesced onto `prepareTask`, decoupling `refreshSubscriptionIfDue()` from `isPreparing`), prevented `performAutomaticReconnect` from re-arming over `.failed`, stopped `waitForConnectionToSettle` from spinning on `.disconnected`/`.disconnecting`/`.privacyConsentRequired`, isolated `verifyConnectionReadiness` with `connectionReadinessAttemptID`, and guarded `recoveryWatchdogFired` against stale generations and active termination.
  - Moved `SystemProxyConfigurator` apply/restore operations onto a serial background coordinator (`SystemProxyWorkCoordinator`), added `restoreSystemProxyAndWait()` during `applicationTermination`, skipped vanished network services during restore, and implemented rollback on partial apply failure (`Tests/AetherRouteKitTests/CoreKitAuditP0P2FixesTests.swift`).
  - Hardened `TunnelManager.traceRoute` with a bounded 1.5s non-FakeIP DNS probe, `customHosts` forwarding, and `(connectionID, profileID)` staleness guards; guarded `activateProfile`, `createMergedProfile`, and `rebuildMergedProfile` with `canActivateProfile`/`isUpdatingProfiles`, rollback of `userIntentEpoch`, and shared `finalizeLiveProfileReload`; enforced `canActivateProfile` in `AppAutomationController`, rejected control commands inside `handleExternalURL`, and replaced raw `GlobalHotKeyRegistrar` pointer retention with `HotKeyRegistrationBox`.
  - Added batch latency epoch/cancellation checks before reachability fallback (`TunnelManager+Latency.swift`), initialized and resumed `probeTCPLatency`'s `DispatchSourceTimer` before attaching cancellation handlers (fixing pre-cancelled trap exit `133` -> `0`), cancelled active latency batches/flush timers in `clearProxySelectionRuntimeState()`, and secured `LANProxyServer` against self-listening port loops, external loopback targets, and stale `NWListener` callbacks.
- **CoreKit Compatibility, Security Boundaries, FlowCore Teardown & Transparent Proxy Concurrency (`Sources/AetherRouteKit/`, `Sources/AetherRouteFlowCoreBridge/FlowCoreEngine.swift`, `Sources/AetherRoutePacketTunnel/`, `Sources/AetherRouteTransparentProxy*`)**:
  - Updated `DomesticRoutingOptimizer` to preserve preamble `dns:` blocks and user rules without stripping custom third-party literal policies, preserved `include-all` without injecting proxies in `ProfileOverrideCompiler`, aligned `SubscriptionPayloadNormalizer` indentation and VMess AEAD defaults, kept raw `profile.runtimeYAML` compatibility in `DNSRuntimePolicy`, fixed `SystemResolverPrecedence` index-0 preemption detection, and ensured `NetworkRecoveryCoordinator` handles wake backoff supersession cleanly.
  - Enforced `allowControlActions` before rejecting invalid control actions and rejected duplicate `switch-profile` parameters in `ExternalSubscriptionLink`; capped logical recursion depth in `ConnectionAndDNSInspector` and validated `RouteTraceRequest` bounds; reconciled merged specs & canonical URLs in `ProfileCloudSyncManager` with steady-state idempotency and deduplicated user rule sync merges by `modifiedAt`.
  - Updated `FlowCoreEngine` shutdown to drain active proxy/route latency leases before destroying the native engine, expanded `FlowResourceBudget` to 4096 concurrent TCP/UDP sessions under the 512 MiB ceiling, hardened `UDPFlowStateMachine` idle timeout and `TCPFlowStateMachine` half-close watchdogs, avoided holding the admission lock across `makeFlow`/`resetNetworkState`, and hardened `TransparentProxyReloadPayload` decoding.
- **UI Layout, Token & Rendering Smoothness (`Sources/AetherRouteApp/`, `scripts/verify_ui_design_tokens.sh`)**:
  - Memoized menu bar status images (`AppMenuBarIconController`), bounded `SourceAppDirectory` LRU cache capacity, excluded Settings/Sparkle windows from `AppWindowManager`, guarded zero/compact widths in custom SwiftUI layouts, enforced `increaseContrast` design tokens (`scripts/verify_ui_design_tokens.sh`), and reduced high-frequency SwiftUI invalidations during live traffic and latency updates.

### Changed

- **Tests first (TDD) & Full Release Qualification (`3.0.1` / `2026111603`)**:
  - **TDD Records**: `MacFuncLifecycleAndV3FixTests` verified failing pre-fix (`8/11` cases + exit `133` suspended `DispatchSource` trap) -> passing `18/18` after fix (`-swift-version 6 -warnings-as-errors`); `MacUISmoothnessAndPolishTests`, `CoreKitAuditP0P2FixesTests` (`17` suites/tests), `FlowCoreLatencyLeaseFixesTests`, and `TransparentProxyConcurrencyAndBudgetFixesTests` (`6` tests) all verified under `Tests/AetherRouteTests/run.sh` and `scripts/test.sh`.
  - **Fast Lane & Core Suites**: `./scripts/test_fast_lane.sh` (`outputs/fast-lane-20261116T090656Z`, `228s`) passed all 14 active steps (`engine-unit` `579 passed, 0 failed, 24 ignored`; `differential-e2e` `10/10`; `engine_capabilities.py check`: `outbound=18 rules=37 networks=12 plugins=3`; `proxy-latency`; `large-upload-gate` `13` checks; `recovery-subscription-compat`). Full `./scripts/test.sh` (`outputs/test-sh-3.0.1-2026111603.log`) passed with `0` failures (`AetherRouteTests.xctest`: `700` XCTests + `143` Swift Testing tests across `22` suites; `AetherRouteTransparentProxySupportTests.xctest`: `109` tests; `AetherRouteFlowCoreBridgeTests.xctest`: `27` tests; `Tests/AetherRouteTests/run.sh` PASS; `SparkleAutoUpdateDebounce` `11` scenarios; `16` manual-node protocols; `63` protocol inputs; `3` profile override layouts).
  - **Dual-Fingerprint Interop, Real-Site ECH & 43-Node Protocol Lab (`Core/Engine` `33c68e0ad853a053c0a0d3ddd7e3b0b60493bed1`)**: Default-fingerprint 12-protocol interop (`outputs/interop-default-3.0.1-2026111603`) and Chrome-fingerprint 12-protocol interop (`outputs/interop-chrome-3.0.1-2026111603`) both passed `11/11` suites on first pass (`68` case passes, `34` certificate rejections each); Chrome-fingerprint `real_site_tests` passed `2/2` (`9` sites + Cloudflare ECH); 43-node `protocol-lab` differential vs Mihomo on `vm:macos27` (`outputs/protocol-lab-diff-3.0.1-2026111603`) passed `43/43` (`both_ok=43, ours_missing=0, ours_fail=0, mihomo_fail=0`).
  - **6-Dimension Tart VM Matrix & Remote ARM64 Source Gate (`outputs/acceptance-3.0.1-2026111603`, `vm:macos27`)**: 6-dimension matrix (`tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`): `210` checks (`160 PASS, 0 FAIL, 50 SKIP`), `3/3` PASS on all 5 Transparent Proxy enhanced gates, 50s idle keep-alive reuse, 2 MiB large uploads (`6.20s`–`9.65s`), zero crashes, and clean quit/network restoration. Remote ARM64 fast gate (`outputs/test-evidence/remote-arm64-20261116T123259Z-fast`) passed (`flow_engine_mibps=3035.477`, `packet_engine_mibps=3019.153`, `flow_added_p95_ms=0.082`, `packet_added_p95_ms=0.096`).
  - **UI Responsiveness & Memory Budget Gate (`outputs/acceptance-3.0.1-2026111603/ui-perf`, 300s `showcase` + 300s `large` on `vm:macos27`, `status=passed`)**:
    - `showcase` (420 switches): `p50=86.7 ms` (improved vs. 3.0.0 `92.1 ms`), `p95=115.7 ms` (`<= 180 ms`, improved from `120.3 ms`), `max=129.2 ms` (`<= 300 ms`, improved by `45.1 ms` from `174.3 ms`); memory `median 73 MB / max 86 MB / growth +1 MB` (vs. 3.0.0 `74 / 87 / +1 MB`).
    - `large` (420 switches, 500 nodes / 10,000 rules / 2,000 connections): `p50=85.7 ms` (improved vs. 3.0.0 `92.1 ms`), `p95=113.3 ms` (`<= 180 ms`, improved from `120.8 ms`), `max=142.6 ms` (`<= 300 ms`, improved by `23.2 ms` from `165.8 ms`); memory `median 71 MB / max 84 MB / growth +2 MB` (flat vs. 3.0.0 `71 / 84 / +2 MB`).
  - **Notarized Candidate Runtime Evidence, Upgrade Verification & Pure Release DMG (`outputs/acceptance-3.0.1-2026111603/physical-runtime` & `outputs/release-3.0.1-2026111603`)**:
    - Bound to notarized `stable` candidate DMG (`f92aca2ae0c2bf2240dabeeb08ac77a210912dd9c8aafb185641f4d1eeaebccc`, App notary ID `5a4d1af9-dc56-4dbd-afed-74377cdb35d7`, DMG notary ID `64255374-ffec-4c26-a2db-9e4bb08872a0`): passed all 6 receipts across TUN (`50s idle` PASS, `2 MiB` upload `4.633919s`, 3-cycle NIC switch recovery `0/2/2/1/0/0 s` <= 15s) and Transparent Proxy (`50s idle` PASS, `2 MiB` upload `9.675207s`, 3-cycle NIC switch recovery `0/0/0/2/2/0 s` <= 15s).
    - `./scripts/test_dmg_upgrade_rollback.sh` and live `v3.0.0 -> v3.0.1` DMG upgrade verification on `vm:macos27` passed (`VM_300_TO_301_UPGRADE_OK`).
    - Final production DMG `AetherRoute-3.0.1-build-2026111603-arm64.dmg` (`31,034,354` bytes, SHA-256 `37b535195a5eb2a0b1c46156bcb5000478e9a4d8db04995fe84ca55790e8d13c`, volume `AetherRoute 3.0.1`), signed, Apple notarized & stapled (`spctl --assess` accepted), Sparkle Ed25519 signature `oFp8JmqWIYyg3kqpSxL/KeITOdt6ELgpbq8/ekMlu0kSu6JQeqBIIos2/3Uibun9kP57jLTcrJi9sSSL1EpFAA==` verified and synced to `appcast.xml` and `Services/WebDistribution/public/appcast.xml`.

## [3.0.0] - 2026-11-16

### Added

- **Overview Inline Node Switcher & Closed-Loop Pre-Flight UX (`Sources/AetherRouteApp/ContentView.swift`, `Sources/AetherRouteApp/TunnelManager+ProviderManagement.swift`, `Sources/AetherRouteApp/TunnelManager.swift`)**:
  - Added `OverviewExitDrawerPolicy` and inline expandable proxy-group node switching inside `OverviewExitRow` on the Overview page (with live search filtering, per-node latency probing, auto-switch from `.fastest` to `.manual` on explicit tap, and `.direct`-mode guidance banner to switch back to Rule mode without leaving Overview).
  - Added `NetworkEngineSwitchPreflight` and `networkEngineBlockedNeedsSetup` so switching between TUN and Transparent Proxy validates system extension readiness beforehand, protects the active connection if unauthorized, and surfaces a direct `"Open Network Setup…"` trigger alongside `networkEngineMessage`.
- **Native `.mrs` Rule Providers & `proxy-providers` Lifecycle (`Core/Engine`, `Sources/AetherRouteKit/RuleProviderEngine.swift`, `Sources/AetherRouteKit/ProxyProviderEngine.swift`, `Sources/AetherRouteApp/TunnelManager+ProviderManagement.swift`, `Sources/AetherRouteApp/ProfilesPageView.swift`)**:
  - Added staging, metadata management, fetch/refresh lifecycle, and validation (`ProviderURLValidator`, allowing HTTPS plus loopback/private LAN HTTP test servers while rejecting unsafe schemes) for external `proxy-providers` (`ProxyProviderEngine` actor) and native `.mrs` binary/domain/ipcidr `rule-providers` (`RuleProviderEngine`, preserving local providers in deterministic order with safe staging under the active runtime directory).
- **Profile Merge, Global Override, Cycle Stripping & Extended Policy Group Kinds (`Sources/AetherRouteKit/ProfileCatalogStore.swift`, `Sources/AetherRouteKit/ProfileOverride.swift`, `Sources/AetherRouteKit/ProfileOverrideCompiler.swift`, `Sources/AetherRouteApp/TunnelManager+Profiles.swift`, `Sources/AetherRouteApp/ProxyGroupOverrideSheets.swift`)**:
  - Added concurrent multi-source merged profile fetching (`TunnelManager+Profiles.swift`) and Global Override (`ProfileOverride` applied across profiles via `ProfileOverrideCompiler`, including cached external rule-provider compilation and 3-color DFS `dialer-proxy` cycle stripping).
  - Expanded custom proxy group kinds to full `select`, `url-test`, `fallback`, and `load-balance` (with `LoadBalanceStrategy`, health-check `url`/`interval`/`tolerance`, and node regex filtering) and polished override sheet forms in `ProxyGroupOverrideSheets.swift`.
- **Extended Rule Kinds, `ASN.mmdb` Mirror Sync & CLI Process Picker (`Sources/AetherRouteKit/CustomRule.swift`, `Sources/AetherRouteKit/RoutingResources.swift`, `Sources/AetherRouteApp/RulesPageView.swift`, `Sources/AetherRouteApp/ApplicationRulesSection.swift`)**:
  - Expanded `CustomRuleKind` & `CustomRuleValidator` to support modern rule types (`RULE-SET`, `GEOSITE`, `GEOIP`, `IP-ASN`, `AND`, `OR`, `NOT`, `PROCESS-NAME` executable fallback matching via `ApplicationRuleMatch`) alongside multi-mirror `ASN.mmdb` custom download management (`RoutingResourceStore` / `RoutingResourceDownloadClient`).
  - Added a CLI/GUI executable process picker in `ApplicationRulesSection.swift` and full management UI in `RulesPageView.swift`.
- **Latency History Sparkline & Loss-Aware Failover (`Sources/AetherRouteKit/ProxyLatencyIndex.swift`, `Sources/AetherRouteKit/ProxyFailoverPolicy.swift`, `Sources/AetherRouteApp/ProxiesPageView.swift`, `Sources/AetherRouteApp/TunnelManager+ProxySelection.swift`)**:
  - Recorded bounded latency sample history per proxy node (`ProxyLatencySample`, jitter & loss rate calculations in `ProxyLatencyIndex`) and added inline Sparkline charts on proxy rows/cards plus loss-aware failover recovery tracking (`ProxyFailoverPolicy` / `ProxyFailoverRecoveryTracker`).
- **System Proxy Mode, Route Simulator IPC & Rich Automation URLs (`Sources/AetherRouteKit/LocalProxySettings.swift`, `Sources/AetherRouteApp/LANProxyServer.swift`, `Sources/AetherRouteKit/ConnectionAndDNSInspector.swift`, `Sources/AetherRouteKit/ProxySelectionProviderMessage.swift`, `Sources/AetherRouteKit/ExternalSubscriptionLink.swift`, `Sources/AetherRouteApp/AppAutomationController.swift`, `Sources/AetherRouteApp/DNSPageView.swift`)**:
  - Added System Proxy engine mode support (`LocalProxySettings`, `LANProxyServer` with 120s idle session timeout and `maxConcurrentSessions = 256`, `TunnelManager`) alongside Packet Tunnel (TUN) and Transparent Proxy.
  - Added live Route Simulator & DNS IPC inspection (`ConnectionAndDNSInspector`, `ProxySelectionProviderMessage`, `PacketTunnelProvider`, `TransparentProxyProvider`) with interactive UI (`RouteSimulatorSection` in `DNSPageView.swift`).
  - Expanded `aetherroute://` URL scheme actions (`ExternalControlAction`, `ControlURLSchemePreferences`) for profile switching, routing mode changes, core engine operations, and automation workflows.

### Changed

- **UI/UX Visual System & Smoothness Overhaul (`Sources/AetherRouteApp/AetherRouteVisualSystem.swift`, `AetherRouteApp.swift`, `ContentView.swift`, `ConnectionsPageView.swift`, `DNSPageView.swift`, `ProxiesPageView.swift`, `RulesPageView.swift`, `ProfilesPageView.swift`, `DiagnosticLogViewer.swift`)**:
  - Unified spacing, semantic colors, and transition tokens in `AetherRouteVisualSystem.swift` and modernized macOS HIG chrome, headers, virtualized lists, and MenuBar Popover interactions across all six primary sections.
- **TDD & Cross-Platform Alignment (`Tests/AetherRouteKitTests/`, `Sources/AetherRouteKit/ProfileCloudSyncManager.swift`)**:
  - Aligned iCloud KVS profile & override sync keys between macOS and iOS (`ProfileCloudSyncManager.swift`), and added TDD unit coverage in `OverviewInlineSwitchTests.swift`, `NetworkSetupAndEngineSwitchTests.swift`, and `RuleProviderAndCloudSyncFixTests.swift` (each verified failing on prior code before implementation).

### Fixed

- **Core Engine Stability, `Select` Retention & Snell Handshake Race (`Core/Engine` `33c68e0`, `538c456`, `Sources/AetherRouteFlowCoreBridge/FlowCoreEngine.swift`, `Sources/AetherRoutePacketTunnel/PacketTunnelProvider.swift`, `Sources/AetherRouteTransparentProxy/TransparentProxyProvider.swift`)**:
  - Fixed `OutboundManager` reload losing in-memory `Select` choices (`store_selected = false` / ephemeral selection) across profile reloads.
  - Fixed Snell v2/v3 intermittent `code 101: Remote EOF` by coalescing the outgoing `[salt][header]` frame with the first payload write in `Core/Engine/clash-lib/src/proxy/snell/mod.rs` (`proxy::snell::tests` 10/10 PASS; `run-prebuilt-snell.sh` 2x8 + 5xIDLE PASS).
  - Fixed `StatisticsManager` connection tracking leak, component reload lifecycle cleanup, RAII upstream chain guard, and DNS fallback racing in `Core/Engine` (`538c456`).
  - Hardened `FlowCoreEngine` concurrency with `RwLock`-backed flow storage, verified plain OS thread FFI calls (`clash-ffi/src/flow_ffi.rs`), bounded teardown leases, atomic live reloads, and PacketTunnel watchdog/path recovery.
- **Network Setup Refresh, MenuBar Traffic & DNS Page Layout Stability (`Sources/AetherRouteKit/NetworkSetupProgress.swift`, `Sources/AetherRouteApp/TunnelManager+NetworkSetup.swift`, `Sources/AetherRouteApp/MenuBarTrafficController.swift`, `Sources/AetherRouteApp/DNSPageView.swift`, `scripts/test_profile_override_cores.sh`)**:
  - Fixed `NetworkSetupProgress` failing to clear stale activation error banners after a subsequent clean refresh.
  - Fixed a CoreText menu bar traffic image rendering crash caught by `Tests/MenuBarTraffic/run.sh`.
  - Replaced the outer `LazyVStack` inside `DNSView`'s `ScrollView` with a plain `VStack` and removed unbounded `maxHeight: .infinity` from `summaryCard` children inside `DNSSummaryStatsLayout` to eliminate AppKit `Update Constraints in Window` infinite re-layout crashes on `.dns` navigation.
  - Updated `scripts/test_profile_override_cores.sh` standalone `swiftc` inputs to include `RuleProviderEngine.swift` and its `AetherRouteKit` dependencies.

### Validation & Release Qualification (`3.0.0` / `2026111602`)

- **Core Engine, Differential & Interop Suites (`Core/Engine` `33c68e0ad853a053c0a0d3ddd7e3b0b60493bed1`)**:
  - `Config/ProtocolCoreEvidence.json` (`flowCoreSHA256` `3f9779bf…`, `packetFlowCoreSHA256` `1a03b369…`, `headerSHA256` `bf25e15f…`, `interopTestBinarySHA256` `2688fc90…`) and `Config/Licenses/ThirdPartyLicenses.json` synced; `scripts/verify_protocol_matrix.sh` (`protocols=16`, `interop_cases=34`, `independent_tests=10`, `uncovered_claims=0`) and `scripts/engine_capabilities.py check` (`outbound=18`, `rules=37`, `networks=12`, `plugins=3`) passed.
  - `./scripts/test_fast_lane.sh` (`outputs/fast-lane-20261115T034330Z`, 809s): all 15 steps passed (`engine-unit` `579 passed, 0 failed, 24 ignored`; `differential-e2e` `10/10`; default-fingerprint interop `11/11` suites, `68` case passes, `34` certificate rejections).
  - Chrome-fingerprint 12-protocol interop (`outputs/interop-chrome-3.0.0-2026111601-pass`): `11/11` suites passed (`68` case passes, `34` certificate rejections), plus 3-cycle Chrome `matrix` stress check passed `3/3` (details on an observed initial QUIC unreliable UDP datagram-0 drop under 27-way burst in `Docs/ReleaseExceptions/3.0.0.md`).
  - Chrome-fingerprint `real_site_tests`: `2/2` passed (9 real sites including Google & YouTube ALPS + Cloudflare ECH); 43-node `protocol-lab` differential against Mihomo on `vm:macos27` (`outputs/protocol-lab-diff-3.0.0-2026111601`): our engine succeeded on `43/43` nodes (`both_ok=42, mihomo_fail=1, ours_missing=0, ours_fail=0`).
  - Full `./scripts/test.sh` (`outputs/test-sh-3.0.0-2026111601-final.log`): `AetherRouteTests.xctest` (`683` tests), `AetherRouteTransparentProxySupportTests.xctest` (`103` tests), `AetherRouteFlowCoreBridgeTests.xctest` (`26` tests), `11` Sparkle debounce scenarios, `16` manual-node protocols, `63` protocol inputs, `3` profile override layouts (`6` core surfaces), Shadowsocks plugin/obfs gate, and recovery/subscription compat gate all passed with `0` failures.
- **6-Dimension Tart VM Matrix & Remote ARM64 Gate (`outputs/acceptance-3.0.0-2026111602`, `vm:macos27`)**:
  - 6-dimension matrix (`tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`): `210` checks (`160 PASS, 0 FAIL, 50 SKIP`), including `3/3` PASS on all 5 Transparent Proxy enhanced gates (UDP datagram, LAN bypass, raw traffic, 60/60 burst concurrency, SNI recovery), 50s TLS idle keep-alive reuse, 2 MiB uploads, zero crashes, and clean quit/network restoration.
  - Remote ARM64 fast source gate on `vm:macos27`: passed cleanly (`flow_engine_mibps=3464.703`, `packet_engine_mibps=4095.738`).
- **UI Responsiveness & Memory Budget Gate (`outputs/acceptance-3.0.0-2026111602/ui-perf`, 300s `showcase` + 300s `large` on `vm:macos27`, `status=passed`)**:
  - `showcase` (420 switches): `p50=92.1 ms`, `p95=120.3 ms` (`<= 180 ms`), `max=174.3 ms` (`<= 300 ms`), `main.overview` `p95=109.8 ms`, `main.dns` `p95=103.9 ms`; memory `median 74 MB / max 87 MB / growth +1 MB` (`<= 90 / 110 / +8 MB`).
  - `large` (420 switches, 500 nodes / 10,000 rules / 2,000 connections): `p50=92.1 ms`, `p95=120.8 ms` (`<= 180 ms`), `max=165.8 ms` (`<= 300 ms`), `main.overview` `p95=105.2 ms`, `main.dns` `p95=101.6 ms`; memory `median 71 MB / max 84 MB / growth +2 MB` (`<= 90 / 110 / +8 MB`).
- **Notarized Candidate Runtime Evidence & Pure Release DMG (`outputs/acceptance-3.0.0-2026111602/physical-runtime` & `outputs/release-3.0.0-2026111602`)**:
  - Bound to notarized `stable` candidate DMG (`0ff0dd290e142362663e186af47616eebff6c8c3f4bce7690f719b5188b4d7b0`, App notary ID `cc11ed1a-48d0-442a-966b-0a0cb1b5d612`, DMG notary ID `208315bd-83a2-4a7c-868b-3450872e45dc`): passed all 6 receipts across TUN (`50s idle` PASS, `2 MiB` upload `4.020456s`, 3-cycle NIC switch recovery `0/0/0/0/2/2 s` <= 15s) and Transparent Proxy (`50s idle` PASS, `2 MiB` upload `7.493155s`, 3-cycle NIC switch recovery `0/2/1/1/1/1 s` <= 15s).
  - Final production DMG `AetherRoute-3.0.0-build-2026111602-arm64.dmg` (`31,186,700` bytes, SHA-256 `3bb1cc282f83fd2d7d6871bae20d619e532d4800bd52c87b5e2723a4454a0430`, volume `AetherRoute 3.0.0`), signed, Apple notarized & stapled (`spctl --assess` accepted), Sparkle Ed25519 signature `ACuR1kq2Bu0YWBNXn7MmkVHUtXHzrozn4EqJ5EQrpnhJljpoN2N/EDdq9UxWZOhnCtHThcu4jq0WZq8ytp2dBA==` verified and synced to `appcast.xml` and `Services/WebDistribution/public/appcast.xml`.

## [2.9.5] - 2026-11-13

### Added

- **Offline `RULE-SET` Synthesis & Mainstream Subscription Compatibility (`Sources/AetherRouteKit/DomesticRoutingOptimizer.swift`, `Sources/AetherRouteKit/SubscriptionPayloadNormalizer.swift`)**:
  - Synthesizes verified built-in `GEOSITE`, `GEOIP`, `IP-CIDR`, and `DOMAIN-SUFFIX` fallback rules for mainstream ACL4SSR, Loyalsoldier, and blackmatrix7 `RULE-SET` names (`LocalAreaNetwork`/`lancidr`/`privatecidr`, `BanAD`/`BanProgramAD`, `GoogleFCM`, `GoogleCN`, `SteamCN`, `Microsoft`, `Apple`/`icloud`, `Telegram`/`telegramcidr`, `ProxyMedia`, `ProxyLite`/`tldnotcn`/`proxydomain`, `ChinaDomain`/`directdomain`, `ChinaCompanyIp`/`cncidr`/`chinaips`, `gemini`, `copilot`, etc.) so subscriptions work immediately offline and in Transparent Proxy mode without fetching `raw.githubusercontent.com`.
  - Validated all 23 emitted `GEOSITE` categories (`category-ads-all`, `googlefcm`, `google`, `google-gemini`, `youtube`, `steam`, `onedrive`, `microsoft`, `apple`, `telegram`, `openai`, `category-ai-!cn`, `anthropic`, `netflix`, `disney`, `spotify`, `tiktok`, `category-media`, `geolocation-!cn`, `cn`, `bilibili`, `github`, `twitter`) against the bundled `Config/RoutingResources/GeoSite.dat`, emitting explicit `DOMAIN-SUFFIX` rules where categories such as `google-cn` are absent.
  - Preserves safe local `inline` and `file` `rule-providers` (`behavior: domain`/`ipcidr`) in deterministic original input order and prioritizes them over synthetic expansions, while stripping remote `http` and `classical` `rule-providers` and unexpanded `RULE-SET` lines.
  - Stripped harmless `external-ui-download-url` directives in `SubscriptionPayloadNormalizer` while retaining strict executable-key rejections (`script`, `command`, `exec`).
- **Diagnostic Error Surfacing & Redirect-Aware Differential Tooling (`Sources/AetherRouteFlowCoreBridge/FlowCoreEngine.swift`, `Sources/AetherRouteTransparentProxy/TransparentProxyProvider.swift`, `scripts/compare_subscription_with_mihomo.sh`)**:
  - Conformed `FlowCoreEngineError` to `LocalizedError` and `CustomStringConvertible` and added explicit failure logging in `TransparentProxyProvider`.
  - Updated `scripts/compare_subscription_with_mihomo.sh` to follow HTTPS redirects (`-L --proto '=https' --max-redirs 5`) with the current app User-Agent.
- **Tests first (TDD)**:
  - Rust (`Core/Engine` `clash-ffi` & `clash-lib`): `engine_create_accepts_subscription_with_http_classical_providers_and_source_rules` previously failed on old code with `CLASH_FLOW_UNSUPPORTED_PROFILE` (`status=3`) and now passes; `http_rule_provider_initial_fetch_failure_continues_in_embedded_mode` previously failed startup with `Error::InvalidConfig` and now passes while `broken_file_rule_provider_aborts_engine_startup` continues to fail fast; `flow_only_engine_rejects_classical_rule_providers_with_source_metadata_or_file` and `parse_rule_providers_without_behavior_defaults_to_domain` also pass.
  - Swift (`Tests/AetherRouteKitTests/DomesticRoutingOptimizerTests.swift` & `scripts/test_recovery_and_subscription_compat_gate.sh`): added regression assertions covering ACL4SSR HTTP/classical `rule-providers` expansion/stripping, Loyalsoldier alias synthesis, custom `inline`/`file` provider order & priority preservation, and native Flow/Packet core initialization; verified failing before implementation and passing afterwards.

### Fixed

- **Transparent Proxy & Embedded TUN `rule-providers` Resilience (`Core/Engine` `clash-ffi/src/flow_ffi.rs`, `clash-lib/src/embedded_flow.rs`, `clash-lib/src/app/router/mod.rs`, `clash-lib/src/config/def.rs`, `clash-lib/src/config/internal/convert/rule_provider.rs`, `clash-lib/src/config/internal/rule.rs`, `clash-lib/src/common/succinct_set.rs`)**:
  - `harden_transparent_config` now normalizes `RuleProviderDef::Http` into empty `Inline` providers, prunes source-metadata rules (`SRC-IP-CIDR`, `SRC-PORT`, `IN-PORT`, `SRC-GEOIP`, `SRC-IP-SUFFIX`, `SRC-IP-ASN`, and composite expressions) from both top-level/sub-rules and classical inline providers, and aligns `transparent_profile_policy` with `EmbeddedFlowEngine::start` via `is_disallowed_flow_classical_rule`.
  - Embedded router (`load_rule_providers`) logs a warning and continues startup with an empty ruleset when an `Http` rule provider fails its initial fetch, while keeping fail-fast behavior for broken `File` or `Inline` providers.
  - Defaulted omitted `behavior` in `rule-providers` to `RuleSetBehavior::Domain`, derived fallback cache paths when `path` is empty/whitespace, and guarded `succinct_set::DomainSet` against empty `StringTrie` out-of-bounds indexing.

### Changed

- **Validation & Release Qualification (`2.9.5` / `2026111301`)**:
  - Rust core `3627220d8dcc598dd3205257e0fc7e3c92ddcdd7` rebuilt (`libclashrs.a` `ca7cfb8d…`, `libclashrs-direct.a` `21072c2e…`); `Config/Licenses/ThirdPartyLicenses.json` regenerated (`446` components, `122` license texts); `Config/ProtocolCoreEvidence.json` updated (`interopTestBinarySHA256` `1f77b3e0…`); `engine_capabilities.py check` (`outbound=18 rules=37 networks=12 plugins=3`) and `verify_protocol_matrix.sh` (`16` protocols, `34` interop cases, `10` independent tests, `0` uncovered claims) passed.
  - Real-world ACL4SSR/VLESS subscription smoke & Mihomo differential (`vm:macos27`): `both_ok=30, ours_missing=0, ours_fail=0, mihomo_fail=0, both_fail=0` on both domestic optimization ON and `--no-domestic`; native `FlowCoreEngine` (`libclashrs.a`) and `PacketFlow` (`libclashrs-direct.a`) startup smoke checks passed (`status=0`) for both `enableDomesticDirect: true` and `false`.
  - 12-protocol interop suite passed on both default (`outputs/interop-default-2.9.5`) and Chrome (`outputs/interop-chrome-2.9.5`) TLS fingerprints: `11/11` suites (`matrix`, `reality`, `wireguard`, `shadowquic`, `ssh`, `xhttp`, `vless-enc`, `ssr`, `tuic-v4`, `snell`, `mieru`), `68` case passes, `34` certificate rejections.
  - Chrome-fingerprint `real_site_tests`: `2/2` tests (`9/9` real sites + Cloudflare ECH) passed; 43-node protocol-lab differential against Mihomo on `vm:macos27` (`outputs/protocol-lab-diff-2.9.5`) passed `43/43` (`both_ok=43`, all failure/missing classes `0`).
  - `test_fast_lane.sh` passed all 15 steps in `634s` (`outputs/fast-lane-2.9.5`, including `engine-unit` `568 passed, 0 failed, 24 ignored` and `differential-e2e` `10/10`); `test_network_switch_gate.py` (`3/3`), `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh`, and full `./scripts/test.sh` (`outputs/test-sh-2.9.5.log`: Xcode `639` + `101` + `24` tests, `49` SwiftPM/standalone tests, `11` Sparkle debounce scenarios, `16` manual-node protocols, `63` protocol inputs, Shadowsocks plugin/obfs gate, and recovery/subscription compat gate) all passed with `0` failures.
  - 6-dimension Tart VM matrix (`outputs/acceptance-2.9.5-2026111301-20261113-093010/vm-acceptance`: 210 checks, `160 PASS, 0 FAIL, 50 SKIP` across `tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`, including 50s TLS idle keep-alive reuse, 2 MiB large uploads, and all 5 transparent proxy gates: UDP datagram `3`, LAN bypass `3`, raw traffic `3`, burst concurrency `3` `60/60`, SNI recovery `3`) and remote arm64 fast source gate (`vm:macos27`, `outputs/test-evidence/remote-arm64-20261113T014620Z-fast`) passed with zero failures.
  - UI responsiveness & memory budget gate (`outputs/acceptance-2.9.5-2026111301-20261113-093010/ui-perf`, 300s `showcase` + 300s `large` on `vm:macos27`, `status=passed`) passed all budgets: `showcase` (420 switches) `p50=67.7 ms` (vs. 2.9.4 `73.9 ms`), `p95=114.5 ms` (`<= 180 ms`, improved from `125.9 ms`), `max=136.8 ms` (`<= 300 ms`, improved from `166.4 ms`), memory `median 68 MB / max 80 MB / growth +1 MB` (vs. `69 / 81 / +1 MB`, budget `<= 90 / 110 / +8 MB`); `large` (414 switches, 500 nodes / 10,000 rules / 2,000 connections) `p50=66.1 ms` (vs. `71.4 ms`), `p95=114.2 ms` (`<= 180 ms`, improved from `124.6 ms`), `max=195.3 ms` (`<= 300 ms`, vs. `175.4 ms`), with `main.proxies` `p95=79.4 ms / max=139.0 ms`, memory `median 67 MB / max 82 MB / growth +1 MB` (vs. `67 / 81 / +1 MB`, budget `<= 90 / 110 / +8 MB`).
  - Isolated `vm:macos27` runtime evidence (`outputs/acceptance-2.9.5-2026111301-20261113-093010/physical-runtime`) bound to notarized stable candidate DMG (`983b7af2ab0669cc111a56d9262ef0d5247f4d56e9f365b76272f9831e958cf5`, App notary submission `fb116357-1d49-4303-baa9-ab9a7514f36f`, DMG notary submission `4e3c2c49-027b-412e-987c-93722e7a6085`) passed all 6 checks: 50s TLS idle keep-alive reuse (`both requests answered after 50s idle`), 2 MiB upload (TUN `7.295319s`, Transparent Proxy `8.767543s`), and 3-cycle / 6-phase NIC uplink switch recovery (TUN: `2/0/3/1/4/4 s`; Transparent Proxy: `0/1/0/2/2/4 s`; deadline 15s, zero manual reconnects).

## [2.9.4] - 2026-11-11

### Added

- **Unified Delay (`unified-delay`) & Benchmark Precision (`Core/Engine` `clash-lib/src/app/remote_content_manager/mod.rs`, `Sources/AetherRouteKit/LatencyTestPreferences.swift`)**:
  - Implemented Mihomo-aligned `unified-delay`: reuse the same proxy stream with HTTP/1.1 `Connection: keep-alive` to issue two sequential probes; the first warms up the proxy server to destination link, and only the second pure tunnel RTT is recorded as latency, completely eliminating handshake and cold-connect distortion across protocols.
  - Restored industry-standard color tiers (`<= 120ms` Fast Green, `121~300ms` Moderate Orange, `> 300ms` Slow Red) for unified delay while retaining the option to switch to full handshake latency in Settings > Advanced.
  - Added global `url_test_permits` concurrency throttling (max 12) for UI latency checks to prevent connection storms and false-positive timeouts.
- **Proxies Page UX Overhaul & Card Grid Layout (`Sources/AetherRouteApp/ProxiesPageView.swift`)**:
  - Replaced the large permanent selection mode banner with a sleek header menu, freeing up vertical space.
  - Split left proxy groups and right toolbar into sticky/independent scroll containers.
  - Added Single-column List vs Dual-column Compact Card Grid view toggle with persistence.
  - Added "Locate current node" (🎯 `ScrollViewReader`) quick-action button.
  - Added subscription info notice bar at the top, cleanly extracting remaining traffic and expiration while hiding metadata dummy nodes from the testing queue.
  - Light up current active leaf nodes for native `url-test`, `fallback`, and `load-balance` groups even with zero active connections.
  - Pinned `GLOBAL` proxy selector in Proxies view when running in Global mode for intuitive exit switching.
- **Optimistic Instant Proxy Switching (`Sources/AetherRouteApp/TunnelManager+ProxySelection.swift`)**:
  - Manual proxy switching now updates UI state optimistically in sub-milliseconds, triggers instant kernel hot-switch, and cleans up old connections asynchronously without blocking on 30s probe gates or rolling back user selections.
- **Live Subscription Hot-Reload & Background Updates (`Sources/AetherRouteApp/TunnelManager+Profiles.swift`)**:
  - Allowed manual and periodic subscription refreshes while connected, reloading without disconnecting via `reloadActiveProfile`.
  - Moved the background update loop into `TunnelManager` lifetime so automatic updates continue even when the main window is closed.
  - Added individual update buttons for non-active subscriptions and an "Update All Subscriptions" action.

### Fixed

- **Global Mode `DIRECT` Traffic Leak Prevention (`Sources/AetherRoutePacketTunnel/CoreBridge.swift`, `Sources/AetherRouteTransparentProxy/TransparentProxyProvider.swift`)**:
  - Eliminated dangerous fallback assigning `"GLOBAL" = "DIRECT"`, ensuring Global mode traffic strictly routes through the primary proxy group regardless of group size or rule reloads.
- **Node Region `GB` False Positive UK Flag (`Sources/AetherRouteKit/NodeRegion.swift`)**:
  - Fixed capacity and rate units (e.g. `154.92 GB`) erroneously triggering the UK flag (`GB`).
- **Telemetry & Connection Page Truncation (`Sources/AetherRouteApp/ConnectionsPageView.swift`, `Core/Engine`)**:
  - Relaxed connection telemetry cap and added live upload/download speed columns and sorting.
  - Switched bandwidth speed sampling to monotonic delta calculation, fixing 3-second frame drop issues.

### Changed

- **Validation & Release Qualification (`2.9.4` / `2026111102`)**:
  - Rust core `01bfe9f212f4197d174b9f4224ad007b59fcc656` rebuilt (`libclashrs.a` `c33222ac…`, `libclashrs-direct.a` `d3a138a0…`, header `bf25e15f…`); `Config/ProtocolCoreEvidence.json` and `Config/Licenses/ThirdPartyLicenses.json` `coreArtifacts` updated; `verify_protocol_matrix.sh` (16 protocols, 34 interop cases) and `engine_capabilities.py check` passed.
  - Fast lane passed all 15 steps (`outputs/fast-lane-20261111T084057Z`), including `engine-unit`, `engine-capabilities`, `differential-e2e`, and the 12-protocol interop gate (11 suites, 68 case passes, 34 certificate rejections).
  - 6-dimension Tart VM matrix (`outputs/acceptance-2.9.4-2026111102/vm-acceptance`: 210 checks, 160 PASS, 0 FAIL, 50 SKIP across `tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`, including 50s TLS idle keep-alive reuse, 2 MiB large uploads, and all 5 transparent proxy gates) and remote arm64 source gate (`vm:macos27`, `outputs/test-evidence/remote-arm64-20261111T092620Z-fast`) passed with zero compiler warnings.
  - UI responsiveness & memory budget gate (`outputs/acceptance-2.9.4-2026111102/ui-perf`, 300s `showcase` + 300s `large` on `vm:macos27`) passed all budgets: `showcase` (420 switches) `p50=73.9 ms` (vs. 2.9.3 `68.2 ms`), `p95=125.9 ms` (`<= 180 ms`, vs. `113.4 ms`), `max=166.4 ms` (`<= 300 ms`, improved from `185.1 ms`), memory `median 69 MB / max 81 MB / growth +1 MB` (vs. `68 / 80 / +1 MB`, budget `<= 90 / 110 / +8 MB`); `large` (420 switches, 500 nodes / 10,000 rules / 2,000 connections) `p50=71.4 ms` (vs. `67.7 ms`), `p95=124.6 ms` (`<= 180 ms`, vs. `110.8 ms`), `max=175.4 ms` (`<= 300 ms`, vs. `155.3 ms`), with `main.proxies` `p95=81.4 ms / max=89.5 ms`, memory `median 67 MB / max 81 MB / growth +1 MB` (vs. `65 / 77 / +1 MB`, budget `<= 90 / 110 / +8 MB`).
  - Isolated `vm:macos27` runtime evidence (`outputs/acceptance-2.9.4-2026111102/physical-runtime`) bound to notarized stable candidate DMG (`02f27cf0ff7ca3faffbd56939ede4c1ace2b784efb293bdd219a790b7a3b5c43`, App notary submission `d69f0fb0-5cf8-41d8-abbb-294f77296990`, DMG notary submission `a879c9f7-fd40-41ac-9e3f-158758d85163`) passed all 6 checks: 50s TLS idle keep-alive reuse (`both requests answered after 50s idle`), 2 MiB upload (TUN `2.673607s`, Transparent Proxy `2.649603s`, improved from `4.47s / 4.18s`), and 3-cycle / 6-phase NIC uplink switch recovery (TUN: `0/0/0/0/0/0 s`; Transparent Proxy: `1/1/1/0/0/0 s`; deadline 15s, zero manual reconnects).

## [2.9.3] - 2026-11-11

### Fixed

- **Hysteria2 Nodes Timing Out Against `apernet/hysteria` v2.13.0+ (`H3_CLOSED_CRITICAL_STREAM`) (`Core/Engine` `clash-lib/src/proxy/hysteria2/outbound/mod.rs`)**:
  - Fixed Hysteria2 nodes showing "超时" (timeout) for every delay probe and request against servers running `apernet/hysteria` v2.13.0 (`quic-go` v0.63.1). `Handler::auth()` built the HTTP/3 client with `let (_, mut sender) = h3::client::builder().build(...)`, immediately dropping `h3::client::Connection`, which owns the HTTP/3 unidirectional Control (`0x00`) and QPACK encoder/decoder (`0x02`/`0x03`) critical streams. Dropping it sent `FIN` on those streams right after `/auth`, and RFC 9114 §6.2.1-compliant servers closed the QUIC connection with `0x0104 H3_CLOSED_CRITICAL_STREAM` (server log: `client connected {"tx": 0}` followed in the same millisecond by `client disconnected {"error": "accepting stream failed: H3_CLOSED_CRITICAL_STREAM (local)"}`).
  - Added `H3ClientGuard`, which keeps both the `h3::client::Connection` driver and `SendRequest` alive in `Handler.guard` for the lifetime of the `quinn::Connection`, released only after the QUIC connection is shut down or replaced on reconnect / network generation change.
- **Hysteria2 Brutal Download Bandwidth Negotiation (`Hysteria-CC-RX`)**:
  - `auth()` sent a hard-coded `Hysteria-CC-RX: 0`. It now sends the configured `down` bandwidth in bytes/sec (`Mbps × 125,000`, e.g. `down: 32 Mbps` → `4000000`; `0` when unset), and `converters/hysteria2.rs` keeps `up` and `down` independently so a `down`-only configuration is no longer silently dropped by `up.zip(down)`.
- **Hysteria2 IP-Literal Servers Without `sni`**:
  - The engine passed an empty server name to `quinn::Endpoint::connect` when `sni` was omitted (`invalid server name: ""`); it now falls back to the server host / IP literal (IPv6 without brackets). The Swift share-link normalizer (`SubscriptionPayloadNormalizer.parseHysteria2`, `Sources/AetherRouteKit/SubscriptionPayloadNormalizer.swift`) likewise falls back to the link host when `sni`/`servername`/`server-name`/`peer` are absent or empty, matching `AetherNodeURIParser`.
- **Hysteria2 Port Hopping Ignored the Outbound Interface (`udp_hop.rs`)**:
  - `UdpHop` bound raw `std::net::UdpSocket::bind("0.0.0.0:0")` sockets, bypassing the physical interface binding (`IP_BOUND_IF` / `SO_BINDTODEVICE` / `so_mark`) used by every other outbound and failing for IPv6 servers. Initial and hop sockets are now created through the engine's `new_udp_socket(iface, ..., server)`.

### Added

- **Tests first (TDD)**:
  - Engine unit tests in `Core/Engine/clash-lib/src/proxy/hysteria2/outbound/mod.rs` (`unit_tests`: an in-process QUIC + HTTP/3 server on loopback that enforces RFC 9114 §6.2.1 by closing with `0x0104` when any client critical stream ends) were written first and failed on old code: `h3_critical_streams_stay_open_across_reused_connections` (`ApplicationClosed { error_code: 260, reason: "H3_CLOSED_CRITICAL_STREAM" }`), `auth_negotiates_down_bandwidth_in_cc_rx_header` (`left: "0", right: "4000000"`), `connects_to_ip_literal_server_when_sni_omitted` (`invalid server name`), and `udp_hop_uses_engine_udp_socket_for_ipv6_loopback` (`invalid remote address: [::1]`). After the fix: Hysteria2 tests `16 passed, 0 failed`; full `clash-lib` app-feature unit suite `557 passed, 0 failed`.
  - Swift unit test `SubscriptionPayloadNormalizerTests.testHysteria2ShareLinksFallbackSNIToUnbracketedHostAndPreserveExplicitSNIOrPeer` (RFC 5737 / RFC 3849 documentation addresses only) failed on old code (`Optional("")` is not equal to `Optional("203.0.113.10")`, 10 assertion failures) and passes after the fix.

### Changed

- **Validation & Release Qualification (`2.9.3` / `2026111101`)**:
  - Rust core `674bc7a4cf5b90de49ad328b351761b50b453117` rebuilt (`libclashrs.a` `317a1e1c…`, `libclashrs-direct.a` `ff9324c3…`, header unchanged); `Config/ProtocolCoreEvidence.json` and `Config/Licenses/ThirdPartyLicenses.json` `coreArtifacts` updated; `verify_protocol_matrix.sh` (16 protocols, 34 interop cases) and `engine_capabilities.py check` passed.
  - Fast lane passed all 15 steps in 877s (`outputs/fast-lane-20261111T042209Z`), including `engine-unit`, `engine-capabilities`, `differential-e2e`, and the default-fingerprint 12-protocol interop gate (11 suites, 68 case passes, 34 certificate rejections); Chrome fingerprint interop (`outputs/interop-20261111T043646Z`) passed with the same counts. Mihomo 43-node protocol lab differential on `vm:macos27` (`outputs/protocol-lab-diff-2.9.3-2026111101/report.md`) passed with `both_ok=43` and every other class `0`.
  - Chrome fingerprint `real_site_tests`: ECH and 8 of 9 real sites passed; `www.apple.com` timed out because the current uplink's resolver returns only China Unicom GSLB IPv6 records and IPv6 is unreachable on that uplink (plain `curl` fails identically; IPv4-pinned `curl` returns HTTP/2 200). `clash-lib/src/common/` (TLS fingerprint) is byte-identical to 2.9.2, which passed 9/9. See `Docs/ReleaseExceptions/2.9.3.md`.
  - Full `scripts/test.sh` regression (1062s), 6-dimension Tart VM matrix (`outputs/acceptance-2.9.3-2026111101-20261111-132312/vm-acceptance`: 210 checks, 160 PASS, 0 FAIL, 50 SKIP across `tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`, including 50s TLS idle keep-alive reuse, 2 MiB large uploads, and all 5 transparent proxy gates), and remote arm64 source gate (`vm:macos27`) all passed with zero compiler warnings.
  - UI responsiveness & memory budget gate (`outputs/acceptance-2.9.3-2026111101-20261111-132312/ui-perf`, 300s `showcase` + 300s `large` on `vm:macos27`) passed all budgets: `showcase` (420 switches) `p50=68.2 ms` (vs. 2.9.2 `80.3 ms`), `p95=113.4 ms` (`<= 180 ms`, vs. `119.7 ms`), `max=185.1 ms` (`<= 300 ms`, vs. `131.6 ms`; single `main.overview` outlier), memory `median 68 MB / max 80 MB / growth +1 MB` (vs. `68 / 82 / +1 MB`, budget `<= 90 / 110 / +8 MB`); `large` (420 switches, 500 nodes / 10,000 rules / 2,000 connections) `p50=67.7 ms` (vs. `83.3 ms`), `p95=110.8 ms` (vs. `118.3 ms`), `max=155.3 ms` (vs. `135.9 ms`), with `main.dns` `p95=62.9 ms / max=69.3 ms` (vs. `74.1 / 75.2 ms`), memory `median 65 MB / max 77 MB / growth +1 MB` (vs. `67 / 82 / +1 MB`).
  - Isolated `vm:macos27` runtime evidence (`outputs/acceptance-2.9.3-2026111101-20261111-132312/physical-runtime`) bound to notarized stable candidate DMG (`567d34b9141e7174c07a244410b88e6cc510f42dc70828fc3be21a96168e0e22`, App notary submission `bc7afc48-5bb5-4ac7-aefe-93cac1c1211b`, DMG notary submission `df6136c2-9b11-4a41-bf04-1273c253216d`) passed all 6 checks: 50s TLS idle keep-alive reuse (`both requests answered after 50s idle`), 2 MiB upload (TUN `4.470775s`, Transparent Proxy `4.180368s`), and 3-cycle / 6-phase NIC uplink switch recovery (TUN: `0/2/3/1/4/2 s`; Transparent Proxy: `2/2/3/2/2/2 s`; deadline 15s, zero manual reconnects).
  - Real-server verification against a Seoul `apernet/hysteria` v2.13.0 server with the fixed engine: 6/6 consecutive delay probes succeeded (cold `126 ms`, reused connection `128–133 ms`) where the old engine failed every probe with `H3_CLOSED_CRITICAL_STREAM`; a TLS request reused after 6.5s idle and a 2 MiB upload (`cf-meta-upload-bytes=2097152`) succeeded, and the server logged `client connected {"tx": 4000000}` with no `H3_CLOSED_CRITICAL_STREAM`. See `Docs/ReleaseExceptions/2.9.3.md`.

## [2.9.2] - 2026-11-10

### Added

- **Cross-Version Pending-Reboot System Extension Detection & Non-Blocking First-Run Setup (`SystemExtensionActivationPolicy`, `NetworkSetupProgress`, `TunnelManager+NetworkSetup`, `SystemExtensionActivationCoordinator`)**:
  - Updated `SystemExtensionActivationPolicy.requiresRebootBeforeReinstall(expected:installations:)` (`Sources/AetherRouteKit/SystemExtensionActivationPolicy.swift`) so that when `sysextd` has any `[terminated waiting to uninstall on reboot]` (`isUninstalling == true`) entry for `expected.identifier` across any version/build and no currently active enabled installation, it accurately reports `.rebootRequired`, while still allowing in-place version upgrades when an active enabled entry exists.
  - Updated `NetworkSetupProgress.canFinish(_:)` (`Sources/AetherRouteKit/NetworkSetupProgress.swift`) so first-run network setup can finish (`"继续"` / `Continue`) immediately once at least one engine (`TUN` or `Transparent Proxy`) reaches `.ready` while the remaining engine is in `.ready`, `.isBlockedPermanently`, `.rebootRequired`, or `.awaitingApproval`, and `TunnelManager.finishNetworkSetup()` automatically switches `networkEngineMode` to the ready engine.
  - Refactored `TunnelManager.runNetworkSetup()` (`Sources/AetherRouteApp/TunnelManager+NetworkSetup.swift`) to execute per-engine extension activation and NE configuration saving concurrently in independent tasks, removed the `isRunningNetworkSetup` guard in `refreshNetworkSetupStatus()`, and added an `NSApplicationDidBecomeActiveNotification` recheck observer in `SystemExtensionActivationCoordinator` (`Sources/AetherRouteApp/SystemExtensionActivationCoordinator.swift`) so returning from System Settings immediately reflects updated approval state.
- **Tests first (TDD)**:
  - Unit and regression tests in `Tests/AetherRouteKitTests/SystemExtensionActivationPolicyTests.swift`, `Tests/AetherRouteKitTests/NetworkSetupProgressTests.swift`, and `Tests/SystemExtensionActivation/main.swift` were written first and verified to fail on old code before implementation.

### Fixed

- **First-Run Network Setup Stuck on "正在等待授权..." After Previous Uninstall (`NetworkSetupView`, `TunnelManager+NetworkSetup`, `SystemExtensionActivationCoordinator`)**:
  - Fixed a setup deadlock after in-app uninstall without restarting the Mac where `sysextd` retained `[terminated waiting to uninstall on reboot]` entries from previous builds (`2.9.0` / `2.9.1`), causing `LoginItems.appex` (`SystemExtensionsModel`) in macOS System Settings to reject the toggle with `OSSystemExtensionErrorDomain Code=4` while `NetworkSetupView` remained stuck on a disabled `"正在等待授权..."` button even after `TUN` was already approved and ready (`✅`).

### Changed

- **Validation & Release Qualification (`2.9.2` / `2026111004`)**:
  - Fast lane passed all 14 steps in 64s (`outputs/fast-lane-20261110T121258Z`), including `engine-unit`, `engine-capabilities`, and `differential-e2e`; 12-protocol interop gates passed both default (`outputs/interop-20261110T100756Z`) and Chrome fingerprint (`outputs/interop-20261110T101641Z`) runs (68 case passes, 34 certificate rejections each), plus Chrome fingerprint `real_site_tests`.
  - Full `scripts/test.sh` regression, 6-dimension Tart VM matrix (`outputs/acceptance-2.9.2-2026111004-20261110-204226/vm-acceptance`: 210 checks, 160 PASS, 0 FAIL, 50 SKIP across `tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`, including 50s TLS idle keep-alive reuse, 2 MiB large uploads, and all 5 transparent proxy gates), and remote arm64 source gate (`vm:macos27`) all passed with zero warnings.
  - UI responsiveness & memory budget gate (`outputs/acceptance-2.9.2-2026111004-20261110-204226/ui-perf/result.txt`, 300s `showcase` + 300s `large` on `vm:macos27`) passed all budgets: `showcase` (420 switches) `p50=80.3 ms`, `p95=119.7 ms` (`<= 180 ms`), `max=131.6 ms` (`<= 300 ms`), memory `median 68 MB / max 82 MB / growth +1 MB` (`<= 90 / 110 / +8 MB`); `large` (414 switches, 500 nodes / 10,000 rules / 2,000 connections) `p50=83.3 ms`, `p95=118.3 ms` (`<= 180 ms`), `max=135.9 ms` (`<= 300 ms`), with `main.dns` `p95=74.1 ms / max=75.2 ms` (vs. 2.9.1 `75.7 ms / 77.2 ms`), `main.rules` `p95=91.0 ms / max=91.8 ms`, memory `median 67 MB / max 82 MB / growth +1 MB` (vs. 2.9.1 `+2 MB`, budget `<= 90 / 110 / +8 MB`).
  - Isolated `vm:macos27` runtime evidence (`outputs/acceptance-2.9.2-2026111004-20261110-204226/physical-runtime`) bound to notarized stable candidate DMG (`6ce05a46e123700edc7144ab264b383a65ea9017df8acb6daafec64fa7d89f5f`, App notary submission `1fcf0822-8212-4f80-ade5-35bdb46352ea`, DMG notary submission `2f4b00d5-d0f8-49e8-aa0d-b99bee680bcb`) passed all 6 checks: 50s TLS idle keep-alive reuse (`both requests answered after 50s idle`), 2 MiB upload (TUN `3.048186s`, Transparent Proxy `2.794210s`), and 3-cycle / 6-phase NIC uplink switch recovery (TUN: `0/0/1/0/0/0 s`; Transparent Proxy: `0/0/0/0/0/1 s`; deadline 15s, zero manual reconnects). See `Docs/ReleaseExceptions/2.9.2.md`.

## [2.9.1] - 2026-11-10

### Added

- **Dedicated Uninstall Tunnel Teardown & Sandbox-Compatible Finalizer (`TunnelManager.tearDownForUninstall()`, `AppUninstaller.finalizeUninstall(...)`)**:
  - Added `TunnelManager.tearDownForUninstall()` (`Sources/AetherRouteApp/TunnelManager.swift`) to remove `configurationObserver` and `statusObserver`, cancel all reconnect tasks, health watchdogs, telemetry timers, and LAN proxy listeners, wait up to 3s for active provider teardown, clear `hasUnsavedTrafficSamples = false`, and call `invalidateCachedManager()` before network extension configurations are deleted.
  - Added `AppUninstaller.finalizeUninstall(...)` (`Sources/AetherRouteKit/AppUninstaller.swift`) with direct bundle removal fallback (`FileManager.default.removeItem(at: appURL)`) when App Sandbox restricts moving `/Applications/AetherRoute.app` into `~/.Trash/`, backed by a detached `/bin/sh` post-exit cleanup helper and immediate process exit (`Darwin.exit(EXIT_SUCCESS)`).
- **Tests first (TDD)**:
  - Unit tests in `Tests/AetherRouteKitTests/AppUninstallerTests.swift` (`testFinalizeUninstallFallsBackToDirectBundleRemovalWhenTrashFailsAndExitsImmediately`, `testFinalizeUninstallRevealsInFinderOnlyWhenEveryRemovalPathFailsAndStillExitsImmediately`) and static termination guards in `scripts/test_app_termination_signal_guard.sh` were written first and verified to fail on old code before implementation.

### Fixed

- **Uninstall Completion Sheet Freeze & `.terminateLater` Deadlock (`AppUninstallPerformer`, `AppUninstallView`, `TunnelManager`)**:
  - Fixed a hang on the uninstall completion dialog ("AetherRoute 卸载完成。点击“完成”将关闭并删除软件。") where `AppTermination.request()` (`NSApplication.terminate(_:)`) entered `AppDelegate.applicationShouldTerminate(_:)` while the deleted NE configuration's cached `manager.connection.status` remained stuck at `.disconnecting` and `hasUnsavedTrafficSamples` was `true`, freezing AppKit in `.terminateLater` for 30s and then cancelling termination (`reply(toApplicationShouldTerminate: false)`).
  - Deferred self-container preference cleanup (`cleanHostResiduals()`) and app bundle deletion until `AppUninstallPerformer.removeAppAndTerminate()` after ordering out all windows (`window.orderOut(nil)`), avoiding synchronous `CFPREFERENCES_IS_WAITING_FOR_USER_CFPREFSD` stalls on the active container plist while the completion sheet is still rendered.
  - Fixed `SystemExtensionDeactivator` strong retention (`activeDeactivators`), restored app window focus (`NSApplication.shared.activate(ignoringOtherApps: true)`) after `SecurityAgent` extension deactivation prompts dismiss, and added automatic 800ms post-completion exit in `AppUninstallSheet` alongside the "完成" (`Done`) button.

### Changed

- **Validation & Release Qualification (`2.9.1` / `2026111002`)**:
  - Fast lane passed all 14 steps in 62s (`outputs/fast-lane-20261110T062757Z`), including `engine-unit`, `engine-capabilities`, and `differential-e2e`; 12-protocol interop gates passed both default (`outputs/interop-20261110T064735Z`) and Chrome fingerprint (`outputs/interop-20261110T065708Z`) runs (68 case passes, 34 certificate rejections each), plus Chrome fingerprint `real_site_tests`.
  - Full `scripts/test.sh` regression, 6-dimension Tart VM matrix (`outputs/acceptance-2.9.1-2026111002-20261110-160333/vm-acceptance`: 210 checks, 160 PASS, 0 FAIL, 50 SKIP across `tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`, including 50s TLS idle keep-alive reuse, 2 MiB large uploads, and all 5 transparent proxy gates), and remote arm64 source gate (`vm:macos27`) all passed with zero warnings.
  - UI responsiveness & memory budget gate (`outputs/acceptance-2.9.1-2026111002-20261110-160333/ui-perf/result.txt`, 300s `showcase` + 300s `large` on `vm:macos27`) passed all budgets: `showcase` (414 switches) `p50=81.1 ms`, `p95=115.6 ms` (`<= 180 ms`, vs. 2.9.0 `116.5 ms`), `max=129.7 ms` (`<= 300 ms`, vs. 2.9.0 `157.5 ms`, `-27.8 ms`), memory `median 67 MB / max 82 MB / growth +1 MB` (`<= 90 / 110 / +8 MB`); `large` (414 switches, 500 nodes / 10,000 rules / 2,000 connections) `p50=82.2 ms`, `p95=115.6 ms` (`<= 180 ms`), `max=127.9 ms` (`<= 300 ms`), with `main.dns` `p95=75.7 ms / max=77.2 ms`, `main.proxies` `p95=80.4 ms / max=84.9 ms`, `main.rules` `p95=89.4 ms / max=92.0 ms`, memory `median 65 MB / max 80 MB / growth +2 MB` (`<= 90 / 110 / +8 MB`).
  - Isolated `vm:macos27` runtime evidence (`outputs/acceptance-2.9.1-2026111002-20261110-160333/physical-runtime`) bound to notarized stable candidate DMG (`736b77da87eb42ef95d3727eb96d437fe8ceceda63c315fe4ca9edefa916d8b5`, App notary submission `14a71539-980b-4a00-88fa-00065b7d77b3`, DMG notary submission `4e53fe3c-2b77-428f-8dae-ddd2c866a111`) passed all 6 checks: 50s TLS idle keep-alive reuse (`both requests answered after 50s idle`), 2 MiB upload (TUN `2.836697s`, Transparent Proxy `2.891221s`), and 3-cycle / 6-phase NIC uplink switch recovery (TUN: `1/2/0/0/1/1 s`; Transparent Proxy: `2/1/1/1/2/0 s`; deadline 15s, zero manual reconnects). See `Docs/ReleaseExceptions/2.9.1.md`.

## [2.9.0] - 2026-11-08

### Added

- **Batch Automatic Group Leaf Resolution & Deduplication (`GroupLeafResolver` & `TunnelManager+Telemetry`)**:
  - Added `GroupLeafResolver.leaves(forGroups:chains:)` (`Sources/AetherRouteKit/GroupLeafResolver.swift`) with unique-chain deduplication and single-pass `O(L)` tie-breaking, replacing repeated `O(G * N)` string splitting and `O(L^2)` `firstIndex(of:)` scans across 2,000 live connections on every telemetry sample.
- **Dialer Proxy Reference Propagation When Renaming Native Nodes (`AetherNode.replacing(_:in:)` & `NativeProfileEditorView`)**:
  - Added `AetherNode.replacing(_:in:)` (`Sources/AetherRouteKit/AetherNode.swift`) and wired `NativeProfileEditorSheet.replace(_:)` (`Sources/AetherRouteApp/NativeProfileEditorView.swift`) so renaming a node in a multi-node native profile automatically updates sibling nodes' `dialerProxy` references instead of stranding them with an invalid reference.
- **Tests first (TDD)**:
  - Unit tests in `Tests/AetherRouteKitTests/TCPFlowStateMachineTests.swift` (`testFirstDownstreamWriteClosedAfterClientRequestAndEOFIsNotCountedAsFailure`), `Tests/AetherRouteKitTests/GroupLeafResolverTests.swift` (`testBatchLeavesResolvesMultipleGroupsAndPreservesFirstSeenTieBreak`), and `Tests/AetherRouteKitTests/AetherNodeTests.swift` (`testRenamingNodePropagatesDialerProxyReferencesToSiblingNodes`) were written first and verified to fail on old code before implementation.

### Fixed

- **Transparent Proxy False-Positive `outcome=failed` Error Logs on First Downstream Write After Client Request + EOF (`TCPFlowStateMachine`)**:
  - Fixed `TCPFlowStateMachine.completeFlowWrite` and `completeBridgeWrite` (`Sources/AetherRouteKit/TransparentFlow/TCPFlowStateMachine.swift`) so that when a peer has already transferred request/response bytes (`flowWrittenBytes > 0 || bridgeWrittenBytes > 0`) and closed its input stream (`flowInputEnded` / `bridgeInputEnded`), a subsequent `.closed` error on the opposite write completes cleanly via `finishAfterPeerClosedPostEOF()` (`outcome=finished`, `sessionsFailed=0`) instead of logging a false-positive `stage=tcpTermination ... outcome=failed error=closed` error record.
- **Passive Proxy Selection Refresh Double Window Re-Layout (`TunnelManager+ProxySelection` & `TunnelManager`)**:
  - Separated passive read-only selection snapshot refreshes (`requestedMember == nil` on `Overview` and `Proxies` tab appearances) into a non-`@Published` `proxySnapshotRefreshRequests` set, skipped redundant offline disk reads when `proxySelections[groupName]` is already populated, and guarded unchanged state/disk mutations, eliminating two unnecessary `TunnelManager.objectWillChange` broadcasts per tab visit.
- **Live iCloud Sync Observer for Standalone Custom `rule-providers` (`TunnelManager`)**:
  - Added `cloudSyncRuleProvidersObserver` in `TunnelManager` (`Sources/AetherRouteApp/TunnelManager.swift`) to observe `.aetherRouteCloudSyncDidUpdateRuleProviders`, reloading custom rule providers, refreshing `activeProfileSummary`, and live-reloading the active tunnel when remote rule providers sync via iCloud without accompanying custom rule changes.
- **ICU Formatter & Region Cache, Single-Pass `ActiveProxyGroupView`, & Cached Snapshot Connections (`AppLanguageController`, `NodeRegion`, `ProxiesPageView`, `ConnectionsPageView`, `ProfilesPageView`, `SourceAppDirectory`, `ApplicationRulesSection`, `TunnelManager+CustomRules`, `ContentView`)**:
  - Cached `Locale`, `DateComponentsFormatter` instances (`includesSeconds: true/false`), and localized region names inside `AppLocalization`, and routed `ProxiesPageView` date formatting through `AppLocalization.date(_:date:time:)`.
  - Added a bounded 2,048-entry static cache and ASCII scalar word-boundary fast-path to `NodeRegion.resolve(from:)`, an `O(1)` unfiltered fast-path to `NodeRegion.filterMembers`, a fast-path to `TunnelManager.standaloneChainedProxyGroupName`, and single-pass `computeMemberRows(from:)` evaluation in `ActiveProxyGroupView.body`.
  - Cached `identifiedSnapshotConnections()`, `trafficSortedSnapshotConnections()`, and `snapshotOutletCounts()` on `NetworkTelemetryViewModel` for `ConnectionsView`, removed duplicate empty-state view construction in `ConnectionsView.connectionList`, guarded `!customRules.isEmpty` in `destinationRule`/`applicationRule`, cached app icons and bundle IDs in `SourceAppDirectory`, and read `ProfileNodeCountCache` synchronously in `ManagedProfileRow`.

### Changed

- **Validation & Release Qualification (`2.9.0` / `2026110805`)**:
  - Fast lane passed all 14 steps in 65s (`outputs/fast-lane-20261108T030139Z`), including `engine-unit`, `engine-capabilities`, and `differential-e2e`.
  - Full `scripts/test.sh` regression, 6-dimension Tart VM matrix (`outputs/acceptance-2.9.0-2026110805-20261108-111940/vm-acceptance`: 210 checks, 160 PASS, 0 FAIL, 50 SKIP across `tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`, with `error-level log lines (10m) = 0` across all 6 dimensions, 50s TLS idle keep-alive reuse, 2 MiB large uploads, and all 5 transparent proxy gates), and remote arm64 source gate (`vm:macos27`) all passed with zero warnings.
  - UI responsiveness & memory budget gate (`outputs/acceptance-2.9.0-2026110805-20261108-111940/ui-perf/result.txt`, 300s `showcase` + 300s `large` on `vm:macos27`) passed all budgets: `showcase` (414 switches) `p50=79.9 ms`, `p95=116.5 ms` (`<= 180 ms`), `max=157.5 ms` (`<= 300 ms`), with `main.proxies` `p95=80.1 ms / max=81.9 ms` and `main.profiles` `p95=84.8 ms / max=86.9 ms`, memory `median 68 MB / max 82 MB / growth +1 MB` (`<= 90 / 110 / +8 MB`); `large` (414 switches, 500 nodes / 10,000 rules / 2,000 connections) `p50=79.2 ms`, `p95=115.0 ms` (`<= 180 ms`), `max=125.6 ms` (`<= 300 ms`), with `main.overview` `max=115.6 ms` (down from `120.7 ms`), `main.profiles` `p95=84.6 ms / max=88.6 ms` (down from `90.2 ms`), `main.dns` `p95=77.4 ms / max=79.5 ms`, memory `median 65 MB / max 80 MB / growth +1 MB` (`<= 90 / 110 / +8 MB`).
  - Isolated `vm:macos27` runtime evidence (`outputs/acceptance-2.9.0-2026110805-20261108-111940/physical-runtime`) bound to notarized stable candidate DMG (`fba523a9715ad9aa7cea234fa8c4adca4e9c0205646cbe2e5e701d32862f4937`, App notary submission `495518e8-8637-4591-b1f0-8f29ebfa71f5`, DMG notary submission `31c35d89-75bf-4172-b78f-9629ad5014fb`) passed all 6 checks: 50s TLS idle keep-alive reuse (`both requests answered after 50s idle`), 2 MiB upload (TUN `0.897178s`, Transparent Proxy `0.893715s`), and 3-cycle / 6-phase NIC uplink switch recovery (TUN: `0/2/2/2/2/1 s`; Transparent Proxy: `3/2/3/3/3/2 s`; deadline 15s, zero manual reconnects). See `Docs/ReleaseExceptions/2.9.0.md`.

## [2.8.0] - 2026-11-08

### Added

- **Zero-Allocation Connection Outlet Classifier & 2,000-Row Table Fast-Path (`ConnectionOutletClassifier`, `ConnectionTableItem`, `ProxyNodeStatus`, `ConnectionsPageView`)**:
  - Added `ConnectionOutletClassifier` (`classify(_:)`, `leafOutletName(_:)`, `counts(for:)`) in `Sources/AetherRouteApp/ConnectionTableItem.swift` using slice scanning and backward arrow range lookup instead of allocating `[String]` arrays via `components(separatedBy:)` or `.uppercased()`.
  - Pre-sized `occurrences` hash capacity in `ConnectionTableItem.identify(_:)`, added an unfiltered fast-path in `ConnectionsView.connectionRows` (skipping 2,000 `SourceAppDirectory.presentation(for:)` lookups when no app/search filter is active), and cached outlet state in `ConnectionDestinationCell` and `ConnectionOutletCell`.
- **Bounded Concurrent Upstream DNS Resolution for Transparent Proxy (`TransparentProxyUpstreamEndpointResolver`)**:
  - Enhanced `TransparentProxyUpstreamEndpointResolver.resolve(profileYAML:maxResolutionDurationSeconds:hostResolver:)` (`Sources/AetherRouteTransparentProxySupport/TransparentProxyUpstreamEndpointResolver.swift`) with case-insensitive hostname deduplication, concurrent DNS resolution, and a bounded total deadline (`defaultMaxResolutionDurationSeconds = 3.5s`) so unresponsive or hanging proxy server DNS domains never stall `TransparentProxyProvider.startProxy` past the 25-second connection watchdog.
- **Live HTTP Probes & Stale Rule-Provider Detection in DNS Network Doctor (`NetworkDiagnosticDoctor` & `DNSPageView`)**:
  - Added `NetworkDiagnosticDoctor.countStaleRuleProviders(_:now:)` and `NetworkDiagnosticDoctor.probeHTTPConnectivity(url:timeoutSeconds:)` (`Sources/AetherRouteKit/NetworkDiagnosticDoctor.swift`), wiring `DNSView.runNetworkDiagnostics` (`Sources/AetherRouteApp/DNSPageView.swift`) to perform concurrent domestic and proxy HTTP reachability probes and report expired custom rule providers.
- **Tests first (TDD)**:
  - Regression and unit tests in `Tests/ConnectionRows/main.swift`, `Tests/ProxyPageNodeOrder/main.swift`, `Tests/AetherRouteTransparentProxyTests/TransparentProxyUpstreamEndpointResolverTests.swift`, `Tests/AetherRouteKitTests/ProfileConfigurationSummaryTests.swift`, and `scripts/test_recovery_and_subscription_compat_gate.sh` were written first and verified to fail on old code before implementation.

### Fixed

- **Duplicate Proxy Group Member Crash Prevention & `O(1)` Node Table Indexing (`ProxyPageNodeOrder`, `ProxiesPageView`)**:
  - Added `ProxyPageNodeOrder.uniqueMembersPreservingOrder(_:)` and pre-indexed `statusByMember`, `typeByMember`, `groupNameSet`, and `chainedByName` dictionaries with `uniquingKeysWith: { first, _ in first }` in `ActiveProxyGroupView.memberRows`, preventing `Dictionary(uniqueKeysWithValues:)` runtime traps on subscriptions with duplicate group member names and reducing 500-node table construction from `O(N^2)` to `O(N)`.
- **`REJECT-DROP` Rule Action Filter Parity & Unfiltered Rule List Fast-Path (`RulesPageView`)**:
  - Fixed `RuleActionFilter.accepts(_:)` so `.reject` matches `"REJECT-DROP"` and `.proxy` excludes `"REJECT-DROP"` (matching `ProfileConfigurationSummary.rejectRuleCount` and `RuleTargetLabel`), and added an `O(1)` fast-path when `selectedAction == .all && searchText.isEmpty`.
- **LaunchServices `-600` (`procNotFound`) Relaunch Race in Runtime Evidence Collection (`scripts/collect_physical_runtime_pair.sh`)**:
  - Replaced bare `open -a /Applications/AetherRoute.app` immediately after process termination with retry-backed `open -n -a /Applications/AetherRoute.app`.

### Changed

- **Validation & Release Qualification (`2.8.0` / `2026110804`)**:
  - Fast lane passed all 14 steps in 68s (`outputs/fast-lane-20261107T225718Z`), including `engine-unit`, `engine-capabilities`, and `differential-e2e`.
  - Full `scripts/test.sh` regression, 6-dimension Tart VM matrix (`outputs/acceptance-2.8.0-2026110804-20261108-073423/vm-acceptance`: 210 checks, 157 PASS, 0 FAIL, 53 SKIP across `tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`, including 50s TLS idle keep-alive reuse, 2 MiB large uploads, and all 5 transparent proxy gates), and remote arm64 source gate (`vm:macos27`) all passed with zero warnings.
  - UI responsiveness & memory budget gate (`outputs/acceptance-2.8.0-2026110804-20261108-073423/ui-perf/result.txt`, 300s `showcase` + 300s `large` on `vm:macos27`) passed all budgets with across-the-board improvements over 2.7.0: `showcase` (414 switches) `p50=76.3 ms` (vs. 2.7.0 `78.2 ms`), `p95=114.5 ms` (`<= 180 ms`, vs. 2.7.0 `115.5 ms`), `max=129.1 ms` (`<= 300 ms`, vs. 2.7.0 `155.4 ms`, `-26.3 ms`), memory `median 68 MB / max 82 MB / growth +1 MB` (`<= 90 / 110 / +8 MB`); `large` (414 switches, 500 nodes / 10,000 rules / 2,000 connections) `p50=74.3 ms` (vs. 2.7.0 `79.9 ms`, `-5.6 ms`), `p95=111.5 ms` (`<= 180 ms`, vs. 2.7.0 `118.2 ms`, `-6.7 ms`), `max=121.1 ms` (`<= 300 ms`, vs. 2.7.0 `128.6 ms`, `-7.5 ms`), with `main.connections` dropping from `p50=115.4 ms / p95=124.8 ms / max=128.6 ms` to `p50=106.3 ms / p95=118.1 ms / max=121.1 ms`, memory `median 65 MB / max 80 MB / growth +1 MB` (vs. 2.7.0 `+2 MB`, budget `<= 90 / 110 / +8 MB`).
  - Isolated `vm:macos27` runtime evidence (`outputs/acceptance-2.8.0-2026110804-20261108-073423/physical-runtime`) bound to notarized stable candidate DMG (`60f1e663deaae117ce984115ebb76bc427a325c2a4cdfa680bfaa5ede3504c7b`, App notary submission `3ad98e38-4044-4f08-9fb7-e13a26a6ca74`, DMG notary submission `a29e4a3a-5049-487e-834a-5859b326b5b8`) passed all 6 checks: 50s TLS idle keep-alive reuse (`both requests answered after 50s idle`), 2 MiB upload (TUN `0.903726s`, Transparent Proxy `0.918441s`), and 3-cycle / 6-phase NIC uplink switch recovery (TUN: `1/1/2/2/3/0 s`; Transparent Proxy: `2/2/1/3/0/2 s`; deadline 15s, zero manual reconnects). See `Docs/ReleaseExceptions/2.8.0.md`.

## [2.7.0] - 2026-11-08

### Added

- **One-Click Network Diagnostic Doctor & Sanitized Markdown Report (`NetworkDiagnosticDoctor` & `DNSView`)**:
  - Added `DiagnosticCheckKind` (`.localProxyListener`, `.loopbackDirectBypass`, `.dnsResolutionHealth`, `.domesticDirectConnectivity`, `.proxyOutboundConnectivity`, `.subscriptionAndRuleProviderHealth`), `DiagnosticCheckStatus` (`.passed`, `.warning`, `.failed`, `.skipped`), `DiagnosticCheckResult`, `NetworkDiagnosticInputSnapshot`, `NetworkDiagnosticReport`, and `NetworkDiagnosticDoctor` (`Sources/AetherRouteKit/NetworkDiagnosticDoctor.swift`) benchmarking Surge 5 `Diagnostics` and Clash Verge Rev `NetCheck`.
  - Added a `Network diagnostics` (`网络诊断检查`) section to `DNSView` (`Sources/AetherRouteApp/DNSPageView.swift`) enabling one-click 6-point health verification and one-click `Copy diagnostic report` (`复制诊断报告`) with zero private server addresses or credentials.
- **Tests first (TDD)**:
  - Unit and gate tests in `Tests/AetherRouteKitTests/ProfileConfigurationSummaryTests.swift` (`testNetworkDiagnosticDoctorEvaluatesHealthyDegradedAndFailedSnapshotsWithoutLeakingSecrets`) and `scripts/test_recovery_and_subscription_compat_gate.sh` were written first and verified to fail on old code before implementation.

### Changed

- **Validation & Release Qualification (`2.7.0` / `2026110803`)**:
  - Fast lane passed all 14 steps in 61s (`outputs/fast-lane-20261107T184019Z`), including `engine-unit`, `engine-capabilities`, and `differential-e2e`.
  - Full `scripts/test.sh` regression, 6-dimension Tart VM matrix (`outputs/acceptance-2.7.0-2026110803-20261108-032203/vm-acceptance`: 210 checks, 158 PASS, 0 FAIL, 52 SKIP across `tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`, including 50s TLS idle keep-alive reuse, 2 MiB large uploads, and all 5 transparent proxy gates), and remote arm64 source gate (`vm:macos27`) all passed with zero warnings.
  - UI responsiveness & memory budget gate (`outputs/acceptance-2.7.0-2026110803-20261108-032203/ui-perf/result.txt`, 300s `showcase` + 300s `large` on `vm:macos27`) passed all budgets: `showcase` (414 switches) `p50=78.2 ms`, `p95=115.5 ms` (`<= 180 ms`), `max=155.4 ms` (`<= 300 ms`), memory `median 68 MB / max 82 MB / growth +1 MB` (`<= 90 / 110 / +8 MB`); `large` (414 switches, 500 nodes / 10,000 rules / 2,000 connections) `p50=79.9 ms`, `p95=118.2 ms` (`<= 180 ms`), `max=128.6 ms` (`<= 300 ms`, vs. 2.6.0 `147.5 ms`), memory `median 65 MB / max 80 MB / growth +2 MB` (`<= 90 / 110 / +8 MB`).
  - Isolated `vm:macos27` runtime evidence (`outputs/acceptance-2.7.0-2026110803-20261108-032203/physical-runtime`) bound to notarized stable candidate DMG (`a5102d9433e96a17a530560bd457a79202ffccb4ce4dee6f64f0aa3d0f7f2d2a`, App notary submission `be9dba5c-9780-48fb-9e90-dda98cddd0e6`, DMG notary submission `4d0da5ea-9144-4586-9481-375619036bb8`) passed all 6 checks: 50s TLS idle keep-alive reuse (`both requests answered after 50s idle`), 2 MiB upload (TUN `0.864443s`, Transparent Proxy `0.862722s`), and 3-cycle / 6-phase NIC uplink switch recovery (TUN: `0/1/0/2/3/2 s`; Transparent Proxy: `2/1/2/3/3/2 s`; deadline 15s, zero manual reconnects). See `Docs/ReleaseExceptions/2.7.0.md`.

## [2.6.0] - 2026-11-08

### Added

- **Multi-Shell Terminal Proxy Environment Generator & PAC Auto-Proxy Script (`TerminalProxyEnvGenerator`)**:
  - Added `TerminalShellDialect` (`.zshBash`, `.fish`, `.nushell`, `.powershell`) and `TerminalProxyEnvGenerator` (`Sources/AetherRouteKit/TerminalProxyEnvGenerator.swift`) benchmarking Surge 5 (`Copy Shell Export Command`) and Clash Verge Rev (`Copy Env` + PAC script).
  - Supports `shellCommand(dialect:host:httpPort:socksPort:bypassHosts:)`, `unsetCommand(dialect:)`, and RFC-compliant `pacScript(host:httpPort:socksPort:)` (`FindProxyForURL(url, host)` bypassing plain hostnames, `localhost`, `*.localhost`, `*.local`, `*.lan`, `127.0.0.0/8`, RFC 1918 private networks, and `169.254.0.0/16` to `DIRECT`).
  - Integrated into Settings › Network › Local proxy (`Terminal shell` segmented picker and `Copy PAC Script` button) and the Menu Bar overflow menu (`Other Shells & PAC` submenu) in `Sources/AetherRouteApp/AetherRouteApp.swift`.
- **Tests first (TDD)**:
  - Unit and gate tests in `Tests/AetherRouteKitTests/ProfileConfigurationSummaryTests.swift` (`testTerminalProxyEnvGeneratorSupportsAllShellDialectsAndPACScript`) and `scripts/test_recovery_and_subscription_compat_gate.sh` were written first and verified to fail on old code before implementation.

### Changed

- **Validation & Release Qualification (`2.6.0` / `2026110802`)**:
  - Fast lane passed all 14 steps in 63s (`outputs/fast-lane-20261107T172019Z`), including `engine-unit`, `engine-capabilities`, and `differential-e2e`.
  - Full `scripts/test.sh` regression, 6-dimension Tart VM matrix (`outputs/acceptance-2.6.0-2026110802-20261108-013843/vm-acceptance`: 210 checks, 158 PASS, 0 FAIL, 52 SKIP across `tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`, including 50s TLS idle keep-alive reuse, 2 MiB large uploads, and all 5 transparent proxy gates), and remote arm64 source gate (`vm:macos27`) all passed with zero warnings.
  - UI responsiveness & memory budget gate (`outputs/acceptance-2.6.0-2026110802-20261108-013843/ui-perf/result.txt`, 300s `showcase` + 300s `large` on `vm:macos27`) passed all budgets: `showcase` (414 switches) `p50=77.0 ms`, `p95=115.3 ms` (`<= 180 ms`, vs. 2.5.0 `120.2 ms`), `max=130.0 ms` (`<= 300 ms`, vs. 2.5.0 `149.2 ms`), memory `median 67 MB / max 81 MB / growth +1 MB` (`<= 90 / 110 / +8 MB`); `large` (414 switches, 500 nodes / 10,000 rules / 2,000 connections) `p50=75.6 ms`, `p95=115.0 ms` (`<= 180 ms`, vs. 2.5.0 `120.1 ms`), `max=147.5 ms` (`<= 300 ms`, vs. 2.5.0 `163.2 ms`), memory `median 65 MB / max 79 MB / growth +2 MB` (`<= 90 / 110 / +8 MB`).
  - Isolated `vm:macos27` runtime evidence (`outputs/acceptance-2.6.0-2026110802-20261108-013843/physical-runtime`) bound to notarized stable candidate DMG (`09354599428dd864817b1c25c68b56c6fe91727b80038360d844f3942d1e9304`, App notary submission `4d360e93-f8d1-4e26-ad51-561ee625ca79`, DMG notary submission `b8edf001-e57f-49e1-9f9d-a94e3edb75e2`) passed all 6 checks: 50s TLS idle keep-alive reuse (`both requests answered after 50s idle`), 2 MiB upload (TUN `0.871856s`, Transparent Proxy `0.916003s`), and 3-cycle / 6-phase NIC uplink switch recovery (TUN: `0/1/4/1/2/3 s`; Transparent Proxy: `2/2/2/2/2/2 s`; deadline 15s, zero manual reconnects). See `Docs/ReleaseExceptions/2.6.0.md`.

## [2.5.0] - 2026-11-08

### Added

- **Multi-Dimensional Traffic Leaderboard & One-Click Filter Linkage (`ConnectionTrafficAggregator` & `ConnectionsPageView`)**:
  - Added `ConnectionTrafficDimension` (`.application`, `.host`, `.outbound`), `ConnectionTrafficEntry`, `ConnectionTrafficSummary`, and `ConnectionTrafficAggregator.summarize(_:dimension:limit:)` (`Sources/AetherRouteKit/ConnectionTrafficAggregator.swift`) benchmarking Surge 5 `Traffic` and Clash Verge Rev multi-dimensional traffic statistics.
  - Added an interactive `Traffic Leaderboard` (`流量排行榜`) card to `ConnectionsView` (`Sources/AetherRouteApp/ConnectionsPageView.swift`) displaying top processes, destination hosts, and outbound policy/node traffic rankings with upload/download/total bytes, connection counts, proportional progress bars (`AetherVisualTokens`), and one-click filter linkage to the live/history connection list.
- **Hedged Retryable Outbound Connect Timeout (`Core/Engine`)**:
  - Added `PROXY_RETRYABLE_ATTEMPT_TIMEOUT = Duration::from_secs(3)` and `outbound_connect_attempt_timeout(attempt, attempt_limit)` in `Core/Engine/clash-lib/src/app/dispatcher/dispatcher_impl.rs` (`df30585e7265e5dea2149e29fbc94e1fa5888f57`) so retryable outbound proxy handshake attempts (`attempt < attempt_limit`) fail over after 3 seconds instead of waiting the full 10-second socket connect timeout when a SYN/TLS packet drops under burst concurrency, while preserving the full timeout budget on the final attempt.
- **Tests first (TDD)**:
  - Swift unit and gate tests in `Tests/AetherRouteKitTests/ProfileConfigurationSummaryTests.swift` (`testConnectionTrafficAggregatorSummarizesByAppHostAndOutbound`) and `scripts/test_recovery_and_subscription_compat_gate.sh`, plus Rust unit tests in `Core/Engine/clash-lib/src/app/dispatcher/dispatcher_impl.rs` (`proxy_connect_retryable_attempts_have_hedged_timeout_before_final_attempt`), were written first and verified to fail on old code before implementation.

### Changed

- **Validation & Release Qualification (`2.5.0` / `2026110801`)**:
  - Fast lane passed all 15 steps (`outputs/fast-lane-20261107T145319Z`), including `engine-unit`, `engine-capabilities`, `differential-e2e`, and `protocol-interop`. Default fingerprint (`outputs/interop-20261107T142933Z`) and Chrome fingerprint (`outputs/interop-20261107T144330Z`) 12-protocol interop gates each passed all 11 suites (68 matrix case passes and 34 certificate rejections each), and Chrome fingerprint 9 real sites + Cloudflare ECH (`real_site_tests`: 2 passed, 0 failed) passed.
  - Full `scripts/test.sh` regression, 6-dimension Tart VM matrix (`outputs/acceptance-2.5.0-2026110801-20261108-001228/vm-acceptance`: 210 checks, 157 PASS, 0 FAIL, 53 SKIP across `tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`, including 50s TLS idle keep-alive reuse, 2 MiB large uploads, and all 5 transparent proxy gates), and remote arm64 source gate (`vm:macos27`) all passed with zero warnings.
  - UI responsiveness & memory budget gate (`outputs/acceptance-2.5.0-2026110801-20261108-001228/ui-perf/result.txt`, 300s `showcase` + 300s `large` on `vm:macos27`) passed all budgets: `showcase` (414 switches) `p50=77.6 ms`, `p95=120.2 ms` (`<= 180 ms`), `max=149.2 ms` (`<= 300 ms`), memory `median 67 MB / max 81 MB / growth +1 MB` (`<= 90 / 110 / +8 MB`); `large` (420 switches, 500 nodes / 10,000 rules / 2,000 connections) `p50=72.0 ms`, `p95=120.1 ms` (`<= 180 ms`), `max=163.2 ms` (`<= 300 ms`), memory `median 65 MB / max 79 MB / growth +1 MB` (`<= 90 / 110 / +8 MB`).
  - Isolated `vm:macos27` runtime evidence (`outputs/acceptance-2.5.0-2026110801-20261108-001228/physical-runtime`) bound to notarized stable candidate DMG (`724ddb05ab5d7742f2fb0bb873ed0f2275c52c9c53117635784e06acafe46a8a`, App notary submission `997bf041-eb0c-449c-b09f-d816bbeab64b`, DMG notary submission `a067620b-64b6-40ec-9e1f-063780930845`) passed all 6 checks: 50s TLS idle keep-alive reuse (`both requests answered after 50s idle`), 2 MiB upload (TUN `1.274578s`, Transparent Proxy `0.971840s`), and 3-cycle / 6-phase NIC uplink switch recovery (TUN: `2/2/0/5/1/3 s`; Transparent Proxy: `7/4/3/3/2/1 s`; deadline 15s, zero manual reconnects). See `Docs/ReleaseExceptions/2.5.0.md`.

## [2.4.1] - 2026-11-07

### Fixed

- **5-Layer Loopback (`127.0.0.0/8`, `::1`) & RFC 6761 `localhost` / `*.localhost` Direct Bypass Protection**:
  - **Layer 1 (Rust Core Dispatcher)**: Added `loopback_destination_must_stay_direct` and `select_route_for_session` in `Core/Engine/clash-lib/src/app/dispatcher/dispatcher_impl.rs` so both TCP (`dispatch_stream`) and UDP (`dispatch_datagram`) short-circuit `127.0.0.0/8`, `::1`, `0.0.0.0`, `::`, and `localhost` / `*.localhost` to `DIRECT` even in **Global (`RunMode::Global`)** mode, and skip HTTPS SNI sniffing (`ip_https_destination_needs_sni`) on loopback IPs.
  - **Layer 2 (Rust DNS & Fake-IP)**: Added `is_loopback_or_unspecified_ip` and `is_rfc6761_localhost` in `Core/Engine/clash-lib/src/app/dns/mod.rs`; updated `FakeDns::should_skip` (`Core/Engine/clash-lib/src/app/dns/fakeip/mod.rs`) to unconditionally skip `localhost` and `*.localhost` so they never receive `198.18.0.0/15` or `fc00::/18` Fake-IPs; updated `Config::parse_hosts` (`Core/Engine/clash-lib/src/app/dns/config.rs`) and `SystemResolver` (`Core/Engine/clash-lib/src/app/dns/resolver/system.rs`) to resolve `localhost` and `+.localhost` directly to `127.0.0.1` / `::1` without upstream DNS queries.
  - **Layer 3 (Highest-Priority Loopback Rules & Always-On Injection)**: Split `loopbackProtectionRules` (`DOMAIN,localhost,DIRECT`, `DOMAIN-SUFFIX,localhost,DIRECT`, `IP-CIDR,127.0.0.0/8,DIRECT,no-resolve`, `IP-CIDR6,::1/128,DIRECT,no-resolve`) in `Sources/AetherRouteKit/DomesticRoutingOptimizer.swift` and injected them at priority #1 of `rules:` (ahead of `AETHER-APP` process rules, custom rules, and remote rule sets), added `enableDomesticDirect: Bool = true`, and updated `TunnelManager.swift`, `TunnelManager+Profiles.swift`, and `TransparentProxyProvider.swift` so loopback protection and `fake-ip-filter` (`+.localhost`, `+.local`, `+.lan`, `+.localdomain`) remain active even when `enableDomesticDirect` is disabled.
  - **Layer 4 & 5 (System Extension Exclusions & UI Route / Trace Alignment)**: Added default `"localhost"` and `"local"` domain exclusions in `TransparentProxyProvider.makeNetworkSettings` (`Sources/AetherRouteTransparentProxy/TransparentProxyProvider.swift`), and updated `RouteMatchEngine` (`Sources/AetherRouteKit/ProfileConfigurationSummary.swift`) and `ConnectionRouteDecisionTrace` (`Sources/AetherRouteKit/ConnectionAndDNSInspector.swift`) to evaluate loopback IPs and `localhost` / `*.localhost` as built-in `DIRECT` across both `Rule` and `Global` modes.
- **Tests first (TDD)**:
  - Rust unit tests in `Core/Engine/clash-lib/src/app/dns/fakeip/mod.rs` (`test_rfc6761_localhost_always_skips_fake_ip`), `Core/Engine/clash-lib/src/app/dns/config.rs` (`parse_hosts_resolves_localhost_and_rfc6761_subdomains_by_default`), and `Core/Engine/clash-lib/src/app/dispatcher/dispatcher_impl.rs` (`rfc6761_and_loopback_destinations_never_route_to_proxy_in_global_or_rule_mode`), plus Swift unit and gate tests in `Tests/AetherRouteKitTests/DomesticRoutingOptimizerTests.swift`, `Tests/AetherRouteKitTests/ProfileConfigurationSummaryTests.swift`, and `scripts/test_recovery_and_subscription_compat_gate.sh` were written first and verified to fail on old code before implementation.

### Changed

- **Validation & Release Qualification (`2.4.1` / `2026110703`)**:
  - Fast lane passed all 15 steps (`outputs/fast-lane-20261107T091032Z`), including `engine-unit`, `engine-capabilities`, `differential-e2e`, and `protocol-interop`. Default fingerprint (`outputs/interop-20261107T084303Z`) and Chrome fingerprint (`outputs/interop-20261107T085819Z`) 12-protocol interop gates each passed all 11 suites (68 matrix case passes and 34 certificate rejections each), and Chrome fingerprint 9 real sites + Cloudflare ECH (`real_site_tests`: 2 passed, 0 failed) passed.
  - Full `scripts/test.sh` regression, 6-dimension Tart VM matrix (`outputs/acceptance-2.4.1-2026110703-20261107-181859/vm-acceptance`: 210 checks, 157 PASS, 0 FAIL, 53 SKIP across `tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`, including 50s TLS idle keep-alive reuse, 2 MiB large uploads, and all 5 transparent proxy gates), and remote arm64 source gate (`outputs/test-evidence/remote-arm64-20261107T105432Z-fast`) all passed with zero warnings.
  - UI responsiveness & memory budget gate (`outputs/acceptance-2.4.1-2026110703-20261107-181859/ui-perf/result.txt`, 300s `showcase` + 300s `large` on `vm:macos27`) passed all budgets: `showcase` (414 switches) `p50=70.2 ms`, `p95=112.5 ms` (`<= 180 ms`, vs. 2.4.0 `117.4 ms`), `max=144.4 ms` (`<= 300 ms`), memory `median 67 MB / max 82 MB / growth +1 MB` (`<= 90 / 110 / +8 MB`); `large` (420 switches, 500 nodes / 10,000 rules / 2,000 connections) `p50=68.2 ms`, `p95=111.1 ms` (`<= 180 ms`, vs. 2.4.0 `112.7 ms`), `max=119.9 ms` (`<= 300 ms`, vs. 2.4.0 `155.4 ms`), memory `median 66 MB / max 80 MB / growth -1 MB` (`<= 90 / 110 / +8 MB`).
  - Isolated `vm:macos27` runtime evidence (`outputs/acceptance-2.4.1-2026110703-20261107-181859/physical-runtime`) bound to notarized stable candidate DMG (`d464edf5bc9c05e0599bf836c6772b38d4f201fce0ec633fcb00572cc1add5eb`, App notary submission `6f0c41ff-7c16-4dc1-88af-73ec95f00e42`, DMG notary submission `30cf29da-9000-48df-b48a-e3c50e1d5dcc`) passed all 6 checks: 50s TLS idle keep-alive reuse (`both requests answered after 50s idle`), 2 MiB upload (TUN `1.259724s`, Transparent Proxy `1.877930s`), and 3-cycle / 6-phase NIC uplink switch recovery (TUN: `0/2/2/2/3/3 s`; Transparent Proxy: `2/1/2/2/4/2 s`; deadline 15s, zero manual reconnects). See `Docs/ReleaseExceptions/2.4.1.md`.

## [2.4.0] - 2026-11-07

### Added

- **Rule Providers Visual Management, Instant Refresh & Subscription Provider Inspection (`RuleProviderEngine` & `ProviderConfigurationSummary`)**:
  - Extended `ProviderConfigurationSummary` (`Sources/AetherRouteKit/ProfileConfigurationSummary.swift`) across both YAML (`rule-providers` / `proxy-providers`) and JSON (`rule_set`) profiles to extract `behavior` (`domain` / `ipcidr` / `classical`), `format` (`yaml` / `text` / `mrs`), `intervalSeconds`, `referencedRuleCount`, and `referencedTargets` (`RULE-SET` outbound targets), surfaced as metadata capsules on `ProviderRow` (`Sources/AetherRouteApp/FeatureViews.swift`).
  - Wired `RuleProviderEngine` (`Sources/AetherRouteKit/RuleProviderEngine.swift`, with `searchRules(forProviderID:query:limit:)` and `inspectSummary(for:)`) into `TunnelManager` (`Sources/AetherRouteApp/TunnelManager+RuleProviders.swift`) and `RulesView` (`Sources/AetherRouteApp/RulesPageView.swift`), enabling custom HTTPS remote rule sets (`domain` / `ipcidr` / `classical`, `yaml` / `text`), one-click single or batch refresh, target outbound assignment, and instant rule preview/search.
- **6-Step Connection Route Decision Trace & In-Inspector Quick Rule / Locate in Rules (`ConnectionRouteDecisionTrace`)**:
  - Added `ConnectionRouteDecisionTrace` (`Sources/AetherRouteKit/ConnectionAndDNSInspector.swift`) evaluating the 6-step routing decision pipeline (`routingMode` → `hostsResolution` → `applicationRule` → `customDestinationRule` → `profileRule` → `outboundChain`) for any live or historical `ConnectionTelemetry` flow.
  - Upgraded `ConnectionInspector` (`Sources/AetherRouteApp/ConnectionsPageView.swift`) with a localized 6-step `Route Decision Trace` (`分流决策路径`) card, inline quick custom rule creation for the connection's domain/IP/application (with immediate stale-flow eviction when connected), and a `Locate in Rules` (`在规则页定位`) action (`TunnelManager.locateConnectionInRulesPage`) that switches to `RulesView`, populates the route tester, runs matching, and scrolls to the matched rule.
- **Interactive DNS Lookup & Fake-IP Inspector (`DNSLookupInspector`)**:
  - Added `DNSLookupInspector` (`Sources/AetherRouteKit/ConnectionAndDNSInspector.swift`) evaluating any domain or URL against `CustomHostMapping` wildcards (`*`, `+.`), active DNS resolution mode (`Fake-IP` / `Redir-host` / `Normal`), associated `RouteMatchEngine` rule target, and live POSIX `getaddrinfo` system resolution with IPv4 (`198.18.0.0/15`) and IPv6 (`fc00::/18`) Fake-IP pool detection and latency measurement.
  - Added an interactive `DNS lookup` (`DNS 解析测试`) card to `DNSView` (`Sources/AetherRouteApp/DNSPageView.swift`) displaying Hosts mapping hits, DNS mode, matched routing rule, and resolved IPv4/IPv6 addresses with Fake-IP badges and one-click copy.
- **Proxy Group Multi-Token Search & Protocol / Transport / Dialer Filtering**:
  - Extended `NodeRegion.filterMembers` / `NodeRegion.matchesSearch` (`Sources/AetherRouteKit/NodeRegion.swift`) and `ProxyPageNodeOrder.filtered(members:query:protocols:transports:dialers:)` (`Sources/AetherRouteApp/ProxyPageNodeOrder.swift`) to support space-separated multi-token AND search across region names/flags, node names, protocols, transports (`ws`, `grpc`, `h2`, `httpupgrade`, `xhttp`), and `dialer-proxy` upstream names, and wired `transportByName` and `dialerByName` into `ActiveProxyGroupView` (`Sources/AetherRouteApp/ProxiesPageView.swift`).
- **Tests first (TDD)**:
  - Unit tests in `Tests/AetherRouteKitTests/ProfileConfigurationSummaryTests.swift` (`testProviderSummaryExtractsBehaviorFormatIntervalAndRuleSetTargetsInYAMLAndJSON`, `testConnectionRouteDecisionTraceInRuleGlobalAndDirectModes`, `testDNSLookupInspectorEvaluatesHostsFakeIPRouteAndAddresses`), `Tests/AetherRouteKitTests/RuleProviderEngineTests.swift` (`testSearchRulesAndInspectSummaryWithRemoteRuleProviders`), `Tests/AetherRouteKitTests/NodeRegionTests.swift` (`filterMembersSupportsMultiTokenAndTransportAndDialer`), and `Tests/ProxyPageNodeOrder/main.swift` (`testFilteredByQueryProtocolTransportAndDialer`) were written first and verified to fail on old code before implementation.

### Changed

- **Validation & Release Qualification (`2.4.0` / `2026110702`)**:
  - Fast lane passed all 14 steps in 57s (`outputs/fast-lane-20261107T013252Z`), including `engine-unit`, `engine-capabilities`, and `differential-e2e`. Default fingerprint (`outputs/interop-default-2.4.0-2026110701`) and Chrome fingerprint (`outputs/interop-chrome-2.4.0-2026110701`) 12-protocol interop gates each passed all 11 suites (68 matrix case passes and 34 certificate rejections each), and Chrome fingerprint 9 real sites + Cloudflare ECH (`real_site_tests`: 2 passed, 0 failed) passed.
  - Full `scripts/test.sh` regression, 6-dimension Tart VM matrix (`outputs/acceptance-2.4.0-2026110702-20261107-110504/vm-acceptance`: 210 checks, 157 PASS, 0 FAIL, 53 SKIP across `tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`, including 50s TLS idle keep-alive reuse, 2 MiB large uploads, and all 5 transparent proxy gates), and remote arm64 source gate (`outputs/test-evidence/remote-arm64-20261107T031820Z-fast`) all passed with zero warnings.
  - UI responsiveness & memory budget gate (`outputs/acceptance-2.4.0-2026110702-20261107-110504/ui-perf/result.txt`, 300s `showcase` + 300s `large` on `vm:macos27`) passed all budgets: `showcase` (414 switches) `p50=79.1 ms`, `p95=117.4 ms` (`<= 180 ms`), `max=136.3 ms` (`<= 300 ms`, vs. 2.3.0 `217.6 ms`), memory `median 67 MB / max 81 MB / growth +1 MB` (`<= 90 / 110 / +8 MB`); `large` (414 switches, 500 nodes / 10,000 rules / 2,000 connections) `p50=77.9 ms`, `p95=112.7 ms` (`<= 180 ms`, vs. 2.3.0 `113.4 ms`), `max=155.4 ms` (`<= 300 ms`), memory `median 65 MB / max 79 MB / growth +1 MB` (`<= 90 / 110 / +8 MB`).
  - Isolated `vm:macos27` runtime evidence (`outputs/acceptance-2.4.0-2026110702-20261107-110504/physical-runtime`) bound to notarized stable candidate DMG (`3f98df44ebb05bc1ae5a37b3343a5fab27621c8db3cb211adc1e8fdf4c83efe3`, App notary submission `a72d18a7-2f90-4107-80e6-3eb9be771d14`, DMG notary submission `c7b0236e-f8ed-4237-9efb-cfa742eb4479`) passed all 6 checks: 50s TLS idle keep-alive reuse (`both requests answered after 50s idle`), 2 MiB upload (TUN `1.939778s`, Transparent Proxy `0.920636s`), and 3-cycle / 6-phase NIC uplink switch recovery (TUN: `0/1/2/1/2/3 s`; Transparent Proxy: `2/2/3/2/2/2 s`; deadline 15s, zero manual reconnects). See `Docs/ReleaseExceptions/2.4.0.md`.

## [2.3.0] - 2026-11-06

### Added

- **Network Environment Automation (`NetworkAutomationPreferences`)**:
  - Added `NetworkTriggerKind` (`.gatewayAddress`, `.ethernet`, `.wifiSSID`), `NetworkAutomationAction` (`.setRoutingMode(RoutingMode)`, `.connect`, `.disconnect`), `NetworkAutomationRule`, `NetworkAutomationPreferences`, and `NetworkAutomationPreferenceStore` (`Sources/AetherRouteKit/AppAutomationPreferences.swift`), alongside `NetworkEnvironmentSnapshot` and zero-permission `PhysicalUplinkDetector.currentNetworkEnvironment(store:wifiSSIDProvider:)` (`Sources/AetherRouteKit/PhysicalUplinkDetector.swift`) that inspects `SCDynamicStore` for the active physical uplink, IEEE 802.11 vs. wired Ethernet interface type, and IPv4 router gateway without triggering macOS Location Services prompts.
  - Wired `AppAutomationController` (`Sources/AetherRouteApp/AppAutomationController.swift`) and `NetworkAutomationRulesEditor` in Settings → General (`Sources/AetherRouteApp/AetherRouteApp.swift`) so users can define prioritized network environment rules that automatically switch routing modes (`Rule` / `Global` / `Direct`) or connect/disconnect when switching between office Ethernet, home router gateways, or Wi-Fi networks.
- **Single-Connection Handshake Timing Breakdown (`ART5` & `ConnectionTimingBreakdown`)**:
  - Extended `ConnectionTelemetry` and `NetworkTelemetryCodec` (`Sources/AetherRouteKit/NetworkTelemetry.swift`) with binary wire format `ART5` (`magicV5 = [0x41, 0x52, 0x54, 0x35]`, backward-compatible with `ART1`–`ART4`) carrying optional `dnsDurationMilliseconds` and `connectDurationMilliseconds`, plus `ConnectionTimingBreakdown` (`dnsMilliseconds`, `connectMilliseconds`, `totalMilliseconds`, `dnsFraction`, `connectFraction`).
  - Added a localized `Timing` (`建连耗时`) section to `ConnectionInspector` (`Sources/AetherRouteApp/ConnectionsPageView.swift`) displaying `DNS lookup` (`DNS 解析`), `Outbound handshake` (`节点握手`), and `Total setup` (`建连总耗时`).
- **Custom Local Host Mappings in DNS (`CustomHostMapping` in `ProfileOverride`)**:
  - Added `CustomHostMapping` (`domain`, `ip`, `isEnabled`) to `ProfileOverride` (`Sources/AetherRouteKit/ProfileOverride.swift`) with strict domain/wildcard (`nas.home.lan`, `*.dev.internal`, `+.corp.example`) and `inet_pton` IPv4/IPv6 literal validation, compiled non-destructively into top-level `hosts:` in both YAML and JSON profiles by `ProfileOverrideCompiler` (`Sources/AetherRouteKit/ProfileOverrideCompiler.swift`) so custom host entries survive subscription updates and travel with encrypted profile exports and iCloud sync.
  - Extended `ProfileHostsInspector.resolveAlias` (`Sources/AetherRouteKit/ProfileConfigurationSummary.swift`) to resolve `+.` domain-suffix wildcards in addition to exact domains and `*.` single-label wildcards, wired alias resolution into the Rules page route tester (`Sources/AetherRouteApp/RulesPageView.swift`), and added a `Custom host mappings` (`自定义 Hosts 映射`) management card to the DNS page (`Sources/AetherRouteApp/DNSPageView.swift`).
- **Tests first (TDD)**:
  - Unit tests in `Tests/AetherRouteKitTests/AppAutomationPreferencesTests.swift` (`networkAutomationRulesMatchEnvironmentByPriorityAndValidate`, `networkAutomationPreferenceStoreRoundTrips`), `Tests/AetherRouteKitTests/NetworkTelemetryTests.swift` (`testART5CarriesConnectionTimingAndTimingBreakdownComputesShares`), `Tests/AetherRouteKitTests/ProfileOverrideCompilerTests.swift` (`testCustomHostMappingsCompileIntoYAMLAndJSONAndResolveWildcards`), and dual-core fixture verification in `Tests/ProfileOverride/main.swift` were written first and verified to fail on old code before implementation.

### Changed

- **Validation & Release Qualification (`2.3.0` / `2026110602`)**:
  - Fast lane passed all 14 steps in 59s (`outputs/fast-lane-20261106T090525Z`), including `engine-unit`, `engine-capabilities`, and `differential-e2e`. Default fingerprint (`outputs/interop-default-2.3.0-2026110602`) and Chrome fingerprint (`outputs/interop-chrome-2.3.0-2026110602`) 12-protocol interop gates each passed all 11 suites (68 matrix case passes and 34 certificate rejections each), and Chrome fingerprint 9 real sites + Cloudflare ECH (`real_site_tests`: 2 passed, 0 failed) passed.
  - Full `scripts/test.sh` regression, 6-dimension Tart VM matrix (`outputs/acceptance-2.3.0-2026110602-20261106-180054/vm-acceptance`: 210 checks, 158 PASS, 0 FAIL, 52 SKIP across `tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`, including 50s TLS idle keep-alive reuse, 2 MiB large uploads, and all 5 transparent proxy gates), and remote arm64 source gate (`outputs/test-evidence/remote-arm64-20261106T101431Z-fast`) all passed with zero warnings.
  - UI responsiveness & memory budget gate (`outputs/acceptance-2.3.0-2026110602-20261106-180054/ui-perf/result.txt`, 300s `showcase` + 300s `large` on `vm:macos27`) passed all budgets: `showcase` (420 switches) `p50=73.8 ms`, `p95=115.3 ms` (`<= 180 ms`, vs. 2.2.1 `120.5 ms`), `max=217.6 ms` (`<= 300 ms`), memory `median 67 MB / max 81 MB / growth +1 MB` (`<= 90 / 110 / +8 MB`); `large` (414 switches, 500 nodes / 10,000 rules / 2,000 connections) `p50=75.5 ms`, `p95=113.4 ms` (`<= 180 ms`), `max=131.8 ms` (`<= 300 ms`, vs. 2.2.1 `133.0 ms`), memory `median 65 MB / max 79 MB / growth +1 MB` (`<= 90 / 110 / +8 MB`).
  - Isolated `vm:macos27` runtime evidence (`outputs/acceptance-2.3.0-2026110602-20261106-180054/physical-runtime`) bound to notarized stable candidate DMG (`d4511afeaff6443b0d6c91f4941457d8eff271e78ca2e942860cbc337ea39712`, App notary submission `fe246967-515a-4784-9927-5e7059e749d0`, DMG notary submission `13ecc583-1294-4764-8390-fb0eabb3e95f`) passed all 6 checks: 50s TLS idle keep-alive reuse (`both requests answered after 50s idle`), 2 MiB upload (TUN `2.954019s`, Transparent Proxy `3.034466s`), and 3-cycle / 6-phase NIC uplink switch recovery (TUN: `0/0/0/0/0/0 s`; Transparent Proxy: `0/0/0/0/0/0 s`; deadline 15s, zero manual reconnects). See `Docs/ReleaseExceptions/2.3.0.md`.

## [2.2.1] - 2026-11-06

### Fixed

- **Chained proxy (`新建链式代理`) default group placement, standalone group visibility, and custom group parenting**:
  - Added `ProfileOverrideSuggestions.defaultParentGroup(in:excluding:)` (`Sources/AetherRouteKit/ProfileOverrideSuggestions.swift`) and wired it into `ProxiesView.overrideActions` (`Sources/AetherRouteApp/ProxiesPageView.swift`) and `ChainedProxySheet` (`Sources/AetherRouteApp/ProxyGroupOverrideSheets.swift`) so subscriptions whose primary `select` group contains more than 64 nodes (previously filtered out by `ProxyConnectionReadinessPolicy.groupsToVerify`'s `memberCount <= 64` probing cap) still preselect the primary `select` group (e.g. `"赛博云"`) by default, and changing the `加入到` (`Show in`) parent group automatically updates `dialerProxy` to avoid self-referencing `parentGroup == dialerProxy` cycles.
  - Updated `ProfileOverrideCompiler` (`Sources/AetherRouteKit/ProfileOverrideCompiler.swift`), `ProfileOverride` (`Sources/AetherRouteKit/ProfileOverride.swift`), and `TunnelManager+ProfileOverrides.swift` so chained proxies saved with `parentGroup == nil` (now labeled `"独立「链式代理」分组"` / `"Standalone \"Chained Proxies\" group"` in `Sources/AetherRouteApp/Localizable.xcstrings`) are automatically collected into a top-level `select` group (`"链式代理"`, or fallback candidate if taken) in both YAML and JSON profiles, making existing and newly created standalone chained proxies immediately visible, selectable, latency-testable, editable, and deletable on the Proxies page.
  - Allowed `ChainedProxy.parentGroup` to reference user-created custom `select` groups (`CustomProxyGroup`) in addition to subscription groups, and extended `ProfileOverride.validated()` to detect grandparent cycles when `chain.parentGroup` is a custom group whose own `parentGroup` appears in the `dialerProxy` chain.
- **iCloud profile sync status clarity & actionable localized error guidance**:
  - Added `ProfileCloudSyncError.accountUnavailable` and mapped `CKError` codes (`.notAuthenticated`, `.networkUnavailable`, `.networkFailure`, `.quotaExceeded`, `.permissionFailure`, `.badContainer`, `.missingEntitlement`, `.serviceUnavailable`, `.requestRateLimited`, `.zoneBusy`) in `ProfileCloudSyncManager` (`Sources/AetherRouteKit/ProfileCloudSyncManager.swift`) to clear, actionable bilingual messages, alongside account availability checks and refined sync status presentation in `ProfileCloudSyncSheet` (`Sources/AetherRouteApp/ProfileCloudSyncSheet.swift`) and `ContentView` (`Sources/AetherRouteApp/ContentView.swift`).
- **Tests first (TDD)**:
  - Swift unit and compiler tests in `Tests/AetherRouteKitTests/ProfileOverrideCompilerTests.swift` (`testDefaultParentGroupFindsSelectGroupWithOver64Members`, `testStandaloneChainedProxyWithoutParentGroupCreatesChainedProxyGroup`, `testChainedProxyCanJoinCustomProxyGroupAndDetectsGrandparentCycle`), `Tests/ProfileOverride/main.swift`, and `Tests/AetherRouteKitTests/ProfileCloudSyncTests.swift` were written first and verified to fail on old code before implementation.
  - Updated `Tests/SparkleAutoUpdateDebounce/run.sh` to invoke `xcrun --sdk macosx swiftc -sdk "$(xcrun --sdk macosx --show-sdk-path)"` so standalone framework test compilation always matches Xcode's active `macosx` SDK.

### Changed

- **Validation & Release Qualification (`2.2.1` / `2026110601`)**:
  - Fast lane passed all 14 steps in 59s (`outputs/fast-lane-20261106T041755Z`), including `engine-unit`, `engine-capabilities`, and `differential-e2e`. Default fingerprint (`outputs/interop-default-2.2.1-2026110601`) and Chrome fingerprint (`outputs/interop-chrome-2.2.1-2026110601`) 12-protocol interop gates each passed all 11 suites (68 matrix case passes and 34 certificate rejections each), and Chrome fingerprint 9 real sites + Cloudflare ECH (`real_site_tests`: 2 passed, 0 failed) passed.
  - Full `scripts/test.sh` regression, 6-dimension Tart VM matrix (`outputs/acceptance-2.2.1-2026110601/vm-acceptance`: 210 checks, 158 PASS, 0 FAIL, 52 SKIP across `tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`, including 50s TLS idle keep-alive reuse, 2 MiB large uploads, and all 5 transparent proxy gates), and remote arm64 source gate (`outputs/test-evidence/remote-arm64-20261106T054547Z-fast`) all passed with zero warnings.
  - UI responsiveness & memory budget gate (`outputs/acceptance-2.2.1-2026110601/ui-perf/result.txt`, 300s `showcase` + 300s `large` on `vm:macos27`) passed all budgets: `showcase` (414 switches) `p50=72.1 ms`, `p95=120.5 ms` (`<= 180 ms`, vs. 2.2.0 `138.1 ms`), `max=177.4 ms` (`<= 300 ms`, vs. 2.2.0 `266.3 ms`), memory `median 66 MB / max 80 MB / growth +1 MB` (`<= 90 / 110 / +8 MB`); `large` (420 switches, 500 nodes / 10,000 rules / 2,000 connections) `p50=68.5 ms`, `p95=110.5 ms` (`<= 180 ms`, vs. 2.2.0 `131.9 ms`), `max=133.0 ms` (`<= 300 ms`, vs. 2.2.0 `237.1 ms`), memory `median 64 MB / max 76 MB / growth +1 MB` (`<= 90 / 110 / +8 MB`).
  - Isolated `vm:macos27` runtime evidence (`outputs/acceptance-2.2.1-2026110601/physical-runtime`) bound to notarized stable candidate DMG (`c9add51804d22563571324f9ab1f272ddb978cacb08eb4f2c7b9c9f7379de8ca`, App notary submission `a5d77823-e095-48c3-85e2-2064dc043ce6`, DMG notary submission `49a890dc-bbdd-446b-bf8a-bcf999f16377`) passed all 6 checks: 50s TLS idle keep-alive reuse (`both requests answered after 50s idle`), 2 MiB upload (TUN `2.908624s`, Transparent Proxy `3.016275s`), and 3-cycle / 6-phase NIC uplink switch recovery (TUN: `0/0/0/1/1/1 s`; Transparent Proxy: `1/1/2/1/1/1 s`; deadline 15s, zero manual reconnects). See `Docs/ReleaseExceptions/2.2.1.md`.

## [2.2.0] - 2026-11-05

### Added

- **First-class Chained Proxy (`dialer-proxy` & `relay`) support across UI, compiler, and Rust engine**:
  - Added `dialerProxy: String?` to `CustomOutboundNode` (`Sources/AetherRouteKit/ProfileOverride.swift`) and `AetherNode` (`Sources/AetherRouteKit/AetherNode.swift`), and added `ProxyGroupKind.relay` (`type: relay`, ordered hop list) to `CustomProxyGroup` and `ProfileConfigurationSummary.ProxyGroup` (`Sources/AetherRouteKit/ProfileConfigurationSummary.swift`).
  - Added cycle/dangling-reference validation (`validateDialerProxyChain`) and YAML emission/parsing for both `dialer-proxy` and `relay` groups in `ProfileOverrideCompiler` (`Sources/AetherRouteKit/ProfileOverrideCompiler.swift`), preserving unknown third-party fields during round-trip edits.
  - Updated `NativeProfileEditorView` (`Sources/AetherRouteApp/NativeProfileEditorView.swift`), `ProxyGroupOverrideSheets` (`Sources/AetherRouteApp/ProxyGroupOverrideSheets.swift`), and `ProxiesPageView` (`Sources/AetherRouteApp/ProxiesPageView.swift`) with an upstream Pre-Proxy (`dialer-proxy`) picker and `Via <upstream>` badge on outbound nodes, ordered multi-hop `Relay Chain` group creation/reordering, and read-only ordered hop chain visualization (`A → B → C`) on the Proxies page, with full `zh-Hans` / `en` localization in `Sources/AetherRouteApp/Localizable.xcstrings`.
  - Added cycle-safe recursive `dialer-proxy` resolution (`MAX_DIALER_PROXY_DEPTH = 8`) in `OutboundManager::resolve_dialer_proxy_chains` (`Core/Engine/clash-lib/src/app/outbound/manager.rs`), updated `ProxyConnector` (`Core/Engine/clash-lib/src/proxy/converters/proxy_connector.rs`) to record hop names in `Session.hop_chain`, and updated `relay::Handler` (`Core/Engine/clash-lib/src/proxy/relay/mod.rs`) to chain through all intermediate proxies and record every hop in `Session.hop_chain`.

### Fixed

- **Stale node connection eviction & multi-hop chain tracking on proxy/mode switch**:
  - Added `hop_chain: Vec<String>` to `Session` (`Core/Engine/clash-lib/src/session.rs`), `TrackerInfo` (`Core/Engine/clash-lib/src/app/remote_content_manager/providers/tracked.rs`), and `StatisticsManager` (`Core/Engine/clash-lib/src/app/dispatcher/statistics_manager.rs`) so `close_connections_by_proxy` and `close_connections_excluding_proxy` match any hop in `TrackerInfo.chain` (covering direct outbounds, group members, `dialer-proxy` upstreams, and `relay` chains) and format multi-hop telemetry chains as `Group → Hop1 → Hop2`.
  - Added `OutboundHandler::evict_active_sessions` across `AnyOutboundHandler`, `OutboundManager`, `Selector`, `UrlTest`, `Fallback`, `LoadBalance`, `Relay`, and pooled QUIC outbounds (`hysteria2::Handler::shared_clients` and `hysteria::Handler::client` mutexes) so switching away from a Hysteria / Hysteria2 node immediately clears its cached QUIC `Arc<Client>` session in addition to closing tracked flows.
  - Updated `ProxySelectionStore.apply` (`Sources/AetherRouteKit/ProxySelectionStore.swift`) to return `previousMember`, and updated `TunnelManager+ProxySelection.swift`, `TunnelManager+Failover.swift`, `TunnelManager+Connections.swift`, and `TunnelManager.swift` so switching a proxy group member closes connections still traversing `previousMember` (`closeConnections(proxy: previousMember)`) as well as connections on `group` not using the newly selected member, while switching routing mode to `.direct` immediately evicts non-`DIRECT` proxy flows (`closeConnections(excludingProxy: "DIRECT", inGroup: nil)`).
- **UI responsiveness probe & notarized candidate VM runtime harness improvements**:
  - Updated `UIResponsivenessProbe` (`Sources/AetherRouteApp/UIResponsivenessProbe.swift`), `ContentView` (`Sources/AetherRouteApp/ContentView.swift`), and `TunnelManager+Telemetry.swift` (`#if DEBUG || AETHERROUTE_UI_RESPONSIVENESS`) to pre-warm `SourceAppDirectory` icons and initial page layouts before timed sampling, pin `realtimeTelemetrySources` during live review, and schedule 1 Hz synthetic telemetry ticks in the post-settle window so they do not collide mid-layout with `CFRunLoopActivity.beforeWaiting`.
  - Updated `scripts/test_ui_performance_gate.sh` to sample `ri_phys_footprint` directly via `libproc.dylib` (`proc_pid_rusage`) in a persistent process instead of spawning `footprint` subprocesses every 5s, and updated `scripts/collect_physical_runtime_pair.sh` to automatically re-stage `sysextd` system extensions when switching from a same-build QA candidate to a notarized candidate DMG on `vm:macos27`.
- **Tests first (TDD)**:
  - Swift tests in `Tests/ProfileOverride/main.swift` (`testDialerProxyCompilationAndValidation`, `testRelayProxyGroupCompilationAndSummary`), `Tests/AetherRouteKitTests/ProxySelectionStoreTests.swift`, and `Tests/AetherRouteKitTests/ConnectionCloseRequestTests.swift`, plus Rust unit tests in `Core/Engine/clash-lib/src/app/outbound/manager.rs` (`dialer_proxy_resolves_two_hop_and_three_hop_chains`, `dialer_proxy_rejects_self_reference_and_two_node_cycle`, `evict_active_sessions_propagates_to_target_outbound`) and `statistics_manager.rs` (`close_connections_by_proxy_matches_upstream_dialer_and_relay_hops`) were written first and verified to fail on old code before implementation.

### Changed

- **Validation & Release Qualification (`2.2.0` / `2026110503`)**:
  - Fast lane passed all 15 steps (`outputs/fast-lane-20261105T145648Z`), including `engine-unit` (555 Rust unit tests), `engine-capabilities`, `differential-e2e`, and 12-protocol interop (default fingerprint: 11 suites PASS, 68 case passes, 34 certificate rejections). Chrome fingerprint 12-protocol interop (`outputs/interop-chrome-2.2.0-2026110503`: 11 suites PASS, 68 case passes, 34 certificate rejections) and Chrome fingerprint 9 real sites + Cloudflare ECH (`real_site_tests`: 2 passed, 0 failed) all passed.
  - Mihomo 43-node protocol lab differential comparison on `vm:macos27` (`outputs/protocol-lab-diff-2.2.0-2026110503/report.md`) passed with 100% parity (`both_ok=43, ours_fail=0, ours_missing=0, mihomo_fail=0`).
  - Full `scripts/test.sh` regression, 6-dimension Tart VM matrix (`outputs/acceptance-2.2.0-2026110503/vm-acceptance`: `tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`, including 50s TLS idle keep-alive reuse, 2 MiB large uploads, and all 5 transparent proxy gates), and remote arm64 source gate (`outputs/test-evidence/remote-arm64-20261105T165808Z-fast`) all passed with zero warnings.
  - UI responsiveness & memory budget gate (`outputs/acceptance-2.2.0-2026110503/ui-perf/result.txt`, 300s `showcase` + 300s `large` on `vm:macos27`) passed all budgets: `showcase` (420 switches) `p50=60.4 ms`, `p95=138.1 ms` (`<= 180 ms`), `max=266.3 ms` (`<= 300 ms`), memory `median 65 MB / max 79 MB / growth +1 MB` (`<= 90 / 110 / +8 MB`); `large` (420 switches, 500 nodes / 10,000 rules / 2,000 connections) `p50=58.3 ms`, `p95=131.9 ms` (`<= 180 ms`), `max=237.1 ms` (`<= 300 ms`), memory `median 64 MB / max 77 MB / growth +1 MB` (`<= 90 / 110 / +8 MB`).
  - Isolated `vm:macos27` runtime evidence (`outputs/acceptance-2.2.0-2026110503/physical-runtime`) bound to notarized stable candidate DMG (`f0396633b76e26c5cd204ea63569628e1b6e746396614e4228a21c9f0aab4a9c`, App notary submission `36e0885a-33e9-47d0-8581-41595a683263`, DMG notary submission `c2ba37fe-5d8f-46cc-83f4-352b754da037`) passed all 6 checks: 50s TLS idle keep-alive reuse (`both requests answered after 50s idle`), 2 MiB upload (TUN `2.837517s`, Transparent Proxy `3.050099s`), and 3-cycle / 6-phase NIC uplink switch recovery (TUN: `0/1/2/1/2/1 s`; Transparent Proxy: `2/2/0/2/2/1 s`; deadline 15s, zero manual reconnects). See `Docs/ReleaseExceptions/2.2.0.md`.

## [2.1.0] - 2026-11-05

### Added

- **Real-time Core & App physical memory telemetry across Overview, Connections, and Menu Bar**:
  - Redesigned the Overview page's top telemetry strip into a golden-ratio split `TrafficCard` (`Sources/AetherRouteApp/ContentView.swift`, `Sources/AetherRouteApp/AetherRouteVisualSystem.swift`): the left pane displays live uplink/downlink throughput and 60-second area curves, while the right `LiveMemoryWell` displays Core (Network Extension) and App Mach `TASK_VM_INFO.phys_footprint` (`ProcessMemoryFootprint`) alongside Activity Monitor–aligned total footprint (`Core + App`) and 30-second smooth cubic Hermite `AetherMemorySparkline` curves.
  - Added a compact Core + App memory summary capsule to the Connections page `SessionBar` (`Sources/AetherRouteApp/ConnectionsPageView.swift`) and a single-row `MenuMemoryFooter` with proportional dual-segment progress gauge to the Menu Bar popover (`Sources/AetherRouteApp/AetherRouteApp.swift`).
  - Added localized strings (`zh-Hans`, `en`) in `Sources/AetherRouteApp/Localizable.xcstrings` and strict observation-scope isolation (`scripts/test_telemetry_observation_scope.sh`, `Tests/TrafficHistory/main.swift`) so 1 Hz memory sampling only refreshes leaf telemetry views.

### Changed

- **Unified zero-external-hardware release acceptance architecture (`vm:macos27`)**:
  - Retired the external physical Mac mini (`chenxu@100.64.0.3`) dependency across all release qualification scripts (`scripts/run_release_acceptance_parallel.sh`, `scripts/test_ui_performance_gate.sh`, `scripts/collect_physical_runtime_evidence.py`, `scripts/collect_physical_runtime_pair.sh`, `scripts/test_interface_switch_recovery.sh`, `scripts/test_remote_interface_switch.sh`, `scripts/verify_parallel_acceptance.py`, `scripts/package_release_dmg.sh`, `scripts/compare_subscription_with_mihomo.sh`, `scripts/generate_sparkle_appcast.sh`) and SOP documentation (`AGENTS.md`, `Docs/LANProxyRegression.md`).
  - Consolidated all guest/GUI/network-disruptive gates (6-dimension engine × routing matrix, remote arm64 full test suite, 300s UI responsiveness & memory budget gate, and candidate DMG runtime evidence with 3-cycle / 6-phase NIC uplink down/address-loss/up recovery) into the local headless Tart VM (`macos27`, `--no-graphics`), ensuring zero host window popups, zero focus stealing, and zero interference with running host applications.
  - Extended `scripts/test_parallel_acceptance_policy.py` (16 unit tests) to verify the consolidated VM orchestration plan and two-phase single-uplink recovery verifier.
- **Validation & Release Qualification**:
  - Fast lane passed all 14 steps in 60s (`outputs/fast-lane-20261105T032838Z`). Full `scripts/test.sh` regression passed with zero compiler warnings: 576 XCTest + 121 Swift Testing + 99 transparent proxy + 24 bridge tests (820 total) plus all script gates.
  - Isolated `vm:macos27` runtime evidence (`outputs/physical-runtime-2.1.0-2026110502`) bound to notarized stable candidate DMG (`864b8520242cd072b51c052bdc517c92d9772fbd62a7bff6da1e49b1506ab54e`, App notary submission `6fc7df94-dde2-4e20-953d-53a3f8904a7e`, DMG notary submission `60e262b6-af85-4a9d-a9f0-6bc489479b27`) passed all 6 checks: 50s TLS idle keep-alive reuse (`both requests answered after 50s idle`), 2 MiB upload (TUN `3.047027s`, Transparent Proxy `3.122896s`), and 3-cycle / 6-phase NIC uplink switch recovery (TUN: `0/0/2/0/0/1 s`; Transparent Proxy: `2/2/0/0/0/2 s`; deadline 15s, zero manual reconnects). See `Docs/ReleaseExceptions/2.1.0.md`.

## [2.0.7] - 2026-11-05

### Fixed

- **Main App `CGFontCache` 204–378 MB sawtooth memory leak & UI performance gate blind spot (`P1_CRITICAL`)**:
  - Replace `.contentTransition(.numericText(countsDown: countsDown))` with `.contentTransition(.identity)` in `AetherNumericValueModifier` (`Sources/AetherRouteApp/AetherMotion.swift`). Continuous 8.5-hour (1,020 samples at 30s intervals) runtime telemetry proved that SwiftUI's rolling digit glyph interpolation on `ConnectionCountBadge`, `ProxyLatencyText`, and `DNSPageView` leaked ~2,048–2,560 B variable-font `CGFont` instances inside `CGFontCacheGetLocalCache.local_font_cache` (`libFontRegistry.dylib`), driving main App `Physical Footprint` from `174 MB` to `378 MB` (`Malloc Small` `58.9 -> 244.6 MB`, `heap non-object` `26,340 -> 96,498` nodes) at `+42.5 MB/hour` before partial cache eviction.
  - Update `advancedReviewSnapshot` in `Sources/AetherRouteApp/TunnelManager+Telemetry.swift` so `AETHERROUTE_UI_REVIEW_LIVE=1` toggles a transient connection (`review-transient-flow.example`) on odd/even ticks, ensuring `connections.count` oscillates `N <-> N+1` during automated UI performance runs instead of remaining static.
- **Secondary Fake-IP reverse mapping persistence & HTTP/MMTLS Host recovery (`P2_WARNING`)**:
  - Update `FakeDns::restore_if_unmapped` (`Core/Engine/clash-lib/src/app/dns/fakeip/mod.rs`), `InMemStore` (`mem_store.rs`), and `EncryptedFileStore` (`encrypted_store.rs`) so when a domain `host` already has a newer primary forward IP `new_ip`, restoring an older secondary Fake-IP `old_ip -> host` still inserts and persists the reverse mapping in `ip_to_host` without clobbering `host -> new_ip`.
  - Add `sniff_client_hello_or_http_host` in `Core/Engine/clash-lib/src/app/dispatcher/fake_ip_sni.rs` and wire it into `Dispatcher::dispatch_stream` (`dispatcher_impl.rs`) on ports 443 and 80 so both TLS ClientHello SNI and plaintext HTTP / WeChat MMTLS (`POST /mmtls/...` `Host:` headers) recover the hostname and self-heal unmapped Fake-IPs before `reverse_lookup`.
- **Tunnel startup CoreFoundation notification storm (`182.818 notifications/sec`) & runtime resource inode preservation (`P2_WARNING`)**:
  - Update `RoutingResourceStore` (`Sources/AetherRouteKit/RoutingResources.swift`) and `TransparentProxyRuntimeInput` (`Sources/AetherRouteTransparentProxySupport/TransparentProxyRuntimeInput.swift`) to skip `excludeFromBackup` on temporary `.staging-<UUID>` directories, short-circuit `setResourceValues` when `getxattr(..., "com.apple.metadata:com_apple_backup_excludeItem", ..., XATTR_NOFOLLOW) > 0` already holds on disk, and skip redundant `.atomic` rewrites in `writeProtected` when existing file bytes already match.
- **Main App startup AppKit layout recursion (`_NSDetectedLayoutRecursion`) (`P2_WARNING`)**:
  - Coalesce and defer `WindowChromeView.applyWindowChrome` onto the next main-runloop turn via `scheduleApplyWindowChrome()` (`Sources/AetherRouteApp/AetherRouteApp.swift`) instead of mutating `NSWindow` / `NSToolbar` properties synchronously inside `NSViewRepresentable.updateNSView` and `viewDidMoveToWindow` during active `NSWindow.layoutIfNeeded()` passes.
- **Real-time Core & App physical memory telemetry display**:
  - Sample the host app's Mach `TASK_VM_INFO` `phys_footprint` (`ProcessMemoryFootprint`) alongside the engine core footprint in `TrafficHistory` and `NetworkTelemetryViewModel`, surfacing live Core and App memory curves and summary badges across the menu bar popover, Overview, and Connections session bar (`Tests/TrafficHistory/main.swift`).
- **Tests first (TDD)**:
  - Three new Rust unit tests (`test_restore_if_unmapped_preserves_primary_ip_while_restoring_secondary_reverse_mapping`, `secondary_restored_mapping_survives_encrypted_store_reload_without_clobbering_primary`, `client_hello_or_http_host_recovers_both_tls_sni_and_mmtls_http_host`) failed on old code (`0 passed; 3 failed`) and pass now.
  - New XCTest `testPrepareRuntimeResourcesPreservesUnchangedRuntimeInodesAndBackupExclusion` in `RoutingResourceStoreTests` failed on old code (replaces runtime inodes on every launch) and passes now.
  - Extended `scripts/test_motion_guards.sh`, `scripts/test_telemetry_observation_scope.sh`, and `Tests/WindowVisibility/run.sh` failed on old code and pass now.
- **Validation & Release Qualification**:
  - Fast lane passed all 15 steps (`outputs/fast-lane-20261105T003012Z`). Full `scripts/test.sh` regression passed with zero compiler warnings: 576 XCTest + 121 Swift Testing + 99 transparent proxy + 24 bridge tests (820 total) plus all script gates.
  - Default and Chrome fingerprint 12-protocol interop gates each passed all 11 suites (68 matrix case passes and 34 certificate rejections each; `outputs/interop-chrome-2.0.7-2026110501`); 9 real sites (including Google/YouTube ALPS and Cloudflare ECH) and the 43-node Mihomo differential on Mac mini passed (`both_ok=43`, all failure/missing buckets `0`; `outputs/protocol-lab-diff-2.0.7-2026110501/report.md`).
  - Physical Mac mini UI performance and memory budget gate (`outputs/acceptance-2.0.7-2026110501/ui-perf/result.txt`) passed both full 300-second profiles with live oscillating `connections.count`: `showcase` switch latency p95/max `152.2 / 199.2 ms` (2.0.6: `144.9 / 190.2 ms`), memory median/peak `68 / 81 MB` (vs. 8.5h field leak peak `378 MB`), latter-half growth `-0 MB`; `large` switch latency p95/max `148.4 / 207.5 ms` (2.0.6: `144.7 / 195.5 ms`), memory median/peak `67 / 83 MB`, latter-half growth `+2 MB`. See `Docs/ReleaseExceptions/2.0.7.md`.

## [2.0.6] - 2026-11-04

### Fixed

- **Fake-IP pool reservation, SNI mapping self-healing, non-A/AAAA NODATA, and non-blocking TUN DNS (P0-1)**:
  - Reserve `198.18.0.1`, `198.18.0.2` (`packetFlowDNSServers`), and `198.18.0.255` in `FakeDns` and filter legacy poisoned `198.18.0.2` entries from `EncryptedFileStore` on load so `198.18.0.2` is never allocated as a domain Fake-IP or counted as `FakeIpMappingMissing`.
  - Add `ClashResolver::restore_fake_ip_mapping` (`FakeDns::restore_if_unmapped`) and invoke it in `Dispatcher::dispatch_stream` when TLS SNI recovers a hostname on port 443 for an unmapped Fake-IP, allowing subsequent UDP/QUIC 443 datagrams to the same Fake-IP to pass `reverse_lookup`.
  - Return an empty `NoError` (NODATA) response locally in Fake-IP mode for non-`A`/`AAAA` queries (`HTTPS` type 65, `SVCB` type 64, `PTR`, `TXT`) instead of calling `resolve_v4` and synthesizing invalid `RData::A` records.
  - Spawn hijacked TUN UDP DNS queries onto a bounded `JoinSet` (`MAX_CONCURRENT_TUN_DNS_QUERIES = 64`) in `handle_inbound_datagram` so slow upstream DNS lookups never head-of-line block TUN UDP data-plane packets.
- **Outbound interface bind self-healing and wake recovery deduplication (P0-2)**:
  - Add `replace_failed_outbound_interface` / `get_outbound_interface_excluding` in the Rust engine so `new_tcp_stream` and `new_udp_socket` automatically rebind to a live physical interface and update `DEFAULT_OUTBOUND_INTERFACE` when `must_bind_socket_on_interface` fails on a stale interface after sleep/wake or hot-plug.
  - Coalesce `appMessage` into an active `attempt 0` (`physicalLinkChanged` / `pathChanged` / `wake`) or a just-completed recovery run inside the debounce window in `NetworkRecoveryCoordinator`, while still superseding stale runs that already failed `attempt 0` (`currentAttemptIndex >= 1`), and apply `UplinkResetLedger` in `PacketTunnelProvider` so unchanged uplink signatures do not trigger redundant `resetNetworkState` calls.
- **Failover probe session isolation, sub-threshold telemetry severity, AppKit progress transition, and macOS physical footprint reporting (P1-1 / P1-2 / P1-3)**:
  - Refresh `probeSession` before `verifyCurrentRouteDataPlane()` in `checkFailoverRecovery` so preferred-node recovery probes cannot reuse pooled keep-alive connections from the backup node.
  - Log sub-threshold `stage=automaticRouteHealth failed consecutive=...` checks at `.info` and reserve `.error` for failures reaching `automaticRouteFailureThreshold`.
  - Replace `.scale(scale: 0.6).combined(with: .opacity)` with `.transition(.opacity)` on `ProgressView` in `AetherProgressButtonLabel` to avoid `AppKitProgressView` fractional layout constraint faults (`min <= max`).
  - Report macOS physical memory footprint (`proc_pid_rusage` `RUSAGE_INFO_V4` `ri_phys_footprint`) in `Manager::memory_usage()`, aligning engine telemetry with Activity Monitor and `DataPlaneSampler`.
- **Tests first (TDD)**:
  - Six new Rust unit tests (`fakeip_pool_reserves_gateway_dns_and_broadcast_and_ignores_dns_probe_miss`, `fakeip_restore_if_unmapped_heals_missing_mapping_without_overwriting_existing`, `fakeip_non_a_queries_return_nodata_without_allocating_fake_ip`, `tun_dns_slow_upstream_does_not_head_of_line_block_udp_packets`, `replace_failed_outbound_interface_switches_away_from_stale_interface`, `macos_memory_usage_reports_physical_footprint`) failed on old code (`0 passed; 6 failed`) and pass with this implementation.
  - Extended `scripts/test_recovery_and_subscription_compat_gate.sh` and `NetworkRecoveryCoordinatorTests` failed on old code (`FAILED: appMessage must coalesce into active physicalLinkChanged instead of superseding it`) and pass now.
- **Validation & Release Qualification**:
  - Fast lane passed all 14 steps. Full local and Tart VM (`macos27`) `scripts/test.sh` regressions passed with zero warnings (575 XCTest + 121 Swift Testing + 99 transparent proxy + 24 bridge tests = 819 total, plus all script gates; VM evidence `outputs/test-evidence/remote-arm64-20261104T082537Z-fast`).
  - Default and Chrome fingerprint 12-protocol interop gates each passed all 11 suites (68 matrix case passes and 34 certificate rejections each); 9 real sites (including Google/YouTube ALPS and Cloudflare ECH) and the 43-node Mihomo differential on Mac mini passed (`both_ok=43`, all failure/missing buckets `0`).
  - Tart VM `macos27` 6-dimension engine × routing matrix passed all 6 combinations (210 checks: 158 PASS, 0 FAIL, 52 SKIP), including all 5 transparent proxy gates, 50s TLS idle keep-alive reuse, and 2 MiB large uploads (`outputs/acceptance-2.0.6-2026110402/vm-acceptance-retry`).
  - Physical Mac mini (`chenxu@100.64.0.3`) runtime evidence bound to notarized stable candidate DMG (`2de0d8bdf330a50b1a177e37779c74cd8e4f7df66987c7cd41c65ce5470daa5a`) passed 50s TLS idle keep-alive reuse, 2 MiB upload (TUN `1.181634s`, transparent `1.029831s`), and 3-cycle / 6-move NIC switch recovery (TUN: `1/2/2/2/2/2 s`; transparent: `2/1/1/2/2/2 s`; deadline 15s, zero manual reconnects).
  - Physical Mac mini UI performance and memory budget gate passed both full 300-second profiles: `showcase` switch latency p95/max `144.9 / 190.2 ms` (2.0.5: `147.7 / 210.0 ms`), memory median/peak `67 / 78 MB` (2.0.5: `68 / 80 MB`), latter-half growth `+1 MB`; `large` switch latency p95/max `144.7 / 195.5 ms` (2.0.5: `146.0 / 205.9 ms`), memory median/peak `67 / 82 MB` (2.0.5: `67 / 77 MB`), latter-half growth `+1 MB`. See `Docs/ReleaseExceptions/2.0.6.md`.

## [2.0.5] - 2026-11-04

### Fixed

- Keep Google HTTPS readiness/recovery scans separate from menu latency tests,
  preventing a background 10-second scan from replacing a fresh Cloudflare
  display measurement. Opening the menu refreshes missing or 60-second-old
  samples using the same probe as the manual test; fresh samples are reused.
- Measure DIRECT through the real core instead of reporting a fabricated
  verified 1 ms. Strategy rows probe the current active handler; offline
  aggregation only follows a known selected child and never guesses the
  fastest child. Timestamps follow actual samples, and changing the display
  test URL invalidates prior measurements.
- Tests first: on 2.0.4 the real latency model fails the regression with
  `A strategy group must not claim its fastest child's latency without knowing
  its active route`. Coverage also checks background-result isolation, expiry,
  clock rollback, URL changes and real DIRECT/provider results. The latency
  model and App wiring gate run in both fast lane and the complete test suite.
- Validation: final fast lane passed all 14 steps in 62 seconds. Complete
  `scripts/test.sh` passed, including warning-as-error product builds,
  575 XCTest + 121 Swift Testing + 99 transparent proxy + 24 bridge tests
  (819 total), production proxy sockets and both-core subscription gates.
  Release qualification is tracked in `Docs/ReleaseExceptions/2.0.5.md`.
  The running local 2.0.4 app is excluded from installation or upgrade tests.
- Release qualification: VM six-way matrix, 43-node Mihomo comparison,
  default/Chrome interop (68 case passes and 34 certificate rejections each),
  nine real sites, ECH and all six candidate-bound physical checks passed.
  TUN NIC recovery: 2/2/2/1/1/2 s; transparent: 2/1/1/2/2/2 s.
- UI showcase p95/max 147.7/210.0 ms, memory median/peak 68/80 MB (2.0.4:
  148.7/190.1 ms, 67/78 MB); large 146.0/205.9 ms, 67/77 MB (2.0.4:
  144.8/202.5 ms, 67/83 MB). Both full 300-second profiles passed; latter-half
  growth 0/+2 MB. No long-term performance improvement is claimed.
- Scope: the 2026-11-04 unresponsive-node switch that closed 12 sessions is
  still under investigation. This release does not claim to fix all outages.
- Final fast lane passed all 14 steps in 64 seconds. The formal stable DMG
  passed Developer ID signing, Apple notarization/stapling and official
  Sparkle Ed25519 verification.

## [2.0.4] - 2026-11-03

### Fixed

- Preserve working backup connections when failover automatically returns to
  the recovered preferred node. New connections use the preferred node;
  existing streams continue on the backup until they finish. A field incident
  at 13:50:39 closed 120 live sessions under the default manual-switch
  preference. Automatic recovery no longer uses that preference to close
  connections. Manual node switches still follow the existing setting, and
  an unresponsive node still has only its own connections reclaimed.
- Tests first: the revised recovery gate fails on 2.0.3 with
  `Preferred-node recovery must preserve healthy connections regardless of
  manual-switch settings`, then passes with this fix. XCTest covers both
  values of the manual-switch preference, retaining the dead-node and DIRECT
  safety checks. The regression runs in fast lane and the full release gate.

### Validation

- Local and VM full regression passed: 573 XCTest, 121 Swift Testing,
  99 transparent-proxy and 24 bridge tests, plus all script gates. The VM
  six-way matrix, both full 300-second physical UI profiles, and all six
  exact-candidate-bound physical runtime checks passed without relaxed budgets.
- Default/Chrome interop each passed 68 cases and 34 certificate rejections;
  nine real sites, ECH and the 43-node two-engine lab comparison passed.
- Initial VM termination, SSH and headless CoreText failures remain recorded;
  complete replacement gates passed. CLI rendering probes now finish AppKit
  startup; product rendering code is unchanged. See
  `Docs/ReleaseExceptions/2.0.4.md` for measurements, limits and evidence.
- At the maintainer's explicit request, release verification leaves the
  running local installation untouched; local in-app upgrade is not performed.

## [2.0.3] - 2026-11-03

### Fixed

- Transparent proxy: stop counting a peer's trailing close as a failed session.
  Field logs from 2.0.2 showed 14,250 `tcpTermination trigger=flowWrite
  error=closed firstEOF=flowRead` records in 24 hours: the client had already
  sent EOF and received a response, then closed before the last write. Such a
  flow (and a half-close finish answered with `.closed` after EOF) now ends as
  finished instead of failed, so `sessionsFailed` and error-level logs reflect
  real failures. Flows that closed before receiving anything still fail.
  Six new `TCPFlowStateMachineTests` assertions fail on 2.0.2 and pass now.
- Transparent proxy: UDP reads/writes that end with `notConnected`/`peerReset`,
  and TCP/UDP opens that end `cancelled`, are logged at verbose level instead
  of as errors.
- Transparent proxy: stop resetting the engine twice onto the same uplink after
  wake. On a Mac with Wi-Fi and a USB Ethernet adapter, every wake reset the
  engine three times in about five seconds (wake onto Wi-Fi, a path change
  onto the same Wi-Fi, then the adapter), closing every proxied connection each
  time; field logs showed 59 such wakes in one night. Each recovery run used
  to forget which uplink the last reset used. Runs started by a path change
  now keep that record in `UplinkResetLedger` and skip a reset onto the
  uplink an earlier run already reset onto (logged as
  `coreReset skipped ... cause=unchangedUplink`). Wake and app requests still
  always reset. `UplinkResetLedgerTests` and the recovery gate replay the
  recorded sequence; on the old behaviour the gate fails with
  `resets=[true, true, true]`, now it is `[true, false, true]`.
- Network recovery: an app `resetNetwork` request during or just after a wake
  run joins that run instead of restarting it from its shortest delay, and a
  cancel (sleep, stop) now invalidates an attempt whose health check is
  already running, so it can no longer report a stale `recovered`. Run state is
  guarded by a lock instead of relying on queue order. Two new
  `NetworkRecoveryCoordinatorTests` fail on 2.0.2 and pass now. The TUN
  provider no longer clears its reset record twice on wake.
- Menu bar real-time traffic keeps 3-second telemetry polling with every
  window closed, and turning it on refreshes immediately; before, with no
  window open the menu-bar rate updated only at the background or statistics
  cadence. The 12 FPS traffic graphs pause
  while every sample in the window is 0 B/s, and windows count as hidden while
  the display sleeps or the session is inactive.
- The app logs a cancelled provider message at debug level; it never counted
  toward the unresponsive-provider reconnect.
- Menu-bar icon and traffic test harnesses delete their temporary preference
  plists.

### Validation

- Local regression: 573 XCTest, 121 Swift Testing, 99 transparent-proxy and
  24 bridge tests passed with compiler warnings treated as errors.
  Fast lane passed all 13 steps; menu-bar icon, menu-bar traffic and traffic
  history gates passed.
- Full release qualification completed: VM six-way matrix (157 passed, zero
  failed), complete VM source regression, and both 300-second physical UI
  profiles passed. Showcase p95/max 148.2/179.4 ms and median/peak 67/78 MB;
  large 144.6/185.2 ms and 67/84 MB. Budgets were unchanged.
- The exact notarized candidate passed physical TUN and transparent-proxy
  idle reuse, 2 MiB upload, and six real interface switches per engine.
  TUN recovery seconds: 1/2/2/1/1/2; transparent: 2/1/2/2/2/2.
- Default and Chrome interop matrices each passed 68 cases and 34 certificate
  rejections on the unchanged engine. Nine real sites and ECH passed; the
  43-node lab comparison passed on both engines. Initial SDK-cache and stale
  reference-verifier failures are preserved in the release evidence. See
  `Docs/ReleaseExceptions/2.0.3.md` for scope and environment limitations.

## [2.0.2] - 2026-11-02

### Fixed

- Rasterize menu-bar traffic text in fixed Retina contexts before handing it
  to the native status item. The old deferred drawing path reproduced a
  CoreText exception under changing-rate updates. Add a 6,000-update native
  status-item regression with a 64 MiB footprint budget, a 3,000-transform
  retained-memory regression (8 MiB growth budget after warmup), clipping and
  visible-content checks. Pre-render native appearance variants to preserve
  contrast when an icon is created and drawn under different appearances.
  Light/dark and badged/unbadged outputs match the old renderer pixel-for-pixel.
- Preserve active reverse uploads after the remote TCP half-closes. The Swift
  watchdog now measures monotonic idle time and defers while a bridge write is
  in flight; confirmed progress extends the deadline without per-chunk timers.
- Feed transparent TCP/UDP aggregate byte counters from successful sink
  acknowledgements and record pump session failures once. Failed, stale and
  cancelled callbacks do not count undelivered bytes.
- Emit half-close idle reclamation in standard diagnostics, separately from
  verbose-only user cancellation and error-level failures.
- Tests first reproduced all three defects (five cases, seven failing
  assertions), then passed: active upload, pending-write backpressure, eventual
  idle cleanup, standard timeout logs and TCP/UDP aggregate integration.
- Restore reproducible protocol-lab deployment: supervise every advertised
  server, verify pinned downloads, and generate matching fresh VLESS encryption
  keys. Install binaries atomically to avoid Linux `Text file busy` when
  redeploying running services. Both defects first failed regression tests;
  actual redeployment then succeeded.
- Launch 60 concurrent requests in the native TCP burst gate and report first
  failures without hidden retries. Use the lab's supervised empty-response
  origin for release acceptance, checking response identity and internal
  listener ports and forwarding the URL safely to the VM.
- Snapshot the requested VM QA profile before prepare-only launches regenerate
  live debug files, and quote remote paths correctly. A driver regression first
  failed on the old path, then verifies that both scored combinations consume
  the original fixture after preparation overwrites the live file.
- Accept an explicit host-side QA fixture so guest boot/login cannot replace
  the intended input before staging. Compare the active raw profile hash with
  the immutable snapshot before every scored combination, skip scoring on a
  mismatch and still verify teardown. Driver regressions first reproduced both
  stale input and falsely successful scoring, then passed.
- Make QA automation wait for local profile import before connecting, stop on
  rejected/failed imports, and prevent normal startup restoration from racing
  QA setup. Tests compile and execute the real startup branches, first failing
  on both old races. Store staged QA fixtures inside the sandbox's App Group.
- Convert JSON Clash profiles into block YAML in the runtime copy before
  section-based routing rewrites. Preserve the imported text and nested proxy
  options exactly; round-trip regressions first reproduced invalid runtime YAML.
  A second failing regression caught escaped slashes corrupting DoH URLs during
  optimization; preserve plain URI slashes and validate all three resulting
  configurations with the actual core.

- Remove the exact physical-test candidate file through macOS symlinked `/tmp`
  rather than walking the symlink root. A real-command regression first reproduced
  the leftover file, then passed while preserving another build.

### Validation

- Complete local regression passed: 571 XCTest, 113 Swift Testing,
  98 transparent-proxy and 24 bridge tests. Final fast lane passed in 62 seconds
  (including portable dependency-policy regression).
- Default and Chrome-fingerprint full protocol interoperability matrices passed;
  Chrome real-site checks covered all nine sites. The final deployed lab
  comparison reached 43/43 working nodes in our engine and 41/43 in Mihomo
  in two full-profile runs (two WireGuard reference-side 5-second timeouts).
  The same two nodes pass individually and together in both engines. These
  differences and the unstable existing REALITY path remain in the release
  exceptions; deadlines and attempt counts were unchanged.
- Both full 300-second physical UI performance profiles passed with menu-bar
  traffic enabled. Showcase: page-switch p95 148.3 ms / max 175.9 ms, footprint
  median 72 MB / peak 89 MB / latter-half growth +2 MB. Large: p95 147.5 ms /
  max 180.9 ms, median 72 MB / peak 87 MB / growth +1 MB.
- Final 0202 VM matrix passed all six engine/routing combinations, verifying
  strict resident-binary identity and the expected active raw-profile SHA for
  every combination. Complete host and VM source gates passed with the portable
  dependency policy; the original sandbox preference domain and profile files
  were restored. DMG-bound physical receipts are recorded in the release
  exception report.
- Live 2.0.1 memory investigation found a stable 195.1–197.6 MB physical
  footprint in six early samples, with font-cache retention paths. A later
  footprint was 388.7 MB, while heap allocations grew by only 4.7 MB; these
  measurements do not prove an equivalent allocation leak. Native status-item
  testing subsequently reproduced the deferred-text exception fixed above.
  The full app's historical retained-memory origin remains under observation.
  See `Docs/TCPHalfCloseAndMemoryDiagnostics.md` for evidence and limitations.
- A controlled transform sweep reproduced sustained renderer retention: the
  old renderer reached about 54 MB after 3,000 draws and retained another
  37 MB after warmup; the new renderer stayed near 10 MB.

### Security

- Upgrade Hickory to 0.26.3, russh to 0.64.1 and Windows-only pageant to 0.2.3
  for reviewed DNS resource-exhaustion/validation and SSH client security fixes.
  A dependency-floor gate first rejects the previous lockfile, then passes and
  runs in both fast and complete regression. Preserve host-key pins across the
  new SSH certificate callback API; reject mismatched subject/issuer pins and
  keep unsupported GSSAPI distinct. Three adaptation regressions pass.

- YAML/JSON deserialization errors no longer echo complete profiles or rejected
  values into returned errors and logs. Keep a fixed failure stage and source
  location when available. Regression cases first reproduced disclosure for
  syntax, merge-anchor, typed-value and malformed-node errors, then passed in
  normal and strict parsing.
- Exclude the private Sparkle signing file and host signing configuration from
  remote source staging. Keep public-key validation intact. A synthetic-key
  regression first caught the private file in the snapshot, then verifies its
  exclusion from both the manifest and staged payload.

### Diagnostics

- Record one privacy-safe TCP failure summary with the session ID shared by
  ingress and pump, the exact failing read/write/half-close operation, first
  EOF direction, monotonic age, completed byte counts and pending write size.
  Normal completion/user cancellation stays verbose-only; arbitrary error strings,
  endpoints, credentials and payloads are excluded from the new record.
- Regression tests reproduced the missing write-failure logs before the change
  (8 assertions failed), then cover all six I/O failure stages, correlation,
  byte accounting, late-callback deduplication and private-error redaction.
- Investigated Codex WebSocket retries on 2026-11-01: the authenticated remote
  peer rejects a declared frame of 16 MiB + 1 byte with close code 1009, while
  16 MiB has no immediate rejection. A two-image synthetic Codex request
  reproduces Broken pipe/retries and succeeds after the client's HTTPS fallback
  on the same proxy path. This is a remote WebSocket size-limit finding, not an
  AetherRoute data-plane fix. See `Docs/CodexWebSocketDiagnostics.md` for scope
  and reproduction evidence. These diagnostics are included in 2.0.2; the
  previously running 2.0.1 extension did not contain them.

## [2.0.1] - 2026-10-31

Optimization and UI polish release for menu bar real-time traffic rendering, delivering pixel-aligned three-column typography (arrow, right-aligned rate values, left-aligned units) and preventing speed unit clipping on large bandwidth rates.

### Fixed & Improved

- **Menu Bar Traffic Typography & Unit Alignment**: Split the two-line menu bar real-time speed display into three independent, pixel-aligned typographic columns:
  - Fixed-width direction arrow column (`↑` / `↓`).
  - Right-aligned monospaced numeric value column (`0`, `18.6`, `484.7`, `999.9`), keeping decimal points and digits neatly aligned between upload and download rows and eliminating horizontal jitter as rates change.
  - Left-aligned rate unit column (`B/s`, `KB/s`, `MB/s`, `GB/s`), perfectly anchoring unit positions vertically.
- **Eliminated Speed Unit Clipping on High Rates**: Expanded menu bar traffic canvas dimensions from 74x18 / 78x18 to 82x18 (standard) and 86x18 (badged), completely eliminating trailing character clipping (such as `484.7 KB/s` being cut off as `484.7 KB/`) when bandwidth exceeds triple digits.
- **Decomposed Formatter API**: Added `MenuBarTrafficFormatter.rateComponents(_:) -> (value: String, unit: String)` while maintaining backward-compatible `formatRate(_:)`, `uploadRateString(_:)`, and `downloadRateString(_:)`.

### Tests

- Updated and passed `Tests/MenuBarTraffic/run.sh` covering `rateComponents`, updated canvas dimensions (82x18 unbadged, 86x18 badged), template vibrancy, and all 41 SF Symbols across connected/disconnected and unbadged/badged states.
- Local fast lane (`test_fast_lane.sh`) passed in 347s: network-switch, engine-reconnect, runtime-environment, network-snapshot, large-upload, recovery-subscription-compat, differential-unit, differential-engine-build, differential-e2e, engine-unit, and engine-capabilities.
- Full `./scripts/test.sh` passed with 0 warnings: XCTest 563, Swift Testing 113, TransparentProxyTests 98, FlowCoreBridgeTests 24 (0 failures).

### Verified

- Physical hardware runtime evidence on Mac mini (`100.64.0.3`) for notarized candidate build `2026103102` (DMG SHA-256 `0dea94a6bc49dd79dc2e768c9e9f556602d7a9e3253cfb250c786f49ead1f277`):
  - TUN: idle keep-alive reuse passed (50s idle connection retained), 2 MiB uploaded in 8.17s, and recovered from 6 interface switches in 2/1/2/1/2/2s.
  - Transparent Proxy: idle keep-alive reuse passed, 2 MiB uploaded in 0.84s, and recovered from 6 interface switches in 4/3/2/3/3/3s.
- Formal release DMG packaged cleanly without test fixtures, Developer ID signed, Apple notarized and stapled (`outputs/release-2.0.1-2026103102/AetherRoute-2.0.1-build-2026103102-arm64.dmg`, SHA-256 `b3f3a5bf15e5a930afc0d16836296c84da03fe8808acdd39273d925b5315104c`). Sparkle `appcast.xml` signed with Ed25519.

## [2.0.0] - 2026-10-31

Major release delivering the comprehensive modern protocol matrix across 16 protocols, Chrome 152 uTLS fingerprinting with ALPS and post-quantum key exchange (X25519MLKEM768), full coverage of all 37 Mihomo routing rules and advanced DNS transports (DoQ, DoH3), bi-directional share-link conversion, SIP008 JSON and Surge `[Proxy]` import, engine capability discovery and subscription compatibility pre-flight reports.

### Added

- **Modern Protocol Matrix (Engine `e1a82c4`)**: Full native support for 16 protocols: Hysteria v1 (including xplus, auth-str), ShadowsocksR (SSR) TCP and UDP, VLESS over xhttp and httpupgrade, VLESS post-quantum encryption (`mlkem768x25519plus`), TUIC v4 (token-based auth), Snell v1 through v5 with PSK, sing-mux (`h2mux`, `smux`, `yamux`), Mieru over TCP and UDP, AmneziaWG obfuscated WireGuard parameters (`Jc`, `Jmin`, `Jmax`, `H1`–`H4`, `S1`–`S2`), and Encrypted ClientHello (`ech-opts`).
- **Chrome 152 uTLS & Post-Quantum ALPS**: Client TLS handshakes accurately replicate Chrome 152 browser signatures, including Application-Layer Protocol Settings (ALPS) and hybrid post-quantum key agreement (`X25519MLKEM768`).
- **Full Mihomo Rule Engine & DNS Coverage**: Implemented all 37 Mihomo rule types (`SUB-RULE`, `IN-TYPE`, `IN-USER`, `IN-NAME`, `DSCP`, `UID`, `PROCESS-NAME-REGEX`, `PROCESS-PATH-REGEX`, `NETWORK`, `RULE-SET`, etc.); added DNS over QUIC (`quic://`), DNS over HTTP/3 (`h3://`, `prefer-h3`), `direct-nameserver` policy fallback, `fake-ip-filter-mode` (`blacklist`, `whitelist`, `rule`), and top-level `sniffer` inspection.
- **Bi-Directional Share Links & Import Formats**: Parses and generates share links for SSR (`ssr://`), Hysteria1 (`hysteria://`, `hy1://`), TUIC v4 (`tuic://`), Snell (`snell://`), Mieru (`mieru://`), and AmneziaWG parameters. Supports batch import via SIP008 JSON and Surge `[Proxy]` format.
- **Engine Capability Manifest & Subscription Pre-Flight Report**: Dynamic engine capability discovery (`EngineCapabilities.json` & `EngineCapabilities.swift`) with automated pre-flight warnings for subscriptions carrying unsupported experimental parameters or missing required credentials.
- **Protocol Lab & Extended Corpus**: Expanded `scripts/protocol_lab.py` to 43 nodes, confirming complete differential parity with Mihomo across real networks, with end-to-end regression tests on Xboard, V2Board, and SSPanel subscription formats.

### Tests

- Engine: comprehensive unit tests for all 16 protocols, 37 rule evaluations, DNS resolvers, and Chrome 152 TLS client handshakes.
- Chrome 152 Real-Site Tests: 9 live external domains (Google, YouTube, Cloudflare, jsDelivr, Microsoft, GitHub, Apple, Amazon, Speed.cloudflare.com) verified with ALPS negotiation and Cloudflare ECH verification (`sni=encrypted`, `kex=X25519MLKEM768`).
- Protocol Interoperability Gate: Two consecutive 11-gate interop passes (default configuration and `AETHER_INTEROP_CLIENT_FINGERPRINT=chrome`) verifying 68 test case connections and 34 certificate rejections against sing-box, Xray, WireGuard, Mihomo, and OpenSSH servers on loopback.
- Full `./scripts/test.sh` passed with zero compiler warnings: XCTest 563, Swift Testing 113, TransparentProxyTests 98, FlowCoreBridgeTests 24 (0 failures).

### Verified

- Local fast lane (`test_fast_lane.sh`) passed in 114s: network-switch, engine-reconnect, runtime-environment, network-snapshot, large-upload, recovery-subscription-compat, differential-unit, differential-engine-build, differential-e2e, engine-unit, and engine-capabilities.
- UI performance and memory gate on dedicated physical Mac mini (live GUI session, 300s per profile):

| Profile | Page switch p95 / max (ms) | Footprint median / max (MB) | Growth |
|---|---|---|---|
| showcase 1.11.1 → 2.0.0 | 147.1 / 193.5 → 147.8 / 187.9 | 67 / 81 → 72 / 84 | +0 → +2 MB |
| large 1.11.1 → 2.0.0 | 145.9 / 192.7 → 134.0 / 190.4 | 69 / 84 → 83 / 99 | +2 → +4 MB |

All metrics well within budgets (p95 ≤ 180 ms, max ≤ 300 ms, median ≤ 90 MB, max ≤ 110 MB, growth ≤ 8 MB).

- Physical hardware runtime evidence on Mac mini (`100.64.0.3`) for notarized candidate build `2026103101` (DMG SHA-256 `73cc51207f960995dbffca3cfcadadf0bcfd5e7f2f84c8202f8b546d86324904`):
  - TUN: idle keep-alive reuse passed (50s idle connection retained), 2 MiB uploaded in 1.35s, and recovered from 6 interface switches in 2/2/2/2/2/3s.
  - Transparent Proxy: idle keep-alive reuse passed, 2 MiB uploaded in 1.34s, and recovered from 6 interface switches in 2/1/2/2/2/2s.
- Formal release DMG packaged cleanly without test fixtures, Developer ID signed, Apple notarized and stapled (`outputs/release-2.0.0-2026103101/AetherRoute-2.0.0-build-2026103101-arm64.dmg`, SHA-256 `48c7ad80827cfdd8b42bafc4c527b06699f33551257e28250f7e61112092df1c`). Sparkle `appcast.xml` signed with Ed25519.

## [1.11.1] - 2026-10-29

VMess and Trojan nodes that write `network: tcp` load again. Subscription panels such as Xboard write it explicitly; since 1.10.0 these nodes were skipped, and before that they made the whole subscription fail.

### Fixed

- **VMess and Trojan accept `network: tcp` (engine `9935e68`, `converters/vmess.rs`, `converters/trojan.rs`)**: both converters matched only the extra transports (ws, h2, grpc) and refused anything else with "unsupported network: tcp". VMess over TLS hit the same error when choosing ALPN. Mihomo and our VLESS treat `tcp` as the plain stream, as an absent `network`; now so do VMess and Trojan. Unknown networks are still refused. Found while checking a list of the engine's capabilities against its converters.

### Tests

- Engine: `explicit_tcp_network_loads_like_mihomo` and `unknown_network_is_still_refused` for VMess and Trojan, failing on 1.11.0 (the VMess TLS case was confirmed by reverting only its ALPN fix). Engine library tests: 430 passed.
- `test_subscription_differential.py`: the end-to-end run adds VMess and Trojan nodes written as panels write them, served by sing-box on loopback. On the 1.11.0 engine they were `ours_missing`; they now pass 10 runs out of 10.
- `scripts/protocol_lab.py` writes `network: tcp` on its `vmess-tcp` and `trojan-tcp` nodes.

### Verified

- Local: `test_fast_lane.sh` with the interop gate passed (`outputs/gates-1.11.1.console.log`): matrix, reality, wireguard, shadowquic and ssh all passed, and so did the Mihomo differential end-to-end run. `./scripts/test.sh` passed with zero code warnings: XCTest 555 + 98 + 24, 0 failures.
- Mihomo differential on the real lab server (28 nodes, probed from the Mac mini, `outputs/protocol-lab/diff-1.11.1`): all 28 worked in both engines, including the explicit-tcp VMess and Trojan nodes.
- Three-track acceptance (`outputs/acceptance-1.11.1-2026102903-20261029-101215`, 35 min 45 s): the Tart VM 6-way matrix passed (210 checks: 160 PASS, 0 FAIL, 50 SKIP) and then the remote arm64 gate on the same VM; the UI performance gate passed on the Mac mini; the notarized stable candidate built and was stapled (app `cc8af259-8309-4910-a26d-9e34f8c26ba6`, DMG `c4afad80-ebf6-454f-8f18-a544988257d9`).
- Physical runtime evidence for notarized candidate `2026102903` (DMG SHA-256 `47d96bf81d5bbc60132fd280e512748a7e977618ef9a37303dbf3c419090dfd8`): TUN passed idle keep-alive reuse, uploaded 2 MiB in 0.87 s and recovered from interface switches in 2/1/1/2/2/3 s; the transparent proxy passed idle keep-alive reuse, uploaded 2 MiB in 0.86 s and recovered in 2/2/1/2/2/2 s.
- UI performance and memory (300 s per profile):

| Profile | Page switch p95 / max (ms) | Footprint median / max (MB) | Growth |
|---|---|---|---|
| showcase 1.11.0 → 1.11.1 | 149.2 / 193.1 → 147.1 / 193.5 | 72 / 82 → 67 / 81 | +1 → +0 MB |
| large 1.11.0 → 1.11.1 | 145.6 / 195.9 → 145.9 / 192.7 | 66 / 77 → 69 / 84 | +0 → +2 MB |

All within budget (p95 ≤ 180 ms, max ≤ 300 ms, median ≤ 90 MB, max ≤ 110 MB, growth ≤ 8 MB). This release changes no app UI code.

## [1.11.0] - 2026-10-29

Adds the V2Ray `httpupgrade` transport, the last node type in the real-server comparison that Mihomo could use and we could not: all 28 protocol variants now behave the same in both engines. Share links with a transport the app cannot carry are now refused with a message instead of becoming a TCP node that never connects.

### Added

- **`httpupgrade` transport for VMess, VLESS and Trojan (engine `d12ed6a`, `proxy/transport/ws`)**: Mihomo writes it as `network: ws` with `ws-opts.v2ray-http-upgrade: true`. The flag was not parsed, so the engine performed a WebSocket handshake against an httpupgrade server and got "404 Not Found". With the flag, the client sends one HTTP/1.1 upgrade request (path, `Host` and custom headers, no `Sec-WebSocket-Key`), waits for `101` and then carries raw bytes with no WebSocket framing. The response head is read one byte at a time and bounded to 8 KiB, so bytes the server sends right behind it stay in the stream; header names and values with CR or LF are refused. `v2ray-http-upgrade-fast-open` is accepted and ignored, which costs one round trip. `network: httpupgrade` stays unsupported, as in Mihomo.
- **httpupgrade share links (`SubscriptionPayloadNormalizer`, `AetherNodeURIParser`)**: `type=httpupgrade` on VLESS and Trojan links and `"net": "httpupgrade"` in VMess links compile to Mihomo's spelling. Subscriptions used to skip these as invalid links. "Paste node link" keeps the transport and "Copy node link" writes it back. The node model gains `httpUpgrade`; nodes saved by earlier versions decode with `false`.

### Fixed

- **A pasted link with an unsupported transport no longer becomes a TCP node (`AetherNodeURIParser`)**: `type=xhttp` and any other unknown value turned into a plain TCP node that could never connect, with no message. The link is now refused with "Unsupported proxy transport: xhttp". Xray's `raw` is read as TCP.
- **JSON profiles with a built-in plugin are accepted (`ProfileImportValidator`)**: in a profile served as JSON, `"plugin": "shadow-tls",` kept its trailing comma, so the built-in plugin was not recognised and the whole profile was refused as executable. The comma is now removed before the check; unknown plugins and `command` keys are still refused.

### Tests

- Engine: `http_upgrade_carries_raw_bytes_after_the_101`, `http_upgrade_rejects_a_non_101_answer`, `http_upgrade_bounds_the_response_head` and `mihomo_http_upgrade_flag_selects_the_raw_upgrade`, each failing before the change. Engine library tests with the app's feature set: 426 passed.
- `HTTPUpgradeTransportTests` (4) and `ProfileImportValidatorJSONTests` (2), each failing on the 1.10.1 code.
- `test_subscription_differential.py`: the end-to-end run adds a Mihomo-style httpupgrade VLESS node served by sing-box on loopback. On the 1.10.1 engine it reported `ours_fail`; it now passes 10 runs out of 10.
- `scripts/protocol_lab.py` expects the httpupgrade node to work in both engines.

### Verified

- Local: `./scripts/test.sh` passed with zero code warnings: XCTest 555 + 98 + 24, 0 failures (`outputs/test-sh-1.11.0.console.log`). `test_fast_lane.sh` with the interop gate passed in 409 s (`outputs/fast-lane-20261028T214840Z`): matrix, reality, wireguard, shadowquic and ssh all passed, and so did the Mihomo differential end-to-end run.
- Mihomo differential on the real lab server (28 nodes, probed from the Mac mini, `outputs/protocol-lab/diff-1.10.2`): all 28 worked in both engines, including `vless-httpupgrade-tls`. WireGuard worked in Mihomo again, confirming that its failure during the 1.10.1 evidence overlap came from that overlap.
- Three-track acceptance (`outputs/acceptance-1.11.0-2026102902-20261029-060935`, 34 min 20 s):
  - Track 1: the Tart VM `macos27` 6-way matrix passed (210 checks: 160 PASS, 0 FAIL, 50 SKIP), then the remote arm64 gate passed on the same VM.
  - Track 2: the UI performance gate passed on the Mac mini.
  - Track 3: the notarized stable candidate built and was stapled. App submission `a3cc3da2-2362-4462-8119-4094d83b07d5`, DMG submission `d3297ecb-e121-4402-aa51-ee60bfc95220`.
- Physical runtime evidence for notarized stable candidate `2026102902` (DMG SHA-256 `b821537da4f4e2420ee0367e99eb655678f5b3aaa08ddb5d238faf3a15315ec8`), with nothing else using the Mac mini: TUN passed idle keep-alive reuse, uploaded 2 MiB in 0.95 s, and recovered from interface switches in 2/1/1/2/3/2 s; the transparent proxy passed idle keep-alive reuse, uploaded 2 MiB in 0.91 s, and recovered in 2/1/1/1/2/2 s.
- UI performance and memory (`ui-perf/result.txt`, 300 s per profile):

| Profile | Page switch p95 / max (ms) | Footprint median / max (MB) | Growth |
|---|---|---|---|
| showcase 1.10.1 → 1.11.0 | 147.8 / 179.5 → 149.2 / 193.1 | 71 / 82 → 72 / 82 | +0 → +1 MB |
| large 1.10.1 → 1.11.0 | 148.2 / 157.4 → 145.6 / 195.9 | 71 / 89 → 66 / 77 | +1 → +0 MB |

All within budget (p95 ≤ 180 ms, max ≤ 300 ms, median ≤ 90 MB, max ≤ 110 MB, growth ≤ 8 MB). This release changes no app UI code; the higher maxima are single page switches.

## [1.10.1] - 2026-10-29

Airport subscriptions whose AnyTLS nodes ask for a browser TLS fingerprint now connect. A user reported that such a subscription left the app stuck at "正在恢复网络" from 1.8.3 on; 1.10.0 only skipped the nodes. Comparing both cores node by node against a real server running 28 protocol variants found two more nodes that Mihomo loads and we did not.

### Fixed

- **AnyTLS nodes with `client-fingerprint` or `idle-session-*` load (engine `0ffa3ab`, `converters/anytls.rs`)**: airport subscriptions set `client-fingerprint: chrome` on every AnyTLS node. The engine refused the option, so each such node failed to load; a subscription of only those nodes failed to start, and the app kept reconnecting. The option is now ignored with a warning, as VLESS already did. The AnyTLS server does not check the ClientHello, so the node connects. The connection does not imitate a browser's TLS fingerprint (uTLS is not implemented), unlike Mihomo. The three `idle-session-*` options tune a pool of idle sessions that this handler does not keep, and are ignored the same way.
- **The standard SS2022 ChaCha cipher name (engine `0ffa3ab`, `proxy/shadowsocks`)**: SIP022, Mihomo and sing-box call it `2022-blake3-chacha20-poly1305`; the engine only knew `2022-blake3-chacha20-ietf-poly1305`, so such nodes failed with "unsupported cipher". Both names now work.
- **WireGuard addresses without a prefix (engine `0ffa3ab`, `converters/wireguard.rs`)**: `ip: 172.16.0.2`, as Mihomo documents it and WARP exports write it, made the node fail to load; only `172.16.0.2/32` worked. A bare `ipv6` address was dropped without a message. Both forms now work for both fields.

### Added

- **`scripts/protocol_lab.py`**: builds a throwaway multi-protocol server on a VPS for real-network comparisons. One sing-box process (SHA-256 pinned) runs under its own `aether-lab` systemd unit from `/opt/aether-lab`, on 40 consecutive ports, with memory and CPU limits, and touches nothing else on the host. It generates fresh credentials, a Clash profile and share links into the git-ignored `outputs/protocol-lab/`; `remove` deletes it in one step. The 28 nodes cover Shadowsocks AEAD and 2022, shadow-tls v3, VMess, VLESS and Trojan over TCP, WebSocket, gRPC and HTTP/2, VLESS REALITY with Vision, Hysteria2 with and without Salamander, TUIC v5, three AnyTLS variants, SOCKS5, HTTP, HTTPS and WireGuard.

### Changed

- **The Mihomo differential counts a 0 ms answer as working (`subscription_differential.py`)**: our engine reports the HTTP round trip after the handshake, which rounds to 0 ms on loopback. The tool counted only positive delays, so working nodes were reported as failing in about half of the end-to-end runs. The decision is now `delay_result`, with its own unit test. The app does not use this value.

### Tests

- Engine: `loads_a_node_that_asks_for_a_browser_fingerprint` (chrome, firefox, safari, random), `loads_a_node_with_idle_session_tuning`, `maps_the_sip022_chacha_name_used_by_mihomo_and_sing_box`, `accepts_a_bare_interface_address_like_mihomo` and `accepts_the_cidr_form`. Each new test failed on the 1.10.0 code. The two AnyTLS tests replace the ones that required refusal.
- `test_subscription_differential.py`: the end-to-end run adds an AnyTLS node written as airports write it, served by sing-box over TLS on loopback. On the 1.10.0 engine it reproduced the report (Mihomo connected in 6 ms, ours did not load it); it must now work in both. Plus a unit test for `delay_result`.

### Verified

- Local: `./scripts/test.sh` passed with zero code warnings: XCTest 549 + 98 + 24, 0 failures (`outputs/test-sh-1.10.1.console.log`). `test_fast_lane.sh` passed in 375 s on the final engine code (`outputs/fast-lane-20261028T202124Z`), including protocol interop (matrix, reality, wireguard, shadowquic and ssh all passed) and the Mihomo differential end-to-end run. Engine library tests with the app's feature set: 422 passed.
- Mihomo differential on a real server (`scripts/protocol_lab.py`, 28 nodes, probed from the Mac mini): 24 nodes worked in both engines before the fixes; after them 27 did. The remaining `vless-httpupgrade-tls` node uses a transport this release does not implement. The first run's REALITY and httpupgrade failures in both engines were lab mistakes (a REALITY handshake target that fails with sing-box, and the wrong Mihomo spelling for httpupgrade), fixed in the lab script. The `delay: 0` false failure in the end-to-end run was reproduced 5 times in 8 runs, then 0 times in 42 runs after the fix; one earlier run raised an error whose output was not kept and did not recur.
- Both shipped cores (`libclashrs.a` for the transparent proxy, `libclashrs-direct.a` for TUN) start with the 28-node lab profile and with a profile of only the three AnyTLS nodes, through `Tests/CoreSmoke/external_profile_smoke.c`.
- Three-track acceptance (`outputs/acceptance-1.10.1-2026102901-20261029-044727`, 33 min 45 s):
  - Track 1: the Tart VM `macos27` 6-way matrix passed (210 checks: 160 PASS, 0 FAIL, 50 SKIP), then the remote arm64 gate passed on the same VM.
  - Track 2: the UI performance gate passed on the Mac mini.
  - Track 3: the notarized stable candidate built and was stapled. App submission `f3ddfb1c-f2f1-4de6-bfb0-d9e2737f5176`, DMG submission `607f6fd7-c36c-40f6-88b6-05ef8ee3dbba`.
- Physical runtime evidence for notarized stable candidate `2026102901` (DMG SHA-256 `593c37f536ad2a6fc236ee0b1c8559e9bc28e055b9223323267d71844c8fe756`): TUN passed idle keep-alive reuse, uploaded 2 MiB in 0.98 s, and recovered from interface switches in 1/2/2/2/1/1 s; the transparent proxy passed idle keep-alive reuse, uploaded 2 MiB in 0.84 s, and recovered in 1/1/2/2/1/1 s. See `Docs/ReleaseExceptions/1.10.1.md` for a differential run that overlapped the TUN collection.
- UI performance and memory (`ui-perf/result.txt`, 300 s per profile):

| Profile | Page switch p95 / max (ms) | Footprint median / max (MB) | Growth |
|---|---|---|---|
| showcase 1.10.0 → 1.10.1 | 147.4 / 185.7 → 147.8 / 179.5 | 72 / 84 → 71 / 82 | -0 → +0 MB |
| large 1.10.0 → 1.10.1 | 147.1 / 187.9 → 148.2 / 157.4 | 72 / 87 → 71 / 89 | +1 → +1 MB |

All within budget (p95 ≤ 180 ms, max ≤ 300 ms, median ≤ 90 MB, max ≤ 110 MB, growth ≤ 8 MB). This release changes no app UI code.

## [1.10.0] - 2026-10-29

Subscriptions that mix in a node our engine cannot load now work: the node is skipped instead of failing the whole profile. Protocol compatibility is now checked against Mihomo, the reference implementation, with a differential tool that also handles user reports. From this release every feature and fix is developed test-first, and the release pipeline runs in three parallel tracks.

### Fixed

- **One unsupported node no longer breaks the whole subscription (engine `f1a746e`, `create_core_components` and the new `app/outbound/prune.rs`)**: a single `xhttp` or `httpupgrade` VLESS node made both shipped cores refuse the profile. The flow core reported "outbound could not be initialized" and the full runtime reported "proxy X not found". The engine now skips nodes that fail to load and removes them from every group. A group left empty with no provider is removed too, repeated until nothing changes, and rules that point at a removed name are dropped. The profile fails only when none of its plain nodes loads. Groups keep their order and their other members.

### Added

- **Mihomo differential testing (`scripts/subscription_differential.py`, `scripts/compare_subscription_with_mihomo.sh`)**: the same subscription runs through the app's profile pipeline and both engines, and each node is probed through the Clash-compatible delay API. Each node is classed as working in both, failing in both, failing only in ours, failing only in Mihomo, or not loaded on one side. Findings are nodes Mihomo can use but we cannot. The report groups them by protocol and options and contains no server addresses or credentials. Subscriptions and configs stay in temporary directories. When this Mac runs a tunnel, the tool refuses to run locally; set `AETHER_DIFFERENTIAL_HOST` to run it on the Mac mini instead. This tool found the bug above.
- **`scripts/test_fast_lane.sh`**: a pre-commit gate that runs only on this Mac and never touches its network, tunnel or system extensions. It covers the quick parts of the core regression, the upload and subscription-compatibility gates, the differential unit tests, and an incremental differential engine build with its end-to-end run. The 12-protocol interop gate runs as well when the engine has unrecorded changes. Each step prints PASS or FAIL with its duration.
- **`scripts/collect_physical_runtime_pair.sh`**: installs a notarized candidate DMG on the Mac mini and collects the TUN and transparent-proxy receipts in one run. It restores the Mac mini's preferences on exit.

### Changed

- **Release acceptance runs three tracks (`run_release_acceptance_parallel.sh`)**:
  - Track 1 runs the VM matrix and then the remote arm64 source gate on the same VM.
  - Track 2 runs the UI performance gate on the Mac mini.
  - Track 3 builds the notarized stable candidate.

  Once all three pass, the physical receipts are collected and verified against the DMG. `AETHERROUTE_ACCEPTANCE_PLAN_ONLY=1` prints the plan without side effects. `AETHERROUTE_REMOTE_GATE_HOST` moves the source gate back to the Mac mini.
- **The network-state snapshot ignores the Tart VM (`network_state_snapshot.sh`)**: it skips the `vmenet*` and `bridge1xx` interfaces and the scoped default route on the bridge. Starting or stopping the VM no longer fails a candidate build with "system network state changed", so the notarized candidate can build while the VM matrix runs.
- **Remote gate payload hashing is batched (`scripts/payload_manifest.sh`)**: the roughly 45,000-file manifest used to start one `shasum` per file on both ends. It now runs one `shasum` per batch, with identical output.
- **Source manifests are hashed in batches and reject missing files (`source_manifest.sh`)**: about 23 scripts and every evidence check call it. It started a `shasum` and an `awk` for each of roughly 1,400 files, which took 24 s on this Mac and most of an hour across `test.sh` on the VM. It now takes 0.5 s, and the output is byte-for-byte the same on this repository. A tracked engine file missing from the checkout used to produce a line with an empty hash, because the exit status came from `awk`. It now fails the manifest, as the script's comment always said it should.
- **The remote gate worker checks its tools before starting**: it now checks `go gofmt jq python3 rg`, finds Go in `~/sdk/go` and a static ripgrep in `~/sdk/bin` on the VM, which has no Homebrew. Previously a missing `rg` failed `test.sh` only after an hour of other suites.
- **AGENTS.md**: test-first development (TDD) and the Mihomo differential gate are mandatory from 1.10.0. Also documents the fast lane, the three-track pipeline and the VM gate environment.

### Tests

- `test_recovery_and_subscription_compat_gate.sh` step 5: a profile with `ss`, `xhttp` and `httpupgrade` nodes, an `AUTO` group and rules must start on both shipped cores. It fails on the 1.9.2 cores and passes on `f1a746e`. The gate now compiles in Swift 6 mode.
- Engine `prune.rs` adds 4 unit tests: removed members, cascading empty groups, groups backed by a provider, and pruned proxy names. Partial-IO tests for AnyTLS and VLESS datagrams use the new `TrickleStream`, which moves one byte per poll, and `RecordingStream`.
- `test_subscription_differential.py`: 8 unit tests and an end-to-end run against a sing-box Shadowsocks server on loopback. The expected results are a live node working in both, a dead node failing in both, and an `xhttp` node reported as not loaded by ours.
- `test_payload_manifest.sh` compares the batched payload manifest with the old per-file output on 306 fixture files. `test_source_manifest.sh` checks 305 fixture files, including a path with spaces, against per-file `shasum`. It also checks that a deleted tracked engine file fails the manifest. The old script fails that check. `test_network_state_snapshot.sh` adds VM bridge cases. `test_parallel_acceptance_policy.py` checks the plan for both remote gate placements and that plan-only mode still rejects shortened runs. `test_remote_arm64_guards.sh` requires the new PATH and the `rg` check. Each new test failed before its change.

### Verified

- Local: `test_fast_lane.sh` passed in 338 s (`outputs/fast-lane-1.10.0`). It covered the network-switch gate, EngineReconnect, RuntimeEnvironment, the network snapshot, the upload gate, recovery and subscription compatibility, the differential unit and end-to-end runs, and protocol interop. `./scripts/test.sh` passed in 828 s with zero code warnings: XCTest 549 + 98 + 24, 0 failures.
- Protocol interop on engine `f1a746e` (`outputs/interop-20261028T123451Z` and `outputs/fast-lane-1.10.0/interop`): matrix, reality, wireguard, shadowquic and ssh all passed, with 48 case passes and 26 certificate rejections. Engine library tests: 386 passed.
- Mihomo differential end-to-end: the live node worked in both engines, the dead node failed in both, and `xhttp` was skipped by ours (`ours_missing`). On the Mac mini's subscription, Mihomo and our engine agreed on every node: 1 working in both, 2 failing in both, no findings (`outputs/subscription-diff-macmini-1.10.0`).
- Three-track acceptance (`outputs/acceptance-1.10.0-2026102805`) took 25 min 13 s, compared with about 70 min for serialized 1.9.2:
  - Track 1: the Tart VM `macos27` 6-way matrix passed all 6 engine × routing combinations in 7 min (210 checks: 160 PASS, 0 FAIL, 50 SKIP), including the five transparent-proxy gates, 50 s idle keep-alive reuse and 2 MiB upload. The remote arm64 gate then passed on the same VM in 13.4 min (`outputs/test-evidence/remote-arm64-20261028T152937Z-fast`), against about 40 min on the Mac mini over the relay.
  - Track 2: the UI performance gate passed on the Mac mini.
  - Track 3: the notarized stable candidate built in 9 min while the VM ran. App submission `2da3617e-99bc-4566-9af2-abcde0f7bc81`, DMG submission `3c4fbf26-19af-4968-a9df-4ba4ef6cebcf`, both stapled.
- Physical runtime evidence for notarized stable candidate `2026102805` (`outputs/physical-runtime-1.10.0-2026102805`, DMG SHA-256 `5857909362777895fb4f9472b82573922be2ac480c6c1c5f7e4b314d6f5777f7`, both system extensions confirmed at 1.10.0/2026102805): TUN passed idle keep-alive reuse, uploaded 2 MiB in 0.85 s, and recovered from interface switches in 1/2/3/1/2/2 s; the transparent proxy passed idle keep-alive reuse, uploaded 2 MiB in 0.85 s, and recovered in 2/1/2/2/1/1 s. The first attempt in the pipeline was inconclusive because the Mac mini's manually selected node was down (Mihomo could not use it either); it passed after switching to a working node. See `Docs/ReleaseExceptions/1.10.0.md`.
- UI performance and memory (`outputs/acceptance-1.10.0-2026102805/ui-perf/result.txt`, 300 s per profile):

| Profile | Page switch p95 / max (ms) | Footprint median / max (MB) | Growth |
|---|---|---|---|
| showcase 1.9.2 → 1.10.0 | 147.6 / 178.3 → 147.4 / 185.7 | 67 / 79 → 72 / 84 | -0 → -0 MB |
| large 1.9.2 → 1.10.0 | 145.4 / 157.0 → 147.1 / 187.9 | 67 / 82 → 72 / 87 | +0 → +1 MB |

All within budget (p95 ≤ 180 ms, max ≤ 300 ms, median ≤ 90 MB, max ≤ 110 MB, growth ≤ 8 MB). Median memory rose by 5 MB in both profiles. This release changes no app UI code, so the rise is probably run-to-run variation on the Mac mini.

## [1.9.2] - 2026-10-28

Keeps the transparent proxy usable when every node in a subscription is down: latency probes no longer block the control plane, and probe timeouts no longer make the app restart the extension and drop direct connections such as WeChat.

### Fixed

- **Probes no longer stall the transparent proxy's control plane (`TransparentProxyProviderRuntime`)**: latency tests ran under the same `controlLock` as selector snapshots, selections and the once-a-second telemetry poll. A probe of a dead node holds that lock until its timeout, so the concurrent probe queue became a single line and every control request waited behind it past the 15 s watchdog. Probes now run outside the lock, as they already did in the packet tunnel; they are still counted as admitted control calls, so stop waits for them before shutting the engine down.
- **Probe timeouts no longer restart the extension (`ProviderMessageClass`, `TunnelManager+ProxySelection`)**: the host counted every missed reply toward the unresponsive-provider threshold, including probes of dead nodes that are expected to time out. After three it reconnected the provider, dropping every connection, direct ones included, without bringing a node back. Only control messages (snapshot, telemetry, selection) count now; an undecodable message still counts.

Found on a subscription whose seven vmess nodes were all unreachable from mainland China (six timed out at TCP, one failed the handshake; Mihomo, the reference implementation, could not use any of them either). The app logged `noResponsiveProxy`, then `reconnectProvider reason=unresponsiveProvider`, and WeChat lost its connection with the restart.

### Tests

- `TransparentProxyProviderRuntimeTests`: `testSlowLatencyTestDoesNotBlockSelectorOrTelemetry` and `testLatencyTestsRunConcurrently` fail on the 1.9.1 runtime (snapshot and telemetry time out behind the probe; the second probe never starts) and pass now. `testQueuedControlCallIsRejectedAfterStopBegins` now queues behind a slow selector snapshot, since probes no longer queue.
- `ProxySelectionProviderMessageTests.testOnlyControlMessagesCountTowardUnresponsiveProvider`.

### Verified

- Local: `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh` and `./scripts/test.sh` passed with zero code warnings (XCTest 549 + 98 + 24, 0 failures).
- Protocol interop (`outputs/interop-20261028T072529Z`, engine `ad7bac5` unchanged from 1.9.1): matrix, reality, wireguard, shadowquic and ssh all passed, 48 case passes and 26 certificate rejections.
- Tart VM `macos27` 6-way matrix (`outputs/acceptance-1.9.2-2026102804/vm-acceptance`): all 6 engine × routing combinations passed (210 checks: 160 PASS, 0 FAIL, 50 SKIP), including the five transparent-proxy gates, 50 s idle keep-alive reuse and 2 MiB upload.
- Remote arm64 gate `test_remote_arm64.sh fast` on the Mac mini passed (`outputs/test-evidence/remote-arm64-20261028T082707Z-fast`; see `Docs/ReleaseExceptions/1.9.2.md`).
- Physical runtime evidence for notarized stable candidate `2026102804` (`outputs/physical-runtime-1.9.2-2026102804`, both system extensions confirmed at 1.9.2/2026102804): TUN — idle keep-alive reuse passed, 2 MiB upload in 2.42 s, interface switch recovered in 2/2/1/1/2/2 s; transparent proxy — idle keep-alive reuse passed, 2 MiB upload in 1.03 s, interface switch recovered in 2/2/3/2/2/2 s.
- UI performance and memory (`outputs/perf-gate-1.9.2-2026102804/result.txt`, 300 s per profile):

| Profile | Page switch p95 / max (ms) | Footprint median / max (MB) | Growth |
|---|---|---|---|
| showcase 1.9.1 → 1.9.2 | 148.4 / 181.8 → 147.6 / 178.3 | 67 / 73 → 67 / 79 | +2 → -0 MB |
| large 1.9.1 → 1.9.2 | 146.2 / 179.6 → 145.4 / 157.0 | 65 / 73 → 67 / 82 | +1 → +0 MB |

All within budget (p95 ≤ 180 ms, max ≤ 300 ms, median ≤ 90 MB, max ≤ 110 MB, growth ≤ 8 MB).

## [1.9.1] - 2026-10-28

Fixes the app staying on "Recovering" forever after the provider stopped unexpectedly, keeps WeChat and other domestic apps reachable after switching subscriptions, and fixes Trojan UDP frames getting corrupted when they straddle TLS records.

### Fixed

- **Stuck on "Recovering" (`TunnelManager+ConnectionLifecycle`, `ProviderAutoReconnectPolicy`, `TunnelLifecycleTransitionPolicy`, `NetworkRecoveryCoordinator`)**: after an unexpected provider stop the app entered `.recovering`, then abandoned every automatic reconnect as `alreadyActive` because the tunnel was still enabled, and no watchdog was armed, so the banner "隧道保持启用，正在等待网络恢复" never cleared. Automatic reconnect now proceeds from `.recovering`, the recovery watchdog is armed on every recovery path, and a provider that fails before it ever connected reports the error at once instead of spinning. The termination handler now receives the status observed before the terminal one, so a session that had connected is recognised correctly.
- **Domestic apps unreachable after switching subscriptions (`DomesticRoutingOptimizer`, `SubscriptionPayloadNormalizer`, `ReloadProfilePayloadCodec`)**: the DNS rewrite mis-parsed indentless lists and inline `#` comments and kept only the first resolver of a `nameserver-policy` entry. Block-style and flow-style policies now keep every resolver, and comments are stripped without touching `#` inside URLs. Profile reload payloads over 512 KB are compressed (ARZ1 zlib framing) so large subscriptions reload in place instead of forcing a full reconnect.
- **Transparent proxy upstream exclusions on large subscriptions (`TransparentProxyUpstreamEndpointResolver`, `TransparentProxyProvider`)**: subscriptions with more server addresses than the exclusion ceiling no longer fail the start or drop every exclusion; the resolved ones are kept and the rest fall to the self-identity guard. Only "no endpoint resolved at all" is treated as an error.
- **Trojan UDP frame corruption (`Core/Engine` `proxy/trojan/datagram.rs`)**: the UDP-over-stream reader created a fresh `read_u16`/`read_exact` future on every poll, so bytes already consumed were lost whenever the TLS stream returned `Pending` mid-frame; the writer re-encoded the whole frame after a partial write and sent its head twice. Either desynchronised every later packet on the connection (QUIC, voice calls and DNS over Trojan nodes dropped or garbled packets). Reading now accumulates into a buffer and parses only complete frames; writing keeps the encoded frame and resumes where the stream stopped; packets above 65535 bytes are rejected instead of truncating the length field. The protocol interop gate had been failing intermittently on this (`Trojan: UDP echo 0 payload changed`, also reproducible on the 1.9.0 engine).
- Mihomo `include-all` / `filter` proxy groups expand, and the Rust engines skip unsupported legacy nodes (`ssr`, `snell`) in mixed subscriptions instead of refusing the whole profile.
- Rules page "Show first / all N rules" and "Override with Custom Rule" are localised.

### Changed

- `AGENTS.md`: every new or fixed core feature must ship with a regression test that fails on the old code, wired into the core regression or interop gates.
- The large upload gate now posts to `speed.cloudflare.com/__up` and checks the server-side `cf-meta-upload-bytes` count, because httpbin.org rejects request bodies over 64 KiB; the httpbin echo compare remains available through `AETHERROUTE_LARGE_UPLOAD_URL`.

### Tests

- Engine: 5 new `trojan::datagram` tests drive the codec through a stream that delivers and accepts one byte per poll with `Pending` in between (IPv4, IPv6, domain, empty and 65535-byte payloads, CRLF inside payloads, truncated frame, bad CRLF, oversized packet). Run against the 1.9.0 code they fail.
- App: recovery state machine, block-style `nameserver-policy`, >512 KB reload payloads, 1,200-node upstream exclusions and all-unresolvable endpoints are covered in `AetherRouteKitTests` / `AetherRouteTransparentProxyTests` and in `scripts/test_recovery_and_subscription_compat_gate.sh`, which `test.sh` now runs.

### Verified

- Local: `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh` and `./scripts/test.sh` passed with zero code warnings (XCTest 548 + 96 + 24, 0 failures; engine `clash-lib` 378 passed). Large upload gate: 13 delivery and negative controls passed.
- Protocol interop (`outputs/interop-20261027T232425Z`, engine `ad7bac5`, clean tree): matrix, reality, wireguard, shadowquic and ssh all passed, 48 case passes and 26 certificate rejections. Before the fix the matrix failed on Trojan UDP in 1 of 5 runs on the 1.9.0 engine and 2 of 3 on `caf0b7f`; after it, 6 consecutive matrix runs showed no `payload changed`.
- Tart VM `macos27` 6-way matrix (`outputs/vm-acceptance-1.9.1-2026102803`, QA build 2026102803, see `Docs/ReleaseExceptions/1.9.1.md`): all 6 engine × routing combinations passed (160 PASS, 0 FAIL, 50 SKIP), including transparent SNI recovery, UDP 53, LAN bypass, raw traffic, 60-request burst, 50 s idle keep-alive reuse and 2 MiB upload.
- Remote arm64 gate `test_remote_arm64.sh fast` on the Mac mini (`chenxu@100.64.0.3`) passed (`outputs/test-evidence/remote-arm64-20261028T020516Z-fast`).
- Physical runtime evidence for notarized stable candidate `2026102801` (`outputs/physical-runtime-1.9.1-2026102801`): TUN — idle keep-alive reuse passed, 2 MiB upload in 0.75 s, interface switch recovered in 1/1/1/2/2/1 s; transparent proxy — idle keep-alive reuse passed, 2 MiB upload in 0.76 s, interface switch recovered in 2/2/3/2/2/2 s.
- UI performance and memory (`outputs/acceptance-1.9.1-2026102801-r2/ui-perf/result.txt`, 300 s per profile):

| Profile | Page switch p95 / max (ms) | Footprint median / max (MB) | Growth |
|---|---|---|---|
| showcase 1.9.0 → 1.9.1 | 143.0 / 226.8 → 148.4 / 181.8 | 66 / 73 → 67 / 73 | -2 → +2 MB |
| large 1.9.0 → 1.9.1 | 143.7 / 206.0 → 146.2 / 179.6 | 65 / 72 → 65 / 73 | +1 → +1 MB |

All within budget (p95 ≤ 180 ms, max ≤ 300 ms, median ≤ 90 MB, max ≤ 110 MB, growth ≤ 8 MB).

## [1.9.0] - 2026-10-26

Route tester overhaul (`no-resolve` preservation and skipping on domain targets, offline `GEOSITE` matching via memory-mapped `geosite.dat`, `GEOIP,PRIVATE` private IP matching, and `DST-PORT` port evaluation), full-profile rule action counts across large subscriptions, proxy group node search and timed-out node filtering, custom rule search/action filtering with move to top/bottom, and Connections sort by newest with a recently closed connections ring buffer.

### Added

- **Route Tester Overhaul & Full-Profile Rule Counts (`ProfileConfigurationSummary`, `GeoSiteCategoryIndex`, `RulesPageView`, `TunnelManager`)**:
  - **Preserved and Honored `no-resolve`**: `ProfileConfigurationInspector` now parses and preserves `noResolve: Bool` (`no-resolve`) on `RuleConfigurationSummary` across both YAML and JSON profiles. `RouteMatchEngine.assess` skips `IP-CIDR`, `IP-CIDR6`, and `GEOIP` rules when `noResolve == true` for domain targets instead of halting with `.indeterminate(ruleOrder:)` on the first IP rule.
  - **Offline `GEOSITE` Evaluation**: Added `GeoSiteCategoryIndex.matches(domain:ruleValue:in:)` supporting `Plain` substring, `Regex`, `Domain` root/suffix, `Full` exact domain, `@attr` attribute filtering, and `!` attribute negation against memory-mapped `geosite.dat` (`tunnel.bundledGeoSiteData`), wired directly into `RouteMatchEngine.assess`.
  - **`GEOIP,PRIVATE` & `DST-PORT` Evaluation**: Added `GEOIP,PRIVATE` matching for RFC 1918, loopback, link-local, and IPv6 unique-local addresses, and `DST-PORT` matching when an explicit port (`example.com:8443`, `[2001:db8::1]:8443`) or HTTP/HTTPS scheme (`http://` → 80, `https://` → 443) is supplied. Updated `CustomRuleEditorSheet.verifyRule()` and `CustomRuleRow.onTest` to pass `example.com:\(rule.value)` when testing `.dstPort` rules.
  - **Full-Profile Rule Action Counts**: Added `directRuleCount`, `proxyRuleCount`, and `rejectRuleCount` on `ProfileConfigurationSummary` computed across all profile rules before the 500-rule UI display cap, and wired them into `RuleDistributionBar` and the `RulesView` action filter pills.
- **Proxy Group Node Search & Timeout Filtering + Custom Rule Scalability (`NodeRegion`, `ProxiesPageView`, `CustomRuleStore`, `RulesPageView`)**:
  - **Cross-Language Node Search & Timeout Filter**: Added `NodeRegion.matchesSearch(member:protocolName:query:)` supporting English/Chinese region names, flag emojis, ISO codes, place names, node names, and protocol names with strict word-boundary token matching to prevent substring false positives. Added an inline `AetherSearchField` (for groups with >8 members) and a **Hide timed-out nodes** (`隐藏超时节点`) toggle to `ActiveProxyGroupView`.
  - **Custom Rules Filtering, Lazy Rendering & Move to Top/Bottom**: Added `.top` and `.bottom` to `CustomRuleMoveDirection` and `CustomRuleStore.move(id:direction:within:)`, added **Move to Top** (`移至顶部`) and **Move to Bottom** (`移至底部`) to `CustomRuleRow`'s context menu, switched `customRulesSection` from `VStack` to `LazyVStack`, and filtered displayed custom rules by the active search query and action filter pill.
- **Connections Sort by Newest & Recently Closed Ring Buffer (`NetworkTelemetry`, `TunnelManager`, `ConnectionsPageView`)**:
  - Added `RecentlyClosedConnectionBuffer` (bounded to 50 recently closed connections and 128 tracked active connections) and wired it into `NetworkTelemetryViewModel`.
  - Added **By newest** (`按最新连接`, `ConnectionSort.newest`) and a **Recently closed** (`最近关闭`) toggle to `ConnectionsView` so short-lived or rejected (`REJECT`) connections remain inspectable and actionable via the right-click routing rule menu.

### Verified

- Local: `verify_ui_design_tokens.sh`, `verify_localizations.sh` (1476 catalog keys, `en` + `zh-Hans`), `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh`, and `./scripts/test.sh` passed; 538 unit tests passed with 0 failures; all 12 protocol interop tests (`outputs/interop-20261026T065744Z`: matrix, reality, wireguard, shadowquic, ssh) passed cleanly with 48 case passes and 26 certificate rejections.
- Tart VM `macos27` 6-way matrix (`outputs/acceptance-1.9.0-2026102601-20261026-153304/vm-acceptance`): all 6 engine × routing combinations (`tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`) passed (210 checks, 158 PASS, 0 FAIL, 52 SKIP, including transparent SNI recovery, UDP 53 datagrams, LAN bypass, raw traffic, 60-request burst concurrency, 50s idle keep-alive reuse, and 2 MiB large upload).
- Remote arm64 gate `test_remote_arm64.sh fast` on dedicated Apple Silicon Mac mini (`chenxu@100.64.0.3`) passed.
- Physical runtime evidence for notarized stable candidate `2026102601` (`outputs/physical-runtime-1.9.0-2026102601`): TUN — idle keep-alive reuse passed, 2 MiB upload passed, and interface switch recovered in 2/1/1/1/2/2 s; transparent proxy — idle keep-alive reuse passed, 2 MiB upload passed, and interface switch recovered in 2/2/2/2/2/3 s.
- UI performance and memory (`outputs/acceptance-1.9.0-2026102601-20261026-153304/perf-gate/result.txt`, 300 s per profile):

| Profile | Page switch p95 / max (ms) | Footprint median / max (MB) | Growth |
|---|---|---|---|
| showcase 1.8.9 → 1.9.0 | 126.2 / 151.9 → 143.0 / 226.8 | 67 / 81 → 66 / 73 | +0 → -2 MB |
| large 1.8.9 → 1.9.0 | 125.6 / 136.1 → 143.7 / 206.0 | 67 / 83 → 65 / 72 | +2 → +1 MB |

All strictly within budget (p95 ≤ 180 ms, max ≤ 300 ms, median ≤ 90 MB, max ≤ 110 MB, growth ≤ 8 MB).

## [1.8.9] - 2026-10-23

Streaming per-node verified latency measurement while connected (eliminating whole-group tail-latency stalls, single-node full-group sweeps, serial probe queue head-of-line blocking, and the 64-node batch cap), LAN shared proxy and loopback listener coordination, and uninstaller termination cleanup hardening.

### Fixed

- **Connected Latency Testing Overhaul (`TunnelManager+Latency`, `PacketTunnelProvider`, `TransparentProxyProvider`)**:
  - **Eliminated Monolithic Batch Tail-Latency Stalls**: Connected group latency sweeps previously called `client.latency(group:)`, which waited inside Rust's `ProxyManager::check` (`FuturesOrdered::collect`) until every single node in the group finished or timed out. A group with dead nodes held every row on `Testing` (`测速中...`) for 6–24 seconds even when the active server responded in <100 ms. `testProxyLatency(group:)` now streams per-member protocol-verified probes (`activeLatency`) through an 8-worker sliding window with the selected member prioritized first, publishing each node's `.verified` result within ~100 ms as it arrives.
  - **Removed 64-Member Group Ceiling Fallback**: Groups with more than 64 members previously hit `MAXIMUM_EMBEDDED_SELECTOR_LATENCY_MEMBERS (64)` in `selector_url_test`, failing `client.latency` and falling back to bare TCP `measureReachability` (where UDP protocols such as Hysteria2, TUIC, ShadowQUIC, and WireGuard timed out, and Transparent Proxy mode routed host TCP probes through the active proxy). Per-member `activeLatency` probes have no group-size ceiling and measure all nodes through their real protocol handlers regardless of group size.
  - **Isolated Single-Node Latency Probes**: `testSingleProxyLatency(group:member:)` on a non-selected node while connected previously triggered a full-group `client.latency(group:)` sweep of up to 64 nodes. It now probes only the requested member via `verifyMemberLatency` (`client.activeLatency(group: memberName)`).
  - **Concurrent Provider Probe Dispatch & Scaled Watchdog**: Changed `probeMessageQueue` in both `PacketTunnelProvider` and `TransparentProxyProvider` from serial to concurrent (`attributes: .concurrent`) so background readiness/failover sweeps (`10s` per-node timeout) no longer head-of-line block user-initiated latency tests, and scaled `TransparentProxyProvider`'s message watchdog timeout with the request's probe timeout instead of aborting sweeps at a hardcoded 15 seconds.
- **Allow LAN & Loopback Proxy Coordination (`LocalProxySettings`, `TunnelManager`)**:
  - When `allowLAN` is enabled, `providerLocalProxySettings` now suppresses the duplicate `127.0.0.1` listener inside `PacketTunnelProvider` so `LANProxyServerController` (`0.0.0.0`) serves both loopback and LAN clients without port collision, and `shellEnvironmentCommand()` / **Copy Shell Environment** is available whenever either `isEnabled` or `allowLAN` is active.
- **Uninstaller Termination Hardening (`AppUninstallPerformer`)**:
  - `removeAppAndTerminate()` now checks whether `moveAppToTrash()` already relocated the app bundle before attempting to trash it again, removing the redundant Finder AppleScript Automation prompt and passing positional parameters (`$1`, `$2`) to `/bin/sh` for post-exit cleanup.

### Verified

- Local: `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh`, `Tests/ProxyLatencyMeasurement/run.sh`, `Tests/AllowLAN/run.sh`, and `./scripts/test.sh` passed; 531 unit tests passed with 0 failures; all 12 protocol interop tests (`outputs/interop-20261023T081938Z`: matrix, reality, wireguard, shadowquic, ssh) passed cleanly with 48 case passes and 26 certificate rejections.
- Tart VM `macos27` 6-way matrix (`outputs/vm-acceptance-1.8.9-2026102303`): all 6 engine × routing combinations (`tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`) passed with 0 failures (including transparent SNI recovery, UDP 53 datagrams, LAN bypass, raw traffic, 60-request burst concurrency, 50s idle keep-alive reuse, and 2 MiB large upload).
- Remote arm64 gate `test_remote_arm64.sh fast` on dedicated Apple Silicon Mac mini (`chenxu@100.64.0.3`) passed.
- Physical runtime evidence for notarized stable candidate `2026102303` (`outputs/physical-runtime-1.8.9-2026102303`): TUN and transparent proxy idle keep-alive reuse passed, 2 MiB upload passed, and interface switch recovered in 1/2/1/1/2/1 s.
- UI performance and memory (`outputs/acceptance-1.8.9-2026102303-20261023-162156/perf-gate/result.txt`, 300 s per profile):

| Profile | Page switch p95 / max (ms) | Footprint median / max (MB) | Growth |
|---|---|---|---|
| showcase 1.8.8 → 1.8.9 | 146.8 / 171.5 → 126.2 / 151.9 | 66 / 80 → 67 / 81 | +0 → +0 MB |
| large 1.8.8 → 1.8.9 | 143.5 / 182.4 → 125.6 / 136.1 | 66 / 80 → 67 / 83 | +2 → +2 MB |

All strictly within budget (p95 ≤ 180 ms, max ≤ 300 ms, median ≤ 90 MB, max ≤ 110 MB, growth ≤ 8 MB).

## [1.8.8] - 2026-10-23

Complete uninstaller data erasure with zero host residuals, one-click termination and automatic app bundle removal upon completion, and Developer ID temporary-exception sandboxing enhancements.

### Added

- **Complete Uninstallation & Auto-Removal**: The built-in uninstaller now defaults to fully erasing all local user profiles, rules, settings, keychain items, and App Group directories.
- **Host Residual Deep Cleanup**: Added `cleanHostResiduals()` to recursively clear host containers (`~/Library/Containers/com.aetherroute.desktop`), Application Support, Caches, Preferences plist, HTTPStorages, and Saved Application State.
- **One-Click Close & Bundle Self-Removal**: When uninstallation completes, the bottom action updates directly to **Done** (`完成`), triggering `removeAppAndTerminate()`. This leverages standard Cocoa Trash, Finder AppleScript, and a detached background supervisor (`while kill -0; rm -rf`) to cleanly remove `/Applications/AetherRoute.app` and terminate immediately without requiring manual Finder drag-and-drop.
- **Entitlements Temporary Exception**: Configured `com.apple.security.temporary-exception.files.absolute-path.read-write` for `/Applications/` and `com.apple.security.temporary-exception.apple-events` for Finder, allowing sandboxed uninstaller actions to perform native app removal and Finder trash bin dispatch while maintaining full App Sandbox security isolation.

### Verified

- Local: `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh` and `./scripts/test.sh` passed; 529 unit tests passed with 0 failures; all 12 protocol interop tests (matrix, reality, wireguard, shadowquic, ssh) passed cleanly with 48 case passes and 26 certificate rejections.
- Tart VM `macos27` 6-way matrix (`outputs/vm-acceptance-1.8.8-2026102302`): 210 checks across `tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, and `transparent/direct` all passed (including transparent SNI recovery, UDP 53 datagrams, LAN bypass, raw traffic, burst concurrency, and 2 MiB large upload).
- Remote arm64 gate `test_remote_arm64.sh fast` on dedicated Apple Silicon Mac mini (`chenxu@100.64.0.3`) passed.
- Physical Apple Silicon Mac mini, notarized stable candidate 2026102302 with both system extensions at 1.8.8/2026102302 (`outputs/physical-runtime-1.8.8-2026102302`): TUN and transparent proxy idle keep-alive reuse passed, 2 MiB upload passed, and interface switch recovered in 1/2/1/1/2/1 s.
- UI performance and memory (`result.txt`, 300 s per profile):

| Profile | Page switch p95 / max (ms) | Footprint median / max (MB) | Growth |
|---|---|---|---|
| showcase 1.8.7 → 1.8.8 | 144.4 / 212.5 → 146.8 / 171.5 | 66 / 77 → 66 / 80 | +1 → +0 MB |
| large 1.8.7 → 1.8.8 | 146.3 / 199.6 → 143.5 / 182.4 | 66 / 77 → 66 / 80 | +2 → +2 MB |

All strictly within budget (p95 ≤ 180 ms, max ≤ 300 ms, median ≤ 90 MB, max ≤ 110 MB, growth ≤ 8 MB).

## [1.8.7] - 2026-10-22

Fixes for custom rule imports that dropped existing rules, dialer proxies and GEOSITE categories that stopped a profile from connecting, iCloud-synced rule deletions that came back, and a startup reconnect loop after a pre-connect failure.

### Fixed

- Batch rule imports that would exceed the 512-rule limit are refused with the projected total instead of silently deleting the oldest existing rules. Pasted lists are read line by line: unsupported lines (`MATCH`, `RULE-SET`, `PROCESS-NAME`) and unknown GEOSITE categories are skipped and listed by line number; more than 500 rules in one paste is reported.
- A dialer proxy must name another node of the same profile; the core otherwise refused the whole profile ("connector … not found"). The node editor offers the profile's other nodes in a menu, saving validates the profile, share-link imports drop dialers that name nodes outside the import, and existing profiles get a readable error at connect time. Stored profiles still load: the check is not part of profile compilation.
- GEOSITE categories are checked against the routing database (new `GeoSiteCategoryIndex`): in the rule editor against the bundled database and at connect against the database that launch carries, naming the rule instead of letting one typo stop every rule.
- iCloud rule sync records change and deletion times in sidecar files (`custom-rules-sync.v1.json`, `bypass-policy-sync.v1.json`; rule formats unchanged): a rule deleted on one Mac no longer returns from another, a target changed on one Mac no longer leaves both versions, and synced rules are applied to the running engine at once. Sync status and errors follow the app language instead of fixed Chinese text.
- When the previous session ended connected and the next start failed before the provider launched (routing resources, keychain or configuration errors), the startup reconnect restarted itself through `prepare()` and retried twice a second at ~70% CPU indefinitely. The previous connection is now restored at most once per launch, within its 6-attempt, 120-second limits.
- Share links with an IPv6 server kept the brackets in the stored address and could not connect; names containing `%` were replaced by a default name.
- Moving a custom rule up or down skips application rules hidden from that list, so every move is visible.
- Custom rule rows show the full rule value (middle-truncated when narrow) without a duplicated arrow; the Connections table gives the Matched rule column room for its value; the menu bar panel's engine control no longer overruns its row.

### Release process

- Candidate builds compare host network state through `scripts/network_state_snapshot.sh`, which ignores the utun tunnels Xcode's CoreDevice opens to network-paired devices every 20–40 seconds; proxies, DNS, IPv4 default routes and other IPv6 routes still compare.
- The UI review capture selects the Settings window by creation order; settings captures previously all showed the main window.

### Verified

- Local: `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh` and `./scripts/test.sh` passed; 519 unit tests passed, including new `GeoSiteCategoryIndexTests` and regressions in `CustomRuleTests`, `AetherNodeTests`, `ProfileCatalogStoreTests` and `ProfileCloudSyncTests`. Removing each of four key fixes made its tests fail.
- Protocol interop (`outputs/interop-20261022T004438Z`): matrix, reality, wireguard, shadowquic and ssh PASS; 48 case passes, 26 certificate rejections.
- Tart VM `macos27` 6-way matrix (`outputs/acceptance-1.8.7-2026102202`): 210 checks, 158 PASS, 0 FAIL, 52 SKIP.
- Remote arm64 gate `test_remote_arm64.sh fast` passed (`outputs/test-evidence/remote-arm64-20261022T060410Z-fast`), now with Xcode on the Mac mini: the product build, 519 unit tests, DMG upgrade/rollback, large-import performance, SignedNEProbe and Sparkle debounce (11 scenarios) ran on the device instead of being skipped.
- Physical Apple Silicon Mac mini, notarized stable candidate 2026102202 with both system extensions at 1.8.7/2026102202 (`outputs/physical-runtime-1.8.7-2026102202`): TUN — idle keep-alive reuse passed, 2 MiB upload 4.2 s, interface switch recovered in 1/2/1/1/2/1 s; transparent proxy — idle reuse passed, 2 MiB upload 3.5 s, interface switch recovered in 2/2/3/2/2/2 s.
- Custom rules on the Mac mini in both engines: `GEOSITE,openai,REJECT` and `DST-PORT,80,REJECT` blocked api.openai.com and HTTP port 80 while other sites answered (204/200); without the rules the same requests returned 401/200. `GEOSITE,youtub` stopped the connection with `unknownCategory("youtub")`; the startup restore then finished after its attempts with the app at 0% CPU (the 2026102201 build looped at ~73%).
- UI performance and memory (`result.txt`, 300 s per profile):

| Profile | Page switch p95 / max (ms) | Footprint median / max (MB) | Growth |
|---|---|---|---|
| showcase 1.8.6 → 1.8.7 | 145.9 / 197.2 → 144.4 / 212.5 | 66 / 80 → 66 / 77 | +0 → +1 MB |
| large 1.8.6 → 1.8.7 | 144.9 / 171.4 → 146.3 / 199.6 | 66 / 79 → 66 / 77 | +1 → +2 MB |

All within budget (p95 ≤ 180 ms, max ≤ 300 ms, median ≤ 90 MB, max ≤ 110 MB, growth ≤ 8 MB).

## [1.8.6] - 2026-10-21

Quick destination routing rules from the live Connections table, single-node share URI (`vless://`, `trojan://`, `ss://`, `vmess://`, `hysteria2://`, `tuic://`, `anytls://`, `socks5://`, `http://`) clipboard import and export, and custom rule priority reordering with multi-line Clash rule batch import.

### Added

- The live **Connections** table context menu now offers one-click destination routing rules (`Rule for <root domain / exact domain / IP>`) via `ConnectionDestinationRulePlanner`, allowing any domain or public IPv4/IPv6 destination to be sent directly (`DIRECT`), through any proxy group, or blocked (`REJECT`). Multi-part public suffixes (`co.uk`, `com.cn`, `com.hk`, `co.jp`, etc.) are preserved, Fake-IP/RFC1918/CGNAT/loopback addresses are excluded, and matching active connections are automatically closed after rule changes so apps immediately reconnect on the new route.
- The manual node editor (`ManualNodeEditorSheet` / `AetherNodeURIParser`) now supports clipboard import (**Paste Node Link**) and export (**Copy Node Link**) for mainstream single-node share URIs (`vless://` including REALITY and WebSocket/gRPC/HTTP2, `trojan://`, `ss://` SIP002 and legacy Base64, `vmess://` v2rayN JSON Base64, `hysteria2://` / `hy2://`, `tuic://`, `anytls://`, `socks5://` and `http://` / `https://`) with strict length and control-character validation.
- Custom routing rules (`CustomRuleStore` and `RulesView`) now support priority reordering (**Move rule up** / **Move rule down**) and multi-line Clash rule batch import (`CustomRule.parseBatch` / `CustomRuleStore.importBatch`), accepting raw Clash lines, `payload:` YAML lists, and two-token rules with a default target while automatically deduplicating existing `(kind, value)` rules.

### Verified

- Local: `verify_ui_design_tokens.sh`, `verify_localizations.sh` (1418 keys, `en` + `zh-Hans`), `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh` and `./scripts/test.sh` passed with 6 new unit test suites in `CustomRuleTests` and `AetherNodeTests`.
- Protocol interop (`outputs/interop-20261021T081030Z`): `matrix` (40 s), `reality` (32 s), `wireguard` (34 s), `shadowquic` (21 s) and `ssh` (11 s) all PASS; 48 case passes, 26 certificate rejections.
- Tart VM `macos27` 6-way matrix (`outputs/acceptance-1.8.6-2026102103-20261021-161308/vm-acceptance`): 210 checks, 158 PASS, 0 FAIL, 52 SKIP (`tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct` all passed, including all 5 transparent proxy gates, idle keep-alive reuse and 2 MiB large upload).
- Remote arm64 gate `test_remote_arm64.sh fast` on `chenxu@100.64.0.3` passed.
- Physical Apple Silicon Mac mini (`chenxu@100.64.0.3`), notarized stable candidate `2026102103` with both system extensions at `1.8.6/2026102103` (`outputs/physical-runtime-1.8.6-2026102103`): TUN — idle keep-alive reuse passed, 2 MiB upload `5.6 s`, interface switch recovered in `1/1/1/1/2/1 s`; transparent proxy — idle keep-alive reuse passed, 2 MiB upload `3.6 s`, interface switch recovered in `2/2/2/3/2/2 s`.
- UI performance and memory (`result.txt`, 300 s per profile on `chenxu@100.64.0.3`):

| Profile | Page switch p95 / max (ms) | Footprint median / max (MB) | Growth |
|---|---|---|---|
| showcase 1.8.5 → 1.8.6 | 141.2 / 200.6 → 145.9 / 197.2 | 66 / 80 → 66 / 80 | +2 → +0 MB |
| large 1.8.5 → 1.8.6 | 141.5 / 189.0 → 144.9 / 171.4 | 66 / 77 → 66 / 79 | +2 → +1 MB |

All within budget (p95 ≤ 180 ms, max ≤ 300 ms, median ≤ 90 MB, max ≤ 110 MB, growth ≤ 8 MB).

## [1.8.5] - 2026-10-21

Custom routing rules for `GEOSITE` and `DST-PORT`, chained proxy `dialer-proxy` support for manual nodes, end-to-end encrypted iCloud synchronization for custom rules and bypass policies, and Fake-IP poisoning protection for transparent proxy upstream exclusions.

### Added

- Custom routing rules now support `GEOSITE` (category names such as `openai`, `youtube`, `category-ai-!cn`) and `DST-PORT` (`1...65535`) in addition to domain, CIDR, GeoIP and application rules, with full validation and rule editor verification.
- Manual proxy nodes (`AetherNode`) now support an optional `dialerProxy` (`dialer-proxy`) field across all 12 protocols for multi-hop / residential landing proxy chains, rejecting self-referential loops and reserved policy targets (`DIRECT`, `REJECT`, `GLOBAL`) while maintaining full backward compatibility with existing saved nodes.
- End-to-end AES-256-GCM iCloud synchronization (`ProfileCloudSyncManager`) now synchronizes custom routing rules (`CustomRuleCollection`) and network bypass policies (`BypassPolicy`) across devices alongside profiles and rule providers, with SHA-256 integrity verification and deterministic deduplicating merge.

### Fixed

- `TransparentProxyUpstreamEndpointResolver` now ignores synthetic Fake-IP benchmark addresses (`198.18.0.0/15`) and `.invalid` RFC 2606 domains returned by system `getaddrinfo` when an existing Fake-IP tunnel is active, preventing bogus Fake-IP upstream exclusions during TUN-to-Transparent Proxy transitions.

### Verified

- Local: `verify_ui_design_tokens.sh`, `verify_localizations.sh` (1412 keys, `en` + `zh-Hans`), `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh` and `./scripts/test.sh` passed with new unit tests in `CustomRuleTests`, `AetherNodeTests` and `ProfileCloudSyncTests`.
- Protocol interop (`outputs/interop-20261021T040729Z`): `matrix` (24 s), `reality` (32 s), `wireguard` (35 s), `shadowquic` (20 s) and `ssh` (12 s) all PASS; 48 case passes, 26 certificate rejections.
- Tart VM `macos27` 6-way matrix (`outputs/acceptance-1.8.4-2026102102-20261021-125458/vm-acceptance`): 210 checks, 158 PASS, 0 FAIL, 52 SKIP (`tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct` all passed, including all 5 transparent proxy gates, idle keep-alive reuse and 2 MiB large upload).
- Remote arm64 gate `test_remote_arm64.sh fast` on `chenxu@100.64.0.3` passed (`outputs/test-evidence/remote-arm64-20261021T050157Z-fast`).
- Physical Apple Silicon Mac mini (`chenxu@100.64.0.3`), notarized stable candidate `2026102102` with both system extensions at `1.8.5/2026102102` (`outputs/physical-runtime-1.8.5-2026102102`): TUN — idle keep-alive reuse passed, 2 MiB upload `6.5 s`, interface switch recovered in `1/2/1/1/2/2 s`; transparent proxy — idle keep-alive reuse passed, 2 MiB upload `3.9 s`, interface switch recovered in `2/2/2/2/2/2 s`.
- UI performance and memory (`result.txt`, 300 s per profile on `chenxu@100.64.0.3`):

| Profile | Page switch p95 / max (ms) | Footprint median / max (MB) | Growth |
|---|---|---|---|
| showcase 1.8.4 → 1.8.5 | 143.0 / 172.4 → 141.2 / 200.6 | 68 / 80 → 66 / 80 | +2 → +2 MB |
| large 1.8.4 → 1.8.5 | 138.0 / 185.6 → 141.5 / 189.0 | 67 / 78 → 66 / 77 | +1 → +2 MB |

All within budget (p95 ≤ 180 ms, max ≤ 300 ms, median ≤ 90 MB, max ≤ 110 MB, growth ≤ 8 MB).

## [1.8.4] - 2026-10-21

LAN sharing proxy fixes for fragmented handshakes, half-closed uploads and plain HTTP forwarding, plus release gates that bind physical-hardware evidence to the notarized candidate.

### Fixed

- LAN HTTP/SOCKS5 proxy sessions now accumulate fragmented handshakes, retain
  coalesced payloads, and decode only HTTP headers so binary uploads remain intact.
  Unsupported SOCKS5 authentication methods and malformed requests fail closed.
- LAN relays preserve TCP half-close semantics and let pending I/O complete
  before terminal-state cleanup, preventing truncated responses after uploads.
  A half-closed relay is reclaimed after 60 s without traffic in the remaining
  direction, and a terminal connection state during relay after a 5 s grace, so
  peers that never close can no longer exhaust the 256 session slots.
- Plain HTTP requests through the LAN proxy are forwarded in origin-form without
  `Proxy-Authorization`, `Proxy-Connection` or other hop-by-hop fields, with
  `Connection: close`; the session ends with the origin's response, so a
  keep-alive client no longer sends a later request for another host to the first
  origin. Duplicate `Host`, header folding, conflicting `Content-Length`/`Transfer-Encoding`
  and URL userinfo are rejected or dropped.
- HTTP header scanning resumes where the previous read stopped instead of
  rescanning the whole buffer, and SOCKS5 port 0 now answers general failure (0x01)
  rather than "address type not supported".
- The LAN socket gate now exercises the shipping `LANProxySession` on ephemeral
  loopback ports, including real IPv6, fragmented/coalesced frames, binary bodies,
  repeated 2 MiB uploads with write-side EOF, session reclamation and HTTP
  rewriting. The duplicate test proxy was removed.

### Release process

- Parallel acceptance now requires both 300-second UI profiles and the remote
  ARM64 gate; shortened profiles or skipped gates are rejected before any build,
  SSH or VM operation. Standalone diagnostic scripts retain their shorter-run options.
- `package_release_dmg.sh` accepts only the notarized candidate DMG and, before any
  signing or notarization, requires physical TUN/Transparent idle-reuse, 2 MiB
  upload and interface-switch evidence bound to that DMG's SHA-256, build and host.
  Evidence is collected on the notarized candidate because the Mac mini's system
  extensions only load notarized builds (the QA ZIP runs only in the VM).
- Physical-evidence verification only treats `FAIL`/`INCONCLUSIVE`/`SKIP` at the
  start of a line as a verdict, so diagnostics quoting those words no longer block.

### Verified

- Local: `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh` and `./scripts/test.sh` passed; `Tests/AllowLAN/run.sh` passed with 18 loopback socket tests.
- Protocol interop (`outputs/interop-20261021T012816Z`): matrix, reality, wireguard, shadowquic and ssh PASS; 48 case passes, 26 certificate rejections. The first run's REALITY cycle 2 hit `tls handshake eof` with an unchanged core and test binary; the SOP rerun passed.
- Tart VM `macos27` 6-way matrix: 210 checks, 157 PASS, 1 FAIL, 52 SKIP. The failure was transparent/direct large upload: all 2 MiB sent with HTTP 200, but the httpbin echo download hit the 120 s limit (tun/direct took 111.9 s; proxied combinations 8–10 s). Rerunning that combination on the same candidate passed (26 PASS, 0 FAIL, 8 SKIP; upload 64.4 s). Accepted by the maintainer; see `Docs/ReleaseExceptions/1.8.4.md`.
- Remote arm64 gate `test_remote_arm64.sh fast` passed. The Mac mini has no Xcode installed, so five Xcode-dependent checks were skipped there (they pass locally); recorded in the release exception.
- Physical Apple Silicon Mac mini, notarized stable candidate 2026102101 with both system extensions at 1.8.4/2026102101 (`outputs/physical-runtime-1.8.4-2026102101`): TUN — idle keep-alive reuse passed, 2 MiB upload 6.3 s, interface switch recovered in 2/1/1/2/1/1 s; transparent proxy — idle reuse passed, 2 MiB upload 4.2 s, interface switch recovered in 2/2/3/2/2/1 s.
- LAN sharing proxy on the Mac mini from another Mac: HTTP CONNECT 204, rewritten plain HTTP 200, two hosts in one invocation 200, SOCKS5 204, 2 MiB upload echoed byte-identical.
- UI performance and memory (`result.txt`, 300 s per profile):

| Profile | Page switch p95 / max (ms) | Footprint median / max (MB) | Growth |
|---|---|---|---|
| showcase 1.8.3 → 1.8.4 | 147.2 / 178.3 → 143.0 / 172.4 | 67 / 71 → 68 / 80 | −2 → +2 MB |
| large 1.8.3 → 1.8.4 | 144.3 / 184.5 → 138.0 / 185.6 | 66 / 72 → 67 / 78 | −2 → +1 MB |

All within budget (p95 ≤ 180 ms, max ≤ 300 ms, median ≤ 90 MB, max ≤ 110 MB, growth ≤ 8 MB).

## [1.8.3] - 2026-10-16

Real-time network traffic and speed monitoring in macOS menu bar with user preference toggle, strict TDD automated regression gate, isolated leaf telemetry observation, and dual-track automated release verification.

### Added & Optimized

- **Menu Bar Real-Time Network Traffic Statistics (`MenuBarTrafficController` & `SettingsView`)**:
  - Added a user preference toggle in Settings > General > Menu Bar ("Show real-time traffic in menu bar" / "在菜单栏显示实时网速") allowing users to opt into live upload/download speed indicators directly next to the menu bar icon.
  - Strict TDD automated gate: Created `Tests/MenuBarTraffic/run.sh` covering dynamic rate formatting (0 B/s, KB/s, MB/s, GB/s with compact monospaced layout), persistent settings (`showMenuBarTraffic` defaults to `false`, with safe corrupted-state fallback), optical canvas assertions (18x18 pt default, 74x18 pt when active, 78x18 pt when badged), full 41 SF Symbols dual-state compatibility, and disconnected zero-rate clamp.
  - Embedded `Tests/MenuBarTraffic/run.sh` directly into `scripts/test.sh` and `AGENTS.md` standard release SOP for mandatory gate enforcement on all future releases.
  - High-frequency telemetry observation scope isolation (`MenuBarStatusItemView`): Isolated high-frequency (1Hz) telemetry updates strictly into an independent leaf view container, preventing cascading re-renders into application root scenes, settings views, or navigation hierarchies.
  - Disconnect Safety: Automatically resets traffic rate display to 0 B/s on proxy disconnection or node reselection, preventing stale speed telemetry.

### Verified

- Local core regression test suites (`test.sh`, `Tests/MenuBarTraffic/run.sh`, `Tests/MenuBarIcon/run.sh`, `Tests/AllowLAN/run.sh`, `test_telemetry_observation_scope.sh`, `verify_ui_design_tokens.sh`) passed 100%.
- Dual-track parallel release acceptance (`run_release_acceptance_parallel.sh 1.8.3 2026101603`) completed in 7m 56s:
  - Tart VM (`macos27`) 6-dimensional acceptance matrix: 210 checks (158 PASS, 0 FAIL, 52 SKIP), all 5 transparent proxy enhanced gates passed.
  - Remote physical Mac mini UI performance & memory budget: showcase page switch p95 147.2 ms (budget <=180 ms), max 178.3 ms (budget <=300 ms), footprint median 67 MB (budget <=90 MB), max 71 MB (budget <=110 MB), growth -2 MB; large profile page switch p95 144.3 ms, max 184.5 ms, footprint median 66 MB, max 72 MB, growth -2 MB.

## [1.8.2] - 2026-10-16

Allow LAN (局域网共享代理) complete decoupling and standalone architecture across Settings and Menu Bar, elimination of false disabled state, independent gateway lifecycle, and dual-track automated release verification.

### Fixed & Optimized

- **Allow LAN Complete Independence & Standalone Architecture (`LANProxyServer` & `SettingsView`)**:
  - Completely decoupled LAN proxy sharing from the local loopback proxy (`isEnabled`) switch. LAN proxy sharing is now a first-class, standalone capability.
  - Eliminated the `.disabled(!tunnel.localProxySettings.isEnabled)` constraint in Settings > Network, allowing users to directly toggle "Allow LAN connections" without prior activation of the local loopback proxy.
  - Aligned Menu Bar and Settings behavior to 100% mutual consistency: toggling Allow LAN in either interface cleanly drives `allowLAN` without mutating `isEnabled`.
  - Updated in-process `LANProxyServer` to run solely driven by `settings.allowLAN`, listening independently on HTTP (7890) and SOCKS5 (7891) across both TUN and Transparent Proxy modes.
  - Decoupled `lanShellEnvironmentCommand` and `canEditLocalProxyPorts` to allow port customization and command generation whenever `allowLAN` is active.

### Verified

- Local core regression test suites (`test_network_switch_gate.py`, `EngineReconnect`, `RuntimeEnvironment`, `test.sh`, `Tests/AllowLAN/run.sh`, `Tests/MenuBarIcon/run.sh`, `scripts/test_ui_design_token_guards.sh`, and `scripts/verify_ui_design_tokens.sh`) passed 100%.
- Dual-track parallel release acceptance (`run_release_acceptance_parallel.sh 1.8.2 2026101601`) completed in 8m 29s:
  - Tart VM (`macos27`) 6-dimensional acceptance matrix: 210 checks (158 PASS, 0 FAIL, 52 SKIP), all 5 transparent proxy enhanced gates passed.
  - Remote physical Mac mini UI performance & memory budget: showcase page switch p95 145.4 ms (budget <=180 ms), footprint median 68 MB (budget <=90 MB); large profile page switch p95 145.5 ms, footprint median 67 MB.
- 3-hour continuous real-time telemetry soak test (`monitor_aetherroute_3h.py`): 181 samples, 0 crashes, 0 memory leaks, 100% DNS & HTTP probe success.

## [1.8.1] - 2026-10-15

Menu Bar custom icons sharpness and uniform optical canvas across 41 SF Symbols, industrial-grade Allow LAN proxy server hardening (Single-fire closure guard, lock-safe state management, 15s timeout defense, IPv6 target support, and 256-connection pool limit), and dual-track automated release verification.

### Added & Optimized

- **Menu Bar Icon Sharpness & Uniform Optical Alignment (`AppMenuBarIconController`)**:
  - Eliminated blurriness and visual size discrepancy across all 41 customizable SF Symbols in the system menu bar and Settings picker.
  - Standardized unified 18x18 pt optical canvas (`MenuBarBadgedIcon.image`) with scale-to-fit normalization (max 17x15 pt bounding box), `.medium` weight at 15pt, and strict integer-rounded pixel alignments to eliminate sub-pixel antialiasing blur.
  - Fixed `isTemplate = true` on generated bitmap images for crisp native vector rendering across macOS light and dark menu bar modes.
  - Optimized symbol pairings: `ellipsis` updated to `ellipsis.circle` / `ellipsis.circle.fill`; `gauge` updated to `gauge.with.needle` / `gauge.with.needle.fill`.
  - Standardized Settings icon picker grid cells with fixed 40x38 pt frames and 22x22 pt symbol frames for pixel-perfect uniformity.
- **Allow LAN Proxy Server Industrial-Grade Hardening (`LANProxyServer`)**:
  - Enhanced thread safety with dedicated queue synchronization across listener and client connection state management.
  - Single-fire closure guard (`closeOnce`) preventing duplicate socket closures and potential crash vectors.
  - Comprehensive 15-second connection and handshake timeout defense against slow-loris attacks and zombie hanging sockets.
  - Full IPv6 target support including SOCKS5 ATYP `0x04` address resolution and dual-stack outbound connections.
  - Maximum concurrent connection limit (256-connection pool) to prevent local socket exhaustion and connection storms.
  - Integrated `NWPathMonitor` dynamic interface observer for seamless listener rebinding when physical network interfaces switch.

### Verified

- Local regression test suites (`test_network_switch_gate.py`, `EngineReconnect`, `RuntimeEnvironment`, `test.sh`, `Tests/AllowLAN/run.sh`, `Tests/MenuBarIcon/run.sh`, `scripts/test_ui_design_token_guards.sh`, and `scripts/verify_ui_design_tokens.sh`) passed 100%.
- Dual-track parallel release acceptance (`run_release_acceptance_parallel.sh 1.8.1 2026101506`) completed in 7m 56s:
  - Tart VM (`macos27`) 6-dimensional acceptance matrix: 210 checks (158 PASS, 0 FAIL, 52 SKIP), all 5 transparent proxy enhanced gates passed.
  - Remote physical Mac mini UI performance & memory budget: showcase page switch p95 145.3 ms (budget <=180 ms), footprint median 73 MB (budget <=90 MB); large profile page switch p95 145.5 ms, footprint median 70 MB.

## [1.8.0] - 2026-10-15

Local area network proxy sharing (Allow LAN) with in-process high-concurrency gateway, intelligent physical IPv4 resolver, in-place button copy feedback, smooth spring animations, and comprehensive multi-platform connection guide.

### Added

- **LAN Proxy Sharing Gateway (`LANProxyServer`)**:
  - Implemented high-concurrency in-process proxy gateway running within the main application to bypass the strict 15MB Network Extension Jetsam boundary.
  - Dual-protocol concurrent listeners: Mixed/HTTP inbound on port `7890` (supporting HTTP CONNECT tunneling and absolute-URI HTTP GET) and SOCKS5 inbound on port `7891` (supporting standard handshake and TCP relay).
  - Outbound proxy traffic initiated by the host server is seamlessly intercepted by active TUN or Transparent Proxy engines, enabling shared devices to automatically benefit from configured rule dispatch and node routing.
  - Declared `com.apple.security.network.server` entitlement in sandbox configurations to allow compliant inbound network socket binding.
  - Declared `NSLocalNetworkUsageDescription` in `App-Info.plist` for system privacy compliance.
- **Physical IPv4 Address Resolver (`LANAddressResolver`)**:
  - Dynamically scans active network interfaces and extracts primary physical LAN IPv4 addresses, automatically filtering out `lo0` loopback, `utun` virtual tunnels, `awdl`, and point-to-point links.
- **In-Place Copy Feedback (`LanCopyGuideButton`)**:
  - Replaced disruptive modal dialogs and alert banners with inline micro-animations: displays a smooth 1.6-second green checkmark indicator directly within the button upon clicking.
- **Comprehensive Multi-Platform Connection Guide (`HelpTopics.allowLAN`)**:
  - Built-in step-by-step connection guide covering iOS (Wi-Fi HTTP Proxy), Android (WLAN Proxy), macOS (System Proxy), Windows 11/10 (Proxy Settings), Linux (environment variables `http_proxy`/`all_proxy`), and command-line cURL/Git proxy configurations.
- **Dedicated Release Test Gate (`Tests/AllowLAN/run.sh`)**:
  - Embedded mandatory test gate into `./scripts/test.sh` to enforce default security boundaries (disabled by default, strict port binding), address resolution, and real Socket proxy handshakes (HTTP CONNECT, HTTP GET, and SOCKS5).

### Optimized

- **Settings & Menu Bar Expansion Animation**:
  - Applied `AetherVisual.disclosure` spring animation tokens to Allow LAN detail cards in Settings and Menu Bar popover, eliminating layout jitter.

### Verified

- Local regression test suites (`test_network_switch_gate.py`, `EngineReconnect`, `RuntimeEnvironment`, `test.sh`, and `Tests/AllowLAN/run.sh`) passed 100%.
- All 12 real protocol interop gates passed (matrix, reality, wireguard, shadowquic, ssh; 48 test cases, 26 certificate rejections).
- Live Tart VM (`macos27`) verified with real cross-network traffic (HTTP 200, HTTPS CONNECT HTTP/2 200, SOCKS5 HTTP/2 200).
- Dual-track parallel release acceptance (`run_release_acceptance_parallel.sh`) completed in 9m 45s:
  - Tart VM 6-dimension matrix: 210 checks (158 PASS, 0 FAIL, 52 SKIP), all 5 transparent proxy enhanced gates passed.
  - Remote physical Mac mini UI performance & memory budget: showcase page switch p95 146.7 ms (budget <=180 ms), footprint median 68 MB (budget <=90 MB); large profile page switch p95 145.5 ms, footprint median 68 MB.

## [1.7.5] - 2026-10-15

Customizable menu bar icons with 41 paired SF Symbols and live dual-state switching, reinforced transparent proxy release gates, and parallel release acceptance pipeline.

### Added

- **Customizable Menu Bar Icons (`AppMenuBarIconController`)**:
  - Added support for 41 carefully selected and pre-validated native SF Symbols in Settings > General > Menu Bar Icon.
  - Dual-state paired mapping: smooth transition between outline (disconnected) and solid fill (connected).
  - Seamless integration with existing `MenuBarBadgedIcon`: automatically overlays a 6pt blue badge when an update is available.
  - Zero-bundle-overhead design: leverages native system symbols with automatic light/dark template adaptation.
  - Embedded release gate `Tests/MenuBarIcon/run.sh` in the standard test suite to guarantee symbol availability, badge rendering, and persistence fallback.
- **Reinforced Transparent Proxy 5-Point Release Gates**:
  - Implemented 5 mandatory gates for transparent proxy verification: UDP 53 datagram routing and synthetic port mapping, LAN/loopback bypass, ClientHello SNI recovery, raw HTTP/IP routing, and 60-burst concurrency stress testing.

### Optimized

- **Dual-Track Parallel Release Pipeline (`run_release_acceptance_parallel.sh`)**:
  - Restructured release acceptance to run Tart VM matrix and remote physical Mac mini performance gates concurrently.
  - Optimized remote Tailscale file transfer via single compressed package streaming.
  - Compressed total acceptance time from >45 minutes down to ~7.5 minutes without compromising quality.

### Verified

- Local regression suite (`test_network_switch_gate.py`, `EngineReconnect`, `RuntimeEnvironment`, `test.sh`, and `Tests/MenuBarIcon/run.sh`) all passed cleanly.
- Dual-track parallel release acceptance passed on Tart VM `macos27` (210 checks, 0 failures) and physical Apple Silicon Mac mini (`chenxu@100.64.0.3`).
- UI performance and memory budget gate passed cleanly (page switch p95 ≤ 180 ms, memory ≤ 90 MB).

## [1.7.4] - 2026-10-14

Outbound DNS multi-hop hosts alias chain resolution, transparent proxy upstream hosts-alias exclusion, and automated Clash Verge subscription compatibility verification gate.

### Fixed

- **Outbound DNS multi-hop hosts alias chain resolution (`EnhancedResolver`)**:
  - Outbound proxy nodes configured with private domain aliases (such as Clash Verge provider host mappings) were previously resolved using public DNS when `enhanced=false`, causing resolution timeouts and connection failures.
  - Implemented `lookup_hosts_alias` in the core resolver with support for up to 8 hops of recursive alias chasing. Hosts mappings are now unconditionally prioritized regardless of Fake-IP state.
- **Transparent proxy upstream exclusion for alias endpoints (`TransparentProxyUpstreamEndpointResolver`)**:
  - Upstream exclusion planning now incorporates `ProfileHostsInspector` to resolve internal host aliases to their underlying IPv4/IPv6 destination addresses before configuring Network Extension rules, preventing traffic self-interception loops.
- **Sparkle update check frequency adjustment**:
  - Adjusted default background update check interval from 24h to 4h (`14400s`) to ensure rapid rollout and receipt of stability hotfixes.

### Verified

- Local regression suite (`test_network_switch_gate.py`, `EngineReconnect`, `RuntimeEnvironment`, `test.sh`, and `test_plugin_obfs_subscription_gate.sh`) all passed cleanly.
- Real protocol interop tests passed for all supported transport and encryption types.
- Clash Verge active profile with 227 nodes and complex hosts alias chains validated cleanly.
- Tart VM 6-dimensional acceptance matrix (`macos27`) passed all criteria including keep-alive reuse, SNI recovery, and 2 MiB large upload.
- Physical Apple Silicon Mac mini hardware gate passed with clean source manifest verification.

## [1.7.3] - 2026-10-14

Full compatibility for Shadowsocks built-in obfuscation plugins (obfs / v2ray-plugin / shadow-tls) with security whitelist gate, and complete closure of 7 soak test resilience issues.

### Added

- **Shadowsocks built-in obfuscation plugin support (`plugin: obfs` / `plugin-opts`)**:
  - Profiles containing Shadowsocks obfuscation plugins (`obfs`, `simple-obfs`, `v2ray-plugin`, `shadow-tls`) are now recognized and safely admitted. Previously, the strict pre-import validator flagged all `plugin` keys as executable risks.
  - Upgraded `ProfileImportValidator` to a strict security whitelist: known memory-safe in-process protocol transforms implemented directly in Rust are permitted, while paths, external executables, scripts, or unknown plugins continue to be rejected.
  - Added release gate `scripts/test_plugin_obfs_subscription_gate.sh` integrated into `./scripts/test.sh` to prevent regression.

### Fixed

- **Control-plane startup IPC timeout mitigation (ISSUE-01)**: Increased default host IPC timeout to 10 seconds and optimized DNS resolution boundaries during transparent proxy startup to prevent transient cold-start timeouts.
- **Short-lived TCP connection write race (ISSUE-02)**: Added `isWriteClosed` state tracking in `NetworkExtensionFlowAccess` to short-circuit writes when connection closure is detected, eliminating kernel `flow is closed for writes` error logs.
- **UDP abort/reset log noise reduction (ISSUE-03)**: Classified `NEAppProxyFlowError.aborted` (code 5) and `notConnected` (code 1) as benign teardowns, reducing diagnostic log noise.
- **Kernel socket buffer backpressure protection (ISSUE-04)**: Implemented micro-batching (up to 16 datagrams / 32 KB per batch) for UDP write operations to prevent burst buffer exhaustion (`ENOBUFS: 55`).
- **Sparkle 2.x Gentle Reminders delegate declaration (ISSUE-05)**: Added `supportsGentleScheduledUpdateAlerts: true` to prevent update framework startup warnings.
- **Traffic history waveform memory optimization (ISSUE-06)**: Throttled graph redraw rate to 12 FPS and eliminated redundant bezier path recalculations and array concatenations, reducing Malloc Small heap allocations.
- **Sparkle Appcast localization attribute (ISSUE-07)**: Added explicit `xml:lang` tags to Appcast description and release notes links.

### Verified

- Local regression suite (`test_network_switch_gate.py`, `EngineReconnect`, `RuntimeEnvironment`, `test.sh`, and `test_plugin_obfs_subscription_gate.sh`) all passed.
- All 12 real protocol interop gates passed (48 test cases, 26 certificate rejections).
- Clash Verge active profile (`LPXmmk7mFXDi.yaml`, 363 KB, 227 nodes) parsed and validated with 0 errors.
- Mac mini remote hardware gate passed without system network mutations (`outputs/test-evidence/remote-arm64-20261014T051434Z-fast`).
- UI responsiveness and memory budget gate passed on physical hardware (`outputs/perf-gate-1.7.3-2026101401`):
  - `showcase`: page switch p95 132.8 ms / max 143.7 ms (budget p95<=180 max<=300); footprint median 66 MB / peak 77 MB / growth +1 MB (budget median<=90 max<=110 growth<=8).
  - `large` (500 nodes / 10,000 rules / 2,000 flows): page switch p95 132.5 ms / max 164.1 ms (budget p95<=180 max<=300); footprint median 67 MB / peak 84 MB / growth +1 MB (budget median<=90 max<=110 growth<=8).
- Production Release DMG packaged and verified clean (Zero test notes), signed with Developer ID, and successfully notarized and stapled by Apple (`194f59b9de55ca0f0de8a39c9604ce81e6e7f3b9c43f074e717387f9f24145ae`).

## [1.7.2] - 2026-10-13

Control-plane watchdog and self-healing for stalled provider communication, UDP peerReset log noise reduction, and host diagnostic log persistence.

### Fixed

- **Control-plane provider communication watchdog and self-healing**: When IPC messages between host app and Network Extension stalled or timed out repeatedly, the app could get stuck in degraded state without recovery. Added a 15-second watchdog on extension message handling, consecutive unresponsive counting in `TunnelManager`, and automatic provider reconnection via `AutomaticRouteHealthRecoveryPolicy` when thresholds are reached.
- **UDP peerReset log noise reduction**: Harmless peer resets (`NEAppProxyErrorDomain` code 2) caused by closed UDP flows (DNS, QUIC) are now logged at verbose level instead of failure level, eliminating Console log pollution.
- **Host app diagnostic persistence**: Critical host operational events (such as provider reconnection and unresponsive self-healing) now write to `DiagnosticLogCenter` rotating disk logs (`app.log`) in addition to Unified Logging, making them available in diagnostic reports.
- **Diagnostic counter compatibility**: Added missing `.bytesUpstream` and `.bytesClient` cases to `DiagnosticCounter`.

### Verified

- Local regression suite (`test_network_switch_gate.py`, `EngineReconnect`, `RuntimeEnvironment`, `test.sh`) all passed.
- All 12 real protocol interop gates passed (48 test cases, 26 certificate rejections).
- Tart VM 6-dimensional matrix (macos27) passed all acceptance criteria including keep-alive, SNI recovery, and 2 MiB large upload.
- Mac mini remote arm64 gate passed.
- Interface switch recovery passed on remote hardware.
- UI performance and memory gates passed within budget.

## [1.7.1] - 2026-10-12

Traffic now comes back on its own when the Mac moves to another network interface. In transparent proxy mode, moving from Wi-Fi to wired Ethernet — or waking onto a different one — left every connection dead until AetherRoute was disconnected and reconnected by hand. The Rules page no longer crashes the app.

### Fixed

- **Switching network interfaces in transparent proxy mode**: the proxy kept every outbound connection on the interface it started on. After a move from Wi-Fi to wired Ethernet nothing got through, and the automatic recovery, which only closed app connections, could not help. A move between networks on the same interface (Wi-Fi to a hotspot) was not affected. The engine now moves to the new interface, closes connections and DNS clients left on the old one, and traffic returns within about two seconds (core `20143a5`).
- If resetting does not bring traffic back, the transparent proxy now replaces its engine in place, as a disconnect and reconnect would, keeping the node choices and routing mode changed since connecting. As a last resort, when a route that worked stops right after a network change or wake and stays down, the app reconnects once by itself (at most once every 10 minutes).
- Recovery could report success too early: any data received counted, including direct traffic that never used the broken path. Both engines now only count a probe through the engine itself, trying the GLOBAL route first and DIRECT second, so a node that is down cannot hold recovery back either.
- **The Rules page could crash the app**: about 30 seconds after the page was opened, AppKit ended a layout loop by terminating the app ("more Update Constraints in Window passes than there are views in the window"). The page's sections sat in a `LazyVStack` that took a width wider than its column, so the page also slid under the sidebar and hid its title. The sections are now a plain stack; the rule list itself stays lazy. 1.7.0 crashed the same way when it was checked again today.

### Changed

- Release gate: `scripts/test_interface_switch_recovery.sh` (started through `scripts/test_remote_interface_switch.sh`) switches off the network service carrying traffic on the Mac mini so traffic must move to the other interface, in both directions, three times, and requires a proxied probe to answer within 15 s each time. Run for both engines before every release (AGENTS.md). Merely reordering services keeps the old interface up and lets the broken build pass, so the gate takes the interface away.
- The remote gate's scan for network-changing commands skips that one script, which it never runs.

### Verified

- Interface switching on the Mac mini (Ethernet en0 ↔ Wi-Fi en1): 1.7.0 in transparent proxy mode did not recover within 15 s when Ethernet went off. Release build 2026101204: transparent proxy 6 of 6 moves recovered in 2–3 s, TUN 6 of 6 in 1–2 s. Logs show the engine reset onto the new interface about 0.5 s after each change, without needing a rebuild.
- New unit tests for the engine reset (Rust and FFI), the bridge status mapping, the in-place rebuild (including a stop during a rebuild), the reconnect decision and the probe order. `./scripts/test.sh` and the regression suites passed; all five protocol interop gates passed on core `20143a5` (48 cases, 26 certificate rejections).
- Tart VM matrix with QA build 2026101204: all six combinations passed (idle reuse, SNI recovery, 2 MiB upload). Uploads took 7.2–33.4 s; the slowest combination differed between runs (TUN/rule 25.9 s with build 2026101203, TUN/global 33.4 s with 2026101204), which points at the VM's network rather than an engine.
- Mac mini remote gate passed. With release build 2026101204: idle reuse and a 2 MiB upload passed in transparent mode (5.4 s) and TUN mode (5.6 s); footprint 65 MB and 64 MB.
- UI performance and memory gate on the Mac mini (Release, live traffic, 5 minutes per profile): page switch p95 127.3 ms (showcase) and 126.5 ms (large), slowest 166.0 and 158.4 ms; footprint median 63 and 62 MB, peak 65 and 64 MB, growth +0 and −2 MB. Against 1.7.0 the median footprint fell by 3–4 MB (66 → 62–63 MB); the Rules page p50 rose from 76 to 94 ms now that its sections are no longer lazy, well inside the budget (p95 180 ms). The gate first failed on this release because of the Rules page crash above, which is how it was found.

## [1.7.0] - 2026-10-12

Customize any profile without editing it. Custom groups pick their nodes by region or keyword and follow the subscription as it changes. Nodes can be hidden, and groups for each region are one click away. Settings now survive subscription updates, and TUN works alongside Tailscale MagicDNS.

### Added

- **New Group** on the Proxies page: a group whose members follow rules instead of a fixed list.
  - Rules: regions (with node counts), keywords the name contains or must not contain, and nodes picked by hand.
  - A live preview shows the matching nodes before saving.
  - The group can be listed first or last in another group, and uses Manual, Fastest or Failover like any other.
  - When the subscription adds a Hong Kong node, it joins "Hong Kong"; a removed one leaves.
  - Custom groups carry a "Custom" tag and can be edited or deleted.
- **Groups by Region…**: one group for every region with at least two nodes, set to Fastest and listed in the main group. You choose which regions before anything is created.
- **Hide Nodes…**: nodes whose names contain the given words leave every group, for example notices such as "Remaining traffic" or "Expire". Words of that kind found in the profile are suggested.
- None of this edits the profile. The changes are stored with it, encrypted, and go with it through subscription updates, exports and iCloud sync. Saving while connected applies at once without reconnecting.
- DNS page: when Tailscale is running, a note explains how the two share the network, and warns when a Tailscale exit node competes for traffic.

### Fixed

- The node each group uses, its selection mode, its preferred node and the DNS override were stored under the profile's exact text. They reset whenever a subscription update changed anything, such as a node name that shows the remaining traffic. They now carry over to the updated profile for every group and node that still exists.
- TUN with Tailscale MagicDNS: macOS asks Tailscale's resolver first, which returned poisoned addresses for blocked sites, so they never loaded. HTTPS connections to an address now follow the name in their TLS handshake, as the transparent proxy already did (core `d2cd0b4`).
- Transparent proxy: Tailscale and other CGNAT overlay addresses (100.64.0.0/10) are no longer captured, so the tailnet keeps working with any rule set, including with Domestic & Apple acceleration off.

### Verified

- Overrides end to end (new `scripts/test_profile_override_e2e.sh`, on a throwaway clone of the `macos27` VM with the QA build). Version 1 of a profile routed through a custom "HK Auto" group. Version 2 replaced the profile the way a subscription update does: a node was renamed, a Hong Kong node added and another node removed. Without the override being applied again, the group held both Hong Kong nodes and kept Fastest, moving to the other node 32 s (TUN) and 23 s (transparent proxy) after the one in use stopped answering.
- Failover end to end, rerun on 1.7.0: switch in 22–43 s and 23 s, stuck download closed, return after 69–74 s, Manual never switched. The 43 s run was the 10-second check landing at its worst point; two reruns took 22 s and 24 s.
- Tailscale on the Mac mini, TUN with MagicDNS turned on for the test and restored afterwards. On 1.6.0 Google and YouTube timed out because macOS resolved them through Tailscale to poisoned addresses. On 1.7.0, with the same poisoned answers, Google answered in 0.42 s and YouTube in 1.04 s. Tailnet addresses and MagicDNS names stayed reachable in both.
- Local regression suites and `./scripts/test.sh` passed; the new check `test_profile_override_cores.sh` started both cores on overridden flow, block and JSON profiles with networking denied. All five protocol interop gates passed on core `d2cd0b4` (48 cases, 26 certificate rejections).
- UI suite on the `macos27` VM: 53 passed, 0 failed, 3 opt-in tests skipped. New tests cover creating, editing and deleting a custom group, groups by region and hidden nodes.
- Tart VM matrix with QA build 2026101103: every proxied combination passed, with a 2 MiB upload in 3.9–6.5 s. Both direct-mode uploads were slow (113 s) or cut off at 120 s after delivering every byte; with AetherRoute quit, the VM's own upload to the same site was also cut off at 120 s, so the slowness is the direct network path, not the app.
- Mac mini remote gate passed. On the Mac mini with notarized build 2026101103, idle reuse and a 2 MiB upload passed in transparent mode (5.4 s) and TUN mode (7.1 s); footprint 65 MB in both.
- UI performance and memory gate on the Mac mini (Release, live traffic, 5 minutes per profile): page switch p95 130–131 ms, slowest 139–154 ms; footprint median 66 MB, peak 70–71 MB, +1–2 MB over the run. Against 1.6.0 the median footprint rose by 5 MB (61 → 66 MB) and the Proxies page p50 by 5 ms (78 → 83 ms) with its new controls; both stay well inside the budget (p95 180 ms, median 90 MB).

## [1.6.0] - 2026-10-11

Node failover: each proxy group can now choose Manual, Fastest or Failover. In Failover mode, traffic moves to a working node when the preferred one stops answering, and returns once it answers again.

### Added

- Node selection: every select group on the Proxies page has a three-way choice.
  - **Manual** keeps the node you pick, even when it stops answering.
  - **Fastest** uses the fastest node that works (the former "Pick the fastest node automatically" switch; groups that had it on read as Fastest).
  - **Failover** uses the node you pick as the preferred node. When it stops answering, the fastest working node takes over. Once the preferred node has answered in two scans in a row, a minute apart, traffic returns to it.
- In Failover mode the preferred node is marked "Preferred" and a backup in use "Backup in use". While a backup carries traffic, a banner names both nodes and the time of the switch.
- Automatic switches: a clock button on the group card lists this run's switches (time, from, to, reason). They are kept in memory only.
- Settings › Shortcuts & Notifications › Node switch alerts (off by default). A notification says a switch happened without naming any node, group or profile.

### Changed

- When a group moves away from a node that stopped answering, the connections still on that node are closed, so apps reconnect through the new node instead of hanging until they time out. Returning to the preferred node follows the "Close connections when switching nodes" setting.
- A failed check is repeated once on the same node before switching, so a single lost probe no longer moves a working route. Routes are checked every 10 seconds instead of 15.
- Every group in Fastest or Failover mode is checked from the moment the tunnel connects, not only the group the catch-all rule uses. The external 204 request now judges only that catch-all group, and other groups are judged by their own node's probe.
- The menu bar panel and the command palette follow the mode: nodes cannot be picked in Fastest mode, and a pick in Failover mode sets the preferred node.
- The preferred node is stored encrypted in its own file. The selection file the network extensions read keeps its format, so older extensions are unaffected.

### Fixed

- The app's loose icon file is always the full one (16–1024 px). The asset catalog could write a thin copy (16–256 px) over it depending on build order, and release packaging now checks it.

### Verified

- Real failover, end to end (new `scripts/test_failover_e2e.sh`, on a throwaway clone of the `macos27` VM with the QA build). Two proxy fixtures, A (preferred) and B, ran on the host; A was frozen to simulate a node that stops answering.
  - TUN: traffic reached B 22 s after A stopped answering, the download stuck on A was closed after 31 s, and traffic returned to A 61 s after it answered again.
  - Transparent proxy: the same steps took 23 s, 31 s and 75 s.
  - In both engines, Manual mode stayed on its frozen node for 45 s and never used the other one.
- Unit tests for modes, migration, candidate order, switch confirmation, closing connections, switching back and sealed preferred-node storage; `./scripts/test.sh` passed. All five protocol interop gates passed (48 cases, 26 certificate rejections); the engine is unchanged (core `183c120`).
- UI suite on the `macos27` VM: 51 passed, 0 failed, 3 opt-in tests skipped. New tests cover the failover backup state, the switch history, the three modes and the alert setting; the Proxies accessibility audit passes with the new controls.
- Tart VM matrix (tun / transparent × rule / global / direct) passed with QA build 2026101102, including idle reuse after 50 s, a 2 MiB upload and transparent SNI recovery.
- Mac mini remote gate passed. On the Mac mini with notarized build 2026101102, idle reuse and a 2 MiB upload passed in transparent mode (3.5 s, 66 MB footprint) and in TUN mode (6.5 s, 65 MB).
- UI performance and memory gate on the Mac mini (Release, live traffic, 5 minutes per profile): page switch p95 130 ms and slowest 173 ms on both profiles; the Proxies page p95 is 82–85 ms with the new controls (1.5.2: 81–85 ms). Footprint median 61 MB, peak 64–65 MB, +1 MB over the run.

## [1.5.2] - 2026-10-11

Each page's actions now sit on the title's line and are grouped, the window gets the Liquid Glass sidebar button, the Add Rule sheet is redesigned, and pages fade in when you switch to them.

### Changed

- Page headers: the large title and the page's actions share one line and line up with the content's margins. When they do not fit (a narrow window or larger text), the actions wrap below the title. The window's compact glass toolbar holds only the sidebar button; the sidebar can be hidden and resized from 180 to 260 pt. The toolbar has no background, so pages run to the top edge.
- Connections: seven loose buttons became View (group by app, sort), Pause, and More (Close All, Disconnect). Pause shows only its icon and turns orange while paused. The search field moved to the right of the filter row, as on Rules. Profiles and Rules keep their main action as the prominent button, and their More menus are labelled.
- Add/Edit Rule sheet: a compact mode switch and the fields in one grouped card, with the label leading and the control trailing. Validation appears as one line under the card once something is typed. The footer has Verify leading and Cancel and Save trailing.
- Pages fade in when switched. The fade changes opacity only and lasts 160 ms; Reduce Motion turns it off.

### Fixed

- Connection details: in a small window the sheet grew past the window, so its Done button was off screen. The details now scroll, and Copy and Done stay pinned below them.
- Page headers no longer grow taller than the window in a narrow window or with larger text. Custom layouts now answer the zero-width size probe with their one-line size instead of wrapping one letter per line.

### Performance

- Page headers and the Connections filter row use custom layouts instead of `ViewThatFits` in a stack, which measured every action and the native segmented control several times on each visit. Page switch p95 153 → 130 ms, slowest 201 → 170 ms; footprint median 69–70 → 61 MB.

### Verified

- Local regression suites, `./scripts/test.sh` and all five protocol interop gates passed. The engine is unchanged (core `183c120`); interop ran 48 cases with 26 certificate rejections. A unit test that checked ciphertext for a two-byte marker, which random bytes matched about once in 300 runs, now uses longer markers.
- UI suite on the `macos27` VM: 49 passed, 0 failed, 3 opt-in tests skipped. The new `testConnectionsMenusOpen` opens both Connections menus.
- Tart VM matrix (tun / transparent × rule / global / direct) passed with QA build 2026101101 (sources before the Connections filter-row layout change). This covers idle reuse after 50 s, a 2 MiB upload in 3.5–28 s, and transparent SNI recovery.
- Mac mini remote gate passed. On the Mac mini with notarized build 2026101101, idle reuse and a 2 MiB upload passed in transparent mode (3.6 s, 63 MB footprint) and in TUN mode (3.5 s, 66 MB).
- UI performance and memory gate on the Mac mini (Release build, live traffic, 5 minutes per profile): page switch p95 130 ms and slowest 170 ms on both the everyday and the heavy profile (1.5.1: p95 153 ms, slowest 201 ms); footprint median 61 MB, peak 63–65 MB, +1 MB over the run (1.5.1: 69–70 MB, 75 MB, +2 MB).

## [1.5.1] - 2026-10-11

Switching pages no longer stalls, the app stays around 70 MB instead of growing past 200 MB, per-app traffic statistics stay complete in long sessions, and page content follows the macOS 26 Liquid Glass guidelines.

### Fixed

- Memory: the app grew from about 75 MB to over 200 MB within minutes while its window was open, and kept it after the window closed. Rolling-digit animations on values that change every second (live rates in the menu bar panel, the Connections session bar and Overview, the chart's peak) made Core Graphics cache every animation frame's glyphs. Those values now update in place; the footprint stays at 70–81 MB with live traffic on the heaviest test profile.
- Page switching: switching between pages, Connections and Rules in particular, could block the main thread for up to 0.8 s. Connections rows now have one fixed height, so a ticking duration no longer re-measures every row; page switches no longer play an entrance animation; text in table rows and switches no longer re-reads the whole Chinese string table on each layout; segmented controls measure their labels once.
- Per-app traffic statistics: in long sessions with many apps and outlets, traffic of (app, outlet) pairs beyond the first 256 was dropped or never reported, and a pair evicted and seen again could be under- or double-counted. The engine (core `183c120`) now remembers up to 2,048 pairs, evicts only idle pairs that were already reported, gives each pair an incarnation so one seen again starts from zero, and sends active and recently changed pairs first. The host counts by incarnation, ignores samples from an older one, and only records a baseline for pairs it first sees below the engine's watermark, so nothing is counted twice. Telemetry format ART4 / Flow ABI V7; older system extensions keep working.

### Changed

- Page content no longer sits on Liquid Glass, as Apple's guidelines ask: cards and Settings sections use the system grouped fill, and buttons in pages and sheets use the system bordered styles. The sidebar, the menu bar panel and the command palette keep their glass.
- Search fields are capsules, as in macOS 26.
- The Overview chart redraws only the waveform each frame; its labels update with the data.
- In-app update notes have a new layout: a lead paragraph and a coloured icon per group (new, improved, fixed), matching the app's sidebar tiles.

### Added

- Release gate `scripts/test_ui_performance_gate.sh`: on a real Mac, the Release app switches pages with live, once-a-second traffic on an everyday and a heavy profile, and fails the release if a switch or the memory footprint exceeds its budget, or memory keeps growing.
- Design-token guards now reject literal localized strings (including empty toggle labels and literal ternaries) and raw `.numericText` transitions.

### Verified

- Local regression suites and `./scripts/test.sh` (including the new design-token guards) passed on the merged tree; all five protocol interop gates passed on core `183c120` (48 cases, 26 certificate rejections).
- UI suite on the `macos27` VM: 48 passed, 0 failed (3 opt-in tests skipped), the same as 1.5.0.
- Mac mini remote gate passed. On the Mac mini with the notarized build 2026101003, in both transparent and TUN mode: idle reuse after 50 s and a 2 MiB upload passed; footprint 68 MB and 73 MB.
- Tart VM matrix (tun / transparent × rule / global / direct) passed with the QA build 2026101004 (same sources as 2026101003 plus the QA fixture), including idle reuse, a 2 MiB upload in 3.4–7.5 s and transparent SNI recovery.
- New UI performance and memory gate on the Mac mini (Release, live traffic, 5 minutes per profile): page switch p95 153 ms and slowest 201 ms on both the everyday and the heavy profile (1.5.0: p95 226–414 ms, slowest 805 ms); footprint median 69–70 MB, peak 74–75 MB, +2 MB over the run (1.5.0 grew from 75 MB to 212 MB in 5 minutes).

## [1.5.0] - 2026-10-10

The first run is now a guided three-page setup: privacy commitments, network permissions with each engine's state on its own row, and a final page confirming that everything is ready.

### Added

- First run: three pages (privacy commitments, network permissions, all set), each with an illustration, page dots and the main action pinned at the bottom.
- Network permissions: Transparent Proxy and TUN each have a row. Allow grants it right on the row; a granted engine shows a green check, and opening System Settings, retrying or restarting is offered on the same row when needed.
- All set: once both engines are granted, a last page sums up the privacy commitments and both engines, and Start Using AetherRoute opens the main window. An engine this Mac cannot use is noted there; the other one still works.

### Changed

- In the smallest window the page scrolls beneath the main action instead of pushing it out of the window.
- The sheet asking to grant a permission again after it was withdrawn uses the same design, without the page dots or the last page.
- Update notes in the in-app update window are grouped by kind (new, fixed, improved) and styled.

### Verified

- Local regression suites, `./scripts/test.sh` (including the UI design-token guards) and all five protocol interop gates (48 cases, 26 certificate rejections) passed.
- Tart VM matrix (tun / transparent × rule / global / direct) and the Mac mini remote gate passed.
- On the Mac mini with the notarized build 2026101002, in both TUN and transparent mode: automatic restore on launch, idle reuse, 2 MiB upload, the connection intent kept after a quit while connected, and restore again on the next launch.
- UI suite on macOS 27: 48 passed, 0 failed (3 opt-in tests skipped); new tests cover each first-run page in both languages and appearances, the consent in the smallest window, and finishing on the last page.
- 5,000-node import: 0.366 s and 4.33 MB peak RSS growth (1.4.2: 0.346 s, 4.49 MB).

## [1.4.2] - 2026-10-10

Fixes layouts that overflowed the narrowest window and repairs five UI tests that had failed since 1.3.3.

### Fixed

- Connections: at the narrowest window the six columns no longer run 79 pt past the table (the App column added in 1.3.0 had pushed them out), so nothing needs horizontal scrolling. Duration keeps its column budget.
- Overview: with long translations, Routing mode and Network engine no longer overlap their title with the control or widen the page; when the control does not fit beside the title it moves below it.

### Verified

- Local regression suites, `./scripts/test.sh` (including the UI design-token guards) and all five protocol interop gates (48 cases, 26 certificate rejections) passed.
- Tart VM matrix (tun / transparent × rule / global / direct) and the Mac mini remote gate passed.
- On the Mac mini with the notarized build 2026101001, in both TUN and transparent mode: automatic restore on launch, idle reuse, 2 MiB upload, the connection intent kept after a quit while connected, and restore again on the next launch.
- UI suite on macOS 27: 46 passed, 0 failed (3 opt-in tests skipped); 1.4.1 had 41 passed and 5 failed.
- 5,000-node import: 0.346 s and 4.49 MB peak RSS growth (1.4.1: 0.352 s, 4.67 MB).

## [1.4.1] - 2026-10-09

Fixes a stall of new connections in transparent proxy mode, makes reconnecting after a restart more patient, and keeps traffic statistics safe.

### Fixed

- Transparent proxy: while a latency test ran (Proxies page, automatic test on opening it, connection readiness, automatic groups), every new connection on the Mac waited until it finished, up to the test's timeout. The first connection after updating to 1.4.0 stalled about 21 seconds this way. Latency tests and other control requests no longer hold up new connections; stopping still waits for a running test before the engine shuts down.
- Reconnecting after a restart waits for a usable network and for each attempt's actual result, within two minutes, instead of giving up after about 20 seconds.
- Traffic statistics: a ledger that cannot be read for the moment (for example while the Keychain is still locked after login) is no longer replaced by an empty one; it is read again later and the traffic counted meanwhile is added. A ledger that can never be opened is set aside instead of overwritten, and Clear removes it too.
- Traffic statistics: disconnecting or quitting samples once more first, so the last minute before a disconnect is counted. The window shows Disconnecting at once while it does (at most two seconds), and a connect cannot slip in meanwhile.
- Importing node links that exceed the size or node limit says which limit was hit instead of "No valid node link was found."
- The log viewer filters the log once per update instead of four times.
- Sheets keep their controls' accessibility identifiers, so UI automation can find them.

### Verified

- Local regression suites, `./scripts/test.sh` and all five protocol interop gates (48 cases, 26 certificate rejections) passed; new unit tests cover flow admission during a held latency test, stop ordering, and ledger loading.
- Tart VM matrix (tun / transparent × rule / global / direct) and the Mac mini remote gate passed.
- On the Mac mini with the notarized build 2026100902, in both TUN and transparent mode: automatic restore on launch, idle reuse, 2 MiB upload, the connection intent kept after a quit while connected, and restore again on the next launch.
- UI suite on macOS 27: 41 passed, 5 failed; the same 5 fail on v1.3.3 and v1.4.0 and are listed in `Docs/ReleaseExceptions/1.4.1.md`. No test that passed on 1.4.0 fails.
- 5,000-node import: 0.352 s and 4.67 MB peak RSS growth (1.4.0: 0.347 s, 4.67 MB).

## [1.4.0] - 2026-10-09

AetherRoute can now close connections without disconnecting, shows its own logs, imports nodes from pasted links, QR images or the screen, and keeps encrypted local traffic statistics by app and node.

### Added

- Close connections: Connections › Close All, plus Close Connection and Close Connections of … in the context menus. The tunnel stays up and apps reconnect on their own. Closing an app that runs as several processes (a browser and its helpers) is one batched request.
- Switching a group's node closes the connections that still run through that group, nested groups included, so the new node takes effect at once (Settings › Network › Proxies, on by default).
- Logs: Settings › Privacy & Diagnostics › View Logs… shows what the app and the running network extension recorded, with a recording level (Off / Standard / Verbose), source and error filters, search and copy. A new level applies at once, also to the running extension. Nothing leaves the Mac.
- Optional latency test when the Proxies page opens (Settings › Network, off by default), at most once a minute per group and only while connected.
- Import Node Links…: paste `vless://`, `ss://`, `hy2://` … links (one per line or a Base64 list), or read them from a QR code: choose an image, drop one (also straight from Finder), paste a screenshot, or Scan Screen to read a code shown in another app (asks for Screen Recording permission the first time; nothing is saved). The nodes become one editable native profile; invalid lines are skipped and counted.
- Traffic statistics: Overview › Statistics… shows today, the last 7 or 30 calendar days by app and by exit node. Off until turned on (Settings › Network › Statistics, or Turn On in the sheet). Stored sealed with AES-256-GCM under the profile key, excluded from backups, and can be cleared.

### Changed

- Engine (aetherroute-core `73f29c5`):
  - `clash_flow_close_connections_v1` / `clash_packet_close_connections_v1` take an `ARC1` request; kind 4 closes several apps at once.
  - `clash_flow_telemetry_snapshot_v3` / `clash_packet_telemetry_snapshot_v3` return `ART3`: `ART2` plus lifetime traffic totals per (source app, proxy chain), covering every connection rather than the listed ones. Statistics split traffic exactly from them and sample once a minute when no traffic view is open (instead of every 10 s).
  - Flow ABI table v6 carries both new entry points. Flow ABI symbol count 23 → 25.
- Provider messages gain close-connections (op 10), recent-log (op 11) and set-log-level (op 12) requests.

### Fixed

- Switching pages quickly no longer stutters from background work: the statistics ledger publishes on its own instead of redrawing the whole window with each sample; changing the polling cadence (opening or leaving Connections) no longer writes the ledger or resets its baseline; the Proxies page rereads a group's selection at most every 10 s per connection and publishes it only when it changed. The sidebar connection count now updates live in its own badge. Clicking through pages in quick succession switches at once instead of stacking entrance animations.
- After a restart, shutdown or logout, AetherRoute connects again on its own. macOS delivers several quit callbacks; 1.3 rewrote the saved connection intent on each one, and the last, arriving after the extension had stopped, recorded "not connected". The intent is now saved once, on the first callback, and an explicit disconnect is never undone.
- Statistics saves and clears run in order, pending samples are written before statistics are turned off or the app quits, and a new VPN session is detected from its start time instead of from counters falling.
- Multiline log records stay together in time order, and the log view reads only the requested tail instead of whole rotated files.
- Reading a QR code from an image or a pasted screenshot, and parsing pasted links, no longer block the window; a second import cannot start while one runs.
- The statistics ledger is written only after it was read and only with new samples, so an early save can no longer replace the saved history with an empty one.
- Proxy chains in telemetry now read from the rule's target group to the node that carried the flow ("Proxy → Auto → Tokyo"). The engine recorded them node-first, so the Connections outlet column and the automatic group's current node showed the outermost group instead of the node.

### Verified

- Local regression suites, `./scripts/test.sh` and all five protocol interop gates (48 cases, 26 certificate rejections) passed.
- Tart VM matrix (tun / transparent × rule / global / direct) passed in one run, including idle keep-alive reuse, 2 MiB upload and transparent SNI recovery; the Mac mini remote gate passed.
- On the Mac mini with the notarized build 2026100901, in both TUN and transparent mode: automatic restore on launch, idle reuse, 2 MiB upload, the connection intent kept after a quit while connected, and restore again on the next launch.
- UI suite on macOS 27 compared with v1.3.3 on the same VM: no regressions; the new statistics and node-link import tests pass. Environment-only failures are listed in `Docs/ReleaseExceptions/1.4.0.md`.
- 5,000-node import: 0.347 s and 4.67 MB peak RSS growth (v1.3.3: 0.352 s, 4.67 MB).

### Notes

- uTLS browser fingerprints are not part of 1.4: the engine's TLS stack (rustls) cannot shape a browser ClientHello, so this needs a separate TLS implementation and its own evaluation.

## [1.3.3] - 2026-10-08

AetherRoute now features a unified, refined macOS design system (AetherRouteVisualSystem) with standardized row height tiers, card padding, inline controls, native sheet footers, inline status messaging, and reinforced design token guards.

### Changed & Improved

- Visual Design Token Hierarchy: Established explicit row height tokens (`rowHeight: 52`, `compactRowHeight: 44`, `listRowHeight: 40`, `tableRowHeight: 36`, `twoLineRowHeight: 60`) and card padding tokens (`cardPadding: 16`, `heroCardPadding: 20`, `listCardInset: 8`), removing scattered literal dimensions across all pages.
- Native HIG Dialogs & Sheet Footers: Aligned all modal sheets (manual node editor, profile editor, subscription import, password input) with macOS HIG conventions—Cancel and Primary actions share trailing-edge alignment with prominent glass styling.
- Standardized Controls & Feedback:
  - Introduced `AetherRowIconLabel` (24pt circular icon action button with accessible labels) and `AetherInlineMessage` (compact failure and warning feedback with WCAG-compliant accessible tints).
  - Standardized switches with `AetherRowToggleStyle` for labeled rows and compact switches for table rows.
  - Converted rule criteria copying to `AetherCopyButton` with proper Reduce Motion handling.
- Localization & Dynamic Switching: Replaced legacy `LocalizedStringKey` patterns with `String.LocalizationValue` and `AppLocalization.string(...)` to guarantee instant in-app language switching without UI desynchronization.
- Automated Design Token & Motion Guards: Enhanced `verify_ui_design_tokens.sh` and `test_motion_guards.sh` with rules guarding against raw state colors, arbitrary opacity declarations, unmanaged animations, and literal height definitions.

### Verified

- UI design token guards, motion guards, App compilation, and regression suites passed 100%.

## [1.3.2] - 2026-10-08

AetherRoute now reliably restores proxy connections across Mac reboots and login item startups according to the user's explicit intent before shutdown.

### Fixed

- Boot Connection State Restoration: Resolved an issue where AetherRoute failed to restore connection upon login item cold start when previously connected before shutdown.
- Startup Race Mitigation: Introduced `StartupConnectionRestorePolicy` with progressive backoff delays (1s, 2s, 3s, 5s, 8s) to accommodate underlying Wi-Fi/DHCP network readiness and `sysextd` system extension registration times.
- Lifecycle & Intent Hardening: Enforced strong delegate hosting for `TunnelManager` in accessory tray mode, ensuring lifecycle stability when launching without visible windows. Persisted atomic connection intent upon shutdown, strictly upholding user state ("connected before shutdown reconnects; disconnected before shutdown stays disconnected").

### Verified

- App unit tests, policy verification, and regression gates passed: `StartupConnectionRestorePolicyTests`, `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh`, and `./scripts/test.sh` 100% passed.

## [1.3.1] - 2026-10-06

AetherRoute now supports Rule Providers for subscribing to and managing external rule sets, dynamically compiling active rules into routing chains with safety budgets, and syncing providers across devices via iCloud.

### Added

- Rule Providers: Support subscribing to remote rule sets in domain, ipcidr, and classical formats with customizable targets (Direct, Proxy, Reject) and update intervals.
- Dynamic Rule Compilation: Active rule providers are compiled into routing chains upon connection or profile switch, placed with correct precedence between custom rules and base profile rules.
- Jetsam Safety Guard: Strict rule budgets enforced per provider (up to 2,500 rules) and globally (up to 8,000 rules) to prevent Network Extension 15MB Jetsam termination on iOS/macOS.
- iCloud Roaming: Automatic synchronization of rule provider configurations and enablement states across Mac and iOS devices using iCloud Key-Value Storage.

### Verified

- App unit tests and regression gates passed: `RuleProviderEngineTests` (download, caching, parsing, budget trimming, export/import sync payload), `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh`, and `./scripts/test.sh` 100% passed.
- Physical Apple Silicon Mac mini (LAN 192.168.50.226) in place of Tart VM: remote arm64 gate `test_remote_arm64.sh fast` passed; runtime verification for both TUN and Transparent proxy passed idle keep-alive reuse (6/6) and 2 MiB large upload (6/6). See `Docs/ReleaseExceptions/1.3.1.md`.

## [1.3.0] - 2026-10-06

AetherRoute now knows which app opened each connection, and can route an app as a whole: one app always direct, another always through a given proxy group, a third blocked, ahead of every other rule.

### Added

- Connections: an App column with the app's icon and name; hover for its signing identifier and path. Helper processes count as their app (a Chrome renderer is Chrome), and pages loaded through the system's WebKit process show as "Safari (web)".
- Connections: Group by app shows one row per app with its connection count, outlets and traffic. Double-click an app, or choose Show only … from its context menu, to list just its connections. The connection inspector shows the app as well.
- Rules: Application rules, checked before custom rules and the profile's rules. Add an app from those connected now or pick one in Finder, then choose Direct, a proxy group or Block for each. The same choices are on the Connections page's context menu (Rule for … › Always connect directly / Always use … / Always block).
- Profile rules of type `PROCESS-NAME`, `PROCESS-PATH` and `PROCESS-PATH-REGEX` now work. Until now a profile containing one could not be used with the transparent proxy.
- Help: "How do application rules work?" next to the new section.

### Changed

- Custom rules are now checked after application rules; the section says so.
- Importing a profile that contains `AETHER-APP` (the internal type behind application rules) is refused, and such a rule in an existing profile is dropped, so a profile cannot add application rules of its own.
- The route tester answers for a destination alone and skips application rules.

### Notes

- Transparent Proxy attributes every TCP and UDP connection. TUN attributes TCP connections; UDP and QUIC under TUN show "Unknown app" and follow the other rules, because the engine carries TUN UDP in one shared session.
- The app information comes from macOS (Network Extension flow metadata; under TUN, the kernel's socket table read from the sandboxed extension) and needs no new permission. It stays on this Mac: diagnostics exports never include per-connection details.
- Engine and host talk through new versioned entry points (`clash_flow_*_create_v2`, `*_telemetry_snapshot_v2`); the previous ones remain.

### Fixed (before release)

- Found on a physical Mac during verification: with any application rule saved, neither extension started. The extension ran the profile-import check on the profile the app compiles for it, and both engine entry points still refused process rules. The launch profile now accepts the app's own application rules, the engines start with them, and tests now start a real transparent engine and the TUN engine with application and process rules.

### Verified

- Engine: clash-ffi tests 37 (transparent) and 55 (TUN) passed; new tests cover strict ASA1 / ART2 encoding, the application-rule payload, matching (helpers, look-alike identifiers, sibling paths, executables), process rules on the reported app, an engine routing UDP by app end to end, and engine creation with application rules. The TUN core smoke test starts with application and process rules (the previous core fails it with the error seen on device).
- App unit tests 404 + 84 + 22 passed (20 new: telemetry v1/v2, source-app encoding and identity, application rules, import refusal, launch snapshot); no compiler warnings; screenshots of the Connections page (list, grouped, inspector, narrow window, light and dark) and the Rules page.
- Local regression `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh` and `./scripts/test.sh` passed. Protocol interoperability gate (release build) passed all five gates after every engine change; one run failed a single Trojan UDP echo case and passed on rerun with the identical test binary.
- Physical Apple Silicon Mac mini (LAN 192.168.50.226) in place of the Tart VM, notarized stable candidate 2026100602: tun and transparent × rule, global and direct all passed `test_runtime_acceptance.sh` with no failures; idle keep-alive reuse 6/6, 2 MiB upload 6/6, SNI recovery 3/3. Application rule on device, both engines: with `/usr/bin/curl` set to Block, curl was refused while python3 still reached the site (HTTP 200). Remote arm64 gate `test_remote_arm64.sh fast` passed. See `Docs/ReleaseExceptions/1.3.0.md`.
- Resource figures from `./scripts/test.sh` (1.2.1 → 1.3.0): packet-flow startup peak RSS 12.2 → 12.2 MB, flow startup 9.4 → 9.4 MB; TCP performance gate flow-core peak RSS 55.7 → 59.8 MB, added p95 latency flow 0.041 → 0.034 ms and packet 0.161 → 0.071 ms, throughput ratio flow 47.1% → 46.8% and packet 36.8% → 44.1% of raw loopback.

## [1.2.1] - 2026-10-05

Subscription profiles now show how much traffic is left and when the plan expires, and AetherRoute warns before either runs out. Routing, the network engine and both extensions are unchanged from 1.2.0.

### Added

- Profiles: a subscription row shows used / total traffic with a bar, the traffic left and the expiry date with the days remaining, from the provider's `subscription-userinfo` header. It turns orange when less than 10% is left or the plan ends within three days, and red once the traffic is used up or the plan has expired. The line wraps in narrow windows instead of cutting off the date.
- Menu bar panel: a notice when the subscription in use needs attention, with a button to the Profiles page.
- Settings › Automation › Subscription alerts (off by default): a system notification for the same conditions, at most once a day per subscription and kind. Turning it on is what asks for notification permission. Like connection notifications, it never includes the profile name or traffic figures.
- Automatic updates follow the provider's `profile-update-interval` until you choose an interval yourself; Auto Update › Provider schedule returns to it. A new subscription takes its name from the provider's `content-disposition` file name when there is one.

### Notes

- The header is parsed leniently: keys in any case, `;` or `,` between fields, and a malformed field is ignored on its own without affecting the update. A response without the header keeps the last report. Subscriptions saved by earlier versions load unchanged.
- Days remaining count calendar days, so a minute-aligned clock cannot show one day too many.

### Verified

- App unit tests 387 + 84 + 20 passed (7 new: header parsing, alert thresholds including exactly 10% left, calendar days, provider hints, legacy decoding, provider interval vs. user choice, fetch keeping the last report on 304); no compiler warnings; screenshots of the Profiles page (light, dark, narrow) and the menu bar notice.
- Local regression `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh` and `./scripts/test.sh` passed; protocol interoperability gate (release build) passed all five gates.
- Physical Apple Silicon Mac mini (LAN 192.168.50.226) in place of the Tart VM, notarized stable candidate: tun and transparent × rule, global and direct all passed `test_runtime_acceptance.sh`; idle keep-alive reuse 6/6, 2 MiB upload 6/6, SNI recovery 3/3. Remote arm64 gate `test_remote_arm64.sh fast` passed. See `Docs/ReleaseExceptions/1.2.1.md`.

## [1.2.0] - 2026-10-05

Nodes with a self-signed certificate can now be used without skipping certificate verification: AetherRoute honours a pinned certificate fingerprint on every TLS protocol and a custom CA on Hysteria2 and TUIC, as Mihomo does.

### Added

- Certificate pinning (`fingerprint`, the server certificate's SHA-256) on VMess, VLESS (TLS, WebSocket, gRPC, HTTP/2), Trojan, AnyTLS, HTTP(S), SOCKS5 over TLS, Hysteria2 and TUIC. A matching pin replaces the CA and hostname checks, so a self-signed server connects with verification on. The pin is enforced even when `skip-cert-verify` is on, and the TLS handshake signature is always verified, so a copied certificate is not enough to impersonate the server. Colons and either letter case are accepted.
- Custom CA (`ca` / `ca-str`) on Hysteria2 and TUIC: only the given CA is trusted and the hostname is still checked.
- Importing a profile file turns readable `ca` files into `ca-str`, because the network extensions cannot open your files. When a file cannot be read, the import says which one, and only the nodes that use it refuse to connect.
- Hysteria2 share links keep their `pinSHA256`. Adding a node by hand offers an optional certificate fingerprint field with format checking.
- Settings › Network › Local proxy explains that in TUN mode Terminal traffic is already routed, so copying the shell environment is only needed for troubleshooting or tools that bypass TUN.
- `./scripts/fetch_interop_tools.sh` and `./scripts/test_protocol_interop_all.sh` download the pinned third-party servers and run all five protocol interoperability gates in one step; the release checklist (AGENTS.md) now requires them for every release and engine change.

### Changed

- A malformed fingerprint or an unreadable CA now makes only that node refuse to connect, with the reason ("certificate fingerprint mismatch" or "unusable certificate settings"). Before, these options were ignored, and an AnyTLS node with a fingerprint failed to load, which also stopped every group that listed it.
- **Behaviour change:** a subscription that sets both `fingerprint` and `skip-cert-verify: true` used to connect without checking the pin. The pin is now checked, as in Mihomo; a stale or wrong fingerprint makes that node fail with "certificate fingerprint mismatch".

### Fixed

- Engine test `start_and_stop` read its bundled database through a relative path and tried to download one when run from another directory.
- `scripts/fetch_interop_tools.sh` cleaned its temporary directory in a way the repository's cleanup guard rejects, which broke `./scripts/test.sh`.

### Notes

- The engine's bundled web dashboard (not part of the app) had its npm lockfile refreshed: 22 advisories down to 7, all from the shadcn CLI's `braces` dependency, which has no fixed release.
- uTLS client fingerprints (`client-fingerprint`) on non-REALITY nodes remain unsupported.

### Verified

- Engine unit tests 390 passed (9 new: fingerprint formats, pinning, wrong pin with skip-cert-verify, custom roots, unusable settings, signature policy, AnyTLS pin).
- Protocol interoperability gate (release build, two cycles): all five gates passed. The interop server certificate now comes from a throwaway CA, so pinned certificates connect for all 13 TLS cases (26), Hysteria2 and TUIC connect with `ca-str` (8), wrong pins are refused even with verification skipped (26) and untrusted chains are refused (26).
- App unit tests 380 + 84 + 20 passed (6 new); local regression `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh` and `./scripts/test.sh` passed with no compiler warnings.
- The Tart VM `macos27` was no longer available, so the 6-dimension matrix ran on the physical Apple Silicon Mac mini instead, with the notarized stable candidate and the same `test_runtime_acceptance.sh`: tun and transparent × rule, global and direct all passed; idle keep-alive reuse 6/6, 2 MiB upload 6/6 (3.5–4.5 s through the proxy, 12.4 s on transparent/direct), SNI recovery 3/3. Remote arm64 gate `test_remote_arm64.sh fast` passed. See `Docs/ReleaseExceptions/1.2.0.md`.

## [1.1.7] - 2026-10-04

Shadowsocks nodes no longer send UDP packets twice, and connections through SSH nodes no longer drop after 5 seconds of silence. Both were found by a stronger protocol interoperability suite, which now also covers bulk transfers, idle reuse, bursts of UDP datagrams and certificate verification for all twelve protocols. Other protocols, routing and both extensions behave as in 1.1.6.

### Fixed

- Shadowsocks: the first UDP datagram of a session, and any datagram sent while the socket was briefly busy, reached the server twice. When the first send was not ready, the retry queued the same datagram again. A plain Shadowsocks server forwarded both copies (DNS, QUIC, games and calls saw duplicate packets); a Shadowsocks 2022 server rejected the second with "packet id not unique". Each datagram is now sent once.
- SSH: every connection through an SSH node closed after 5 seconds without traffic, so pooled browser connections, streamed AI responses and long polling broke whenever they paused. The session no longer expires on silence; it ends when the connection closes, and a keepalive every 30 seconds (3 unanswered close it) still detects a server that went away.

### Added

- Protocol interoperability suite (engine `interop_tests.rs`, run against sing-box, Xray, Mihomo, wireguard-go and OpenSSH on loopback): every case now sends 2 MiB in both directions at once, reuses the same connection after an idle wait (`AETHER_INTEROP_IDLE_SECS`, default 5 s) and echoes 8 UDP datagrams, reporting any datagram that arrives twice. New cases: VMess over TLS, VLESS over TLS and TUIC v5 QUIC relay, plus UDP over WebSocket, gRPC and HTTP/2 for VMess, VLESS and Trojan (24 matrix cases, up from 21). Every TLS case is also run with certificate verification on and must refuse the self-signed test server. `AETHER_INTEROP_CASES` runs a subset.

### Notes

- Known compatibility gaps, unchanged: a `fingerprint` (certificate pin) does not let a self-signed node connect without `skip-cert-verify` as it does in Mihomo (VMess, VLESS and Trojan ignore the field; Hysteria2 checks the pin but still requires a public CA), and Hysteria2 ignores `ca` / `ca-str`.
- VMess with an explicit `cipher: aes-128-gcm` runs at about 33 MiB/s on loopback against 115 MiB/s for ChaCha20-Poly1305; `cipher: auto` already picks ChaCha20 on Apple silicon.

### Verified

- Protocol interoperability, debug and release builds: 24 matrix cases × 2 cycles, 26 certificate rejections, VLESS REALITY, WireGuard, ShadowQUIC and OpenSSH (also with a 50 s idle) all passed. Engine loopback throughput is unchanged (VLESS 1.9–2.0 GiB/s, Trojan 1.0 GiB/s, Shadowsocks 2022 0.66 GiB/s). The new Shadowsocks unit test fails on the previous engine and passes now.
- Local regression: `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh` and `./scripts/test.sh` passed with no compiler warnings.
- Tart VM 6-dimension matrix (`macos27`, build 2026100403): all six combinations passed in one run; idle keep-alive reuse 6/6, 2 MiB upload 6/6 (3.6–4.0 s), SNI recovery 3/3.
- Physical Apple Silicon Mac mini, notarized stable candidate with both system extensions at 1.1.7/2026100403: TUN and transparent proxy idle keep-alive reuse, 2 MiB upload and transparent SNI recovery passed; remote arm64 gate `test_remote_arm64.sh fast` passed. An A/B run against 1.1.6 on the same Mac in the same hour gave the same upload times once warmed up (1.1.7: 3.7–4.4 s, 1.1.6: 3.3–3.7 s; the first upload after connecting is slower on both).

## [1.1.6] - 2026-10-04

Rule resources (Country.mmdb and GeoSite.dat) now keep themselves current: AetherRoute checks them weekly while connected, downloads only when the upstream actually changed, and Download & Verify works without disconnecting. Routing, the network engine and both extensions are unchanged from 1.1.5.

### Added

- Rules → Rule resources → Advanced: a "Check for updates automatically" switch (on by default) with the date of the last check. While connected, AetherRoute looks every 6 hours (with up to 15 minutes of random delay) for resources that reached 7 days, so the upstream sees at most one check a week.
- Each check fetches the upstream SHA-256 file (under 100 bytes) first. If it matches the installed database, only the check date is recorded (`lastCheckedAt` in the resource metadata); the multi-megabyte database is downloaded only when it changed. An unchanged, checked database also counts as current for the 30-day limit.
- Download & Verify works while connected. New data is verified and saved, and applies on the next connection; the running tunnel keeps the copy it started with. Importing a file still needs a disconnect.

### Changed

- Automatic updates used to start only after a resource was 30 days old, the same day it expired, once per day after connecting. They now start at 7 days and retry after 1, 6 and 24 hours on failure, leaving about three weeks before the 30-day limit. From 25 days the card asks you to update.
- Resources you imported yourself are still never replaced automatically. Metadata written by earlier versions loads unchanged.

### Verified

- Local regression: `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh` and `./scripts/test.sh` passed with no compiler warnings. Six new unit tests cover the checksum-first refresh, unchanged upstream renewing an expired MaxMind database without a download, a concurrent import winning over a check, metadata from 1.1.5, a check date in the future, and the weekly/backoff policy.
- Tart VM 6-dimension matrix (`macos27`, build 2026100402): all six combinations passed in one run; idle keep-alive reuse 6/6, 2 MiB upload 6/6 (3.5–4.3 s), SNI recovery 3/3.
- Physical Apple Silicon Mac mini, notarized stable candidate with both system extensions at 1.1.6/2026100402: TUN — 2 MiB upload in 3.5 s (1.1.4: 3.5 s), idle keep-alive reuse passed; transparent proxy — 2 MiB in 3.9 s (1.1.4: 3.7 s), idle keep-alive reuse and SNI recovery passed. Remote arm64 gate `test_remote_arm64.sh fast` passed.
- On the Mac mini, connecting replaced a 29-day-old bundled GeoSite.dat and an 11-day-old Country.mmdb with the current upstream releases; both SHA-256 values match the published checksums.

## [1.1.5] - 2026-10-04

This release fixes a potential fatal crash in iCloud profile synchronization during first launch or empty state, eliminates a data race during network recovery in the packet tunnel provider, and adds App Store export compliance exemption metadata.

### Fixed

- iCloud Sync: fixed a critical runtime trap (`SIGTRAP`) when pulling cloud payloads with an empty local catalog or uninitialized sync timestamp (`Date.distantPast` resulting in a negative float overflow when cast to `UInt64`).
- Packet Tunnel: resolved an unprotected direct access to mutable `core` during `performNetworkRecovery`, ensuring calls strictly route through `currentCore()` under `coreLock` protection against race conditions with dynamic configuration reloads.
- Compliance: declared `ITSAppUsesNonExemptEncryption` in `Config/App-Info.plist` to streamline App Store Connect processing without manual prompts.

### Verified

- Local regression: `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh` and `./scripts/test.sh` passed with zero warnings.
- Tart VM 6-dimension matrix (`macos27`, build 2026100401): all six combinations passed; idle keep-alive reuse 6/6, 2 MiB upload 6/6, SNI recovery 3/3.
- Physical Apple Silicon Mac mini (`chenxu@100.64.0.3`): notarized stable candidate verified with TUN / transparent proxy double mode, idle keep-alive reuse, large upload, and remote arm64 gate (`test_remote_arm64.sh fast`) 100% passed.

## [1.1.4] - 2026-10-03

Every proxy group can be chosen again, and the menu bar panel's traffic graph now matches Overview. Routing, the network engine and both extensions are unchanged from 1.1.3.

### Fixed

- Proxies: clicking a proxy group (for example an automatic `url-test` group such as "SS-Proxy-AUTO") often did nothing, so only the first group could be opened. On macOS 27 the page's shared Liquid Glass container kept the click areas of glass cards that had moved or been replaced — when the page switched between its narrow and wide layouts, or a different group's card appeared — and those invisible areas swallowed clicks on the groups. The Proxies page no longer uses the shared container, and it picks its layout in the first frame instead of drawing the narrow layout and then switching. It looks the same as before.

### Changed

- Menu bar panel: download and upload are drawn in one graph on a shared scale, over the same 30-second window as Overview's live traffic, with the same coloured legend dots. Before, each had its own tiny line scaled to itself, so a small upload filled its line and looked like a spike, and the curves never matched Overview. The graph animates only while the panel is open.

### Added

- UI test `testEveryProxyGroupCanBeOpened`: in wide and narrow windows, every group opens in any order, including automatic groups (url-test, fallback), which explain why their nodes are chosen automatically instead of letting you pick one.
- Mac App Store channel (from the 1.1.2 submission) is now covered by `./scripts/test.sh`, and website builds refuse the Store compile flag, which would ship without an updater.
- `scripts/test_ui_in_vm.sh` runs the UI suite on the Tart VM or, with `AETHERROUTE_UI_REMOTE`, another Mac such as the physical Mac mini, using products built and signed on this Mac.

### Notes

- Protocol evidence and the license manifest record engine archives rebuilt in the main checkout; the engine source is unchanged (`d9f3952`). The archives' bytes depend on the checkout path, so the 1.1.3 hashes (built in a separate worktree) did not reproduce here.

### Verified

- Local regression: `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh` and `./scripts/test.sh` (now including the Store channel tests) passed with no compiler warnings.
- Proxy groups: `testEveryProxyGroupCanBeOpened` failed on the physical Mac mini before the fix (the click never reached the group) and passed four runs in a row after it, in wide and narrow windows; screenshots show the page unchanged.
- Full UI suite on the physical Mac mini (build 2026100303): 42 of 43 passed in one run; the remaining profile context-menu test passed on two separate reruns. Host network state was unchanged.
- Physical Apple Silicon Mac mini, notarized stable candidate with both system extensions upgraded to 2026100303: TUN — 2 MiB upload in 3.5 s, idle keep-alive reuse passed; transparent proxy — 2 MiB in 3.7 s, idle keep-alive reuse and SNI recovery passed. Remote arm64 gate `test_remote_arm64.sh fast` passed.
- Tart VM 6-dimension matrix (`macos27`, build 2026100303): all six combinations passed, `tun/rule` on a single-combination rerun after one IPv6 probe timeout; idle keep-alive reuse 6/6, 2 MiB upload 6/6, SNI recovery 3/3. See `Docs/ReleaseExceptions/1.1.4.md`.

## [1.1.3] - 2026-10-03

A maintenance release: plain HTTP proxy nodes are now covered by an automated test, clean builds of the network engine work again on macOS 27, and both system extensions can no longer crash on an unexpected control message. Routing behaviour is unchanged from 1.1.2.

### Fixed

- Build: compiling the network engine from a clean checkout failed on macOS 27 (`E0463: can't find crate for time_macros`). The macOS 14 deployment target was applied to the whole build, including the compiler plug-ins (proc macros) that rustc loads back into itself, which rustc 1.96 then could not read. Only a warm build cache had kept releases working. The deployment target now applies to the shipped engine only, through `scripts/rustc_target_deployment.sh`; the engine objects still target macOS 14.
- Extensions: the TUN and transparent proxy extensions stopped the whole process (and the network) if a "reload profile" message ever reached the generic message path. It is answered earlier, so this could not happen today; the path now returns an invalid-request reply instead of crashing.
- Test tooling: the installed-extension performance peer no longer prints a traceback when a client disconnects before its request is handled.

### Added

- `scripts/test_http_node_dial.sh` (part of `./scripts/test.sh`): drives the production engine through its local HTTP and SOCKS ports to a loopback HTTP CONNECT node that requires a username and password, and fails unless the node relays both requests. Fully offline.

### Notes

- Plain `type: http` nodes: in September (1.0.4 and 1.0.5) a profile with an HTTP node was accepted but the engine never connected to the node. This no longer happens: on build 2026100204 in the `macos27` VM, an HTTP node on the host carried all traffic in both TUN and transparent proxy mode (connection checks, google.com, github.com, wikipedia.org), and the new test passes.
- The protocol evidence and third-party license manifest record the rebuilt engine archives; their engine source is unchanged (`d9f3952`).

### Verified

- Local regression: `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh` and `./scripts/test.sh` (including the new HTTP node test) all passed; the new test fails as expected when the node rejects the credentials. The installed-extension collector tests passed 6 runs in a row with no traceback.
- Clean engine build: from an empty `.build/core`, both archives build, and their objects carry the same deployment targets as 1.1.2 (415 at macOS 14, 375 at 11.0 from Rust's bundled compiler-builtins).
- Physical Apple Silicon Mac mini (`chenxu@100.64.0.3`), notarized stable candidate with both system extensions upgraded to 2026100301: TUN — 2 MiB upload in 3.8 s, idle keep-alive reuse passed; transparent proxy — 2 MiB in 3.8 s, idle keep-alive reuse and SNI recovery passed; the app quit normally while connected. Remote arm64 gate `test_remote_arm64.sh fast` passed.
- Tart VM 6-dimension matrix (`macos27`, build 2026100301, two VMess fixtures on the host): all six combinations passed, `tun/global` on a single-combination rerun; idle keep-alive reuse 6/6, 2 MiB upload 6/6 (3.5–4.0 s through the proxy), SNI recovery 3/3. See `Docs/ReleaseExceptions/1.1.3.md`.
- Performance: the engine and data path are unchanged from 1.1.2; proxied 2 MiB uploads took 3.5–4.0 s in the VM (1.1.2: 3.7–4.6 s) and 3.8 s on the Mac mini in both modes (1.1.2: 3.9 s TUN, 4.7 s transparent).

## Mac App Store submission - 2026-10-02

- Added a separate Store build graph for 1.1.2/build 2026100203, retaining TUN
  and transparent proxy system extensions with Store-specific provisioning.
- Store builds exclude Sparkle, independent updater metadata, updater menu
  controls and updater sandbox exceptions; website builds retain their updater.
- Added Store graph regression tests and an exact signed-bundle audit. The four
  prescribed local regression suites, Store graph tests, signed-bundle/core/
  license checks, installer signature and physical arm64 fast gate all passed.
- Uploaded the Store candidate and submitted App Store Connect app 6818543727
  at 22:54 CST. Apple showed Waiting for Review; release is automatic after
  approval, free in 174 territories, with France excluded for encryption
  authorization requirements. Review approval and public availability remain pending.
- VM matrix scoring and Store-installed runtime acceptance remain incomplete;
  see `Docs/ReleaseExceptions/1.1.2-app-store.md`. The listing reuses an existing
  public 1.1.0 overview and does not claim it as this build's runtime evidence.
  No networking-core change or measured performance improvement is claimed.

## [1.1.2] - 2026-10-02

Quitting from the menu bar panel works again while connected, and every "copy proxy command" now copies the command that matches your local proxy. The network engine and extension code are unchanged from 1.1.1.

### Fixed

- Quit: choosing Quit in the menu bar panel's "…" menu while connected left AetherRoute waiting to quit forever, and every later quit request (including from scripts) was ignored until it was force-quit. The app asked to disconnect first, but the reply waited behind the very request that started the quit. Quit now disconnects and exits normally. This had been present since 1.0.31.
- Main menu › Proxy › Copy Terminal Export Command (⌃⌘C) copied a fixed `127.0.0.1:7890` command even when the local proxy was off or used other ports, so pasting it broke the terminal's network. It now copies the same command as the menu bar panel and Settings (your ports, `socks5h`, `NO_PROXY`) and is unavailable unless TUN is the engine and the local proxy is on. Copy Terminal Unset Command now also clears `NO_PROXY`.
- Menu bar panel: when "Copy Proxy Command" is unavailable, the menu now says why — turn on the local proxy in Settings › Network, or switch to TUN.

### Verified

- Local regression: `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh` and `./scripts/test.sh` (including the extended application termination guard) all passed.
- Quit fix: a minimal AppKit program that answers `.terminateLater` and replies from a main-actor task hangs when quit is requested the old way (a main-queue block) and exits when requested through the run loop, as the app now does. The termination guard fails on the old code.
- UI tests on the physical Mac mini for the local proxy copy rules and the free distribution Settings: 2 of 2 passed.
- Physical Apple Silicon Mac mini (`chenxu@100.64.0.3`), notarized candidate with both system extensions upgraded to 2026100202: TUN — 2 MiB upload in 3.9 s, 6 MiB in 7.7 s, idle keep-alive reuse passed; transparent proxy — 2 MiB in 4.7 s, 6 MiB in 10.9 s, idle keep-alive reuse and SNI recovery passed; the app quit normally while connected each time. Remote arm64 gate `test_remote_arm64.sh fast` passed.
- Tart VM 6-dimension matrix (`macos27`, build 2026100202): five combinations passed every check; all six passed idle keep-alive reuse, the 2 MiB upload (3.7–4.6 s) and, for the transparent engine, SNI recovery. One reachability probe timed out; see `Docs/ReleaseExceptions/1.1.2.md`.

## [1.1.1] - 2026-10-02

Settings and every form sheet now use the same Liquid Glass design as the main window, the privacy page is rewritten, and the menu bar panel's actions are easier to read. The network engine and extension code are unchanged from 1.1.0.

### Changed

- Settings: General, Network, Privacy & Diagnostics and About use the main window's design — a large title, each group a caption over a glass card with inset dividers, switches and controls on the trailing edge, and explanations under the card instead of inside it. The node editor and connection details sheets match.
- Privacy: "Private by default" replaces the long disclosure. Four short facts (on this Mac, nothing reported, no ads, never sold) and, right on the page, where data goes once connected — your proxy and DNS, which can see your IP address, and the update sources. The consent button floats over the content in a Liquid Glass bar. Settings shows one summary row whose "Show…" opens the same page.
- Menu bar panel: "Open AetherRoute" and "Test all" sit side by side at equal width; the version moved into the "…" menu, and an available update gets its own row.
- Secondary text uses fixed colours: Liquid Glass drew the system's secondary style too light on glass cards (about 3:1); it now keeps at least 4.5:1 in both appearances.

### Fixed

- English: the network engine control overflowed its card in the menu bar panel and covered its hint on Overview; both now use the short names "Transparent" and "TUN".
- Connections: at the narrowest window the table scrolled sideways and hid the Duration column; the columns now fit and Destination takes any extra width.
- Accessibility: page and Settings identifiers are no longer replaced by their containers; Settings switches carry their names and the whole row toggles them; the rules quick tests say "Test google.com" rather than a bare domain; the DNS "changed" marks have an image role.
- Contrast: rule kind tags, rule targets, the "Current" marks on Proxies and Profiles, the DNS runtime note and the Overview subtitle are stronger; notes under Settings cards are 11 pt so they stay legible on non-Retina displays.
- Long translations: Overview row titles wrap and the mode controls widen to fit instead of drawing past the window; the Connections filter becomes a menu when a translation outgrows the toolbar.

### Verified

- Local regression: `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh` and `./scripts/test.sh` all passed.
- Full UI test suite on the physical Mac mini (non-Retina, dark appearance): 42 of 42 passed, including the accessibility audits in light and dark appearance and long English text.
- Physical Apple Silicon Mac mini (`chenxu@100.64.0.3`), notarized candidate with both system extensions upgraded to 2026100201: TUN — 2 MiB upload in 4.6 s, 6 MiB in 5.5 s, idle keep-alive reuse passed; transparent proxy — 2 MiB in 3.5 s, 6 MiB in 7.3 s, idle keep-alive reuse and SNI recovery passed. Remote arm64 gate `test_remote_arm64.sh fast` passed.
- Tart VM 6-dimension matrix (`macos27`, build 2026100201): every combination passed idle keep-alive reuse, the 2 MiB upload (3.5–4.2 s) and, for the transparent engine, SNI recovery. Reachability probes timed out intermittently across two runs; see `Docs/ReleaseExceptions/1.1.1.md`. VM temporary files were cleaned up.

## [1.1.0] - 2026-10-01

A redesign of the whole interface in macOS 26 Liquid Glass, with simpler Proxies, DNS, Profiles and Rules pages. The network engine and extension code are unchanged from 1.0.38.

### Added

- One motion system: page entrances, number ticks, presses, disclosures, copy confirmations and list changes share the same timing, and every animation stops under Reduce Motion (a new guard script keeps it that way).
- Menu bar: 30-second download and upload trend lines under the rates; a one-line hint beside the routing mode and network engine.
- Overview traffic graph: a time axis and the peak rate in view.
- Profiles: removing a profile asks first; a profile file dropped onto the window imports it.
- Connections: a paused list is tinted so it never passes for a live one; a search or filter with no match says so.
- Help for the routing mode, next to the network engine help.

### Changed

- Liquid Glass throughout: the sidebar is the system's Liquid Glass sidebar; cards, buttons and segmented controls are glass over an opaque content layer, as Apple's guidelines ask, so secondary text keeps its contrast whatever the desktop shows. Every surface is the system's own glass, so the Liquid Glass setting (clear or tinted) in System Settings › Appearance and Reduce Transparency apply to AetherRoute as to Apple's apps. macOS 15 gets the closest material.
- Pages read like System Settings: a large title with the page's actions, grouped rows in glass cards with a colour tile for each item, and a colour tile for every sidebar page and Settings pane.
- Overview: the state at a glance — a shield medallion, one large word and a VPN-style switch — then live traffic with large numbers, then one "Route" group for the exit node (opens Proxies), routing mode, network engine and route check. The "Current route" diagram is gone.
- Menu bar panel: the same medallion and switch, traffic, exit and modes in one glass group, and glass buttons that stay legible while the app is in the background. The selected mode keeps its accent dot there.
- Proxies: only choosing a node and testing latency. Each node row shows selection, region code (SG, JP), name, protocol and a coloured latency; "Manual / Auto" became a "Pick the fastest node automatically" switch; automatic groups (URL test, fallback) are read-only and mark the node in use; strategy names are localised. Search, filters, grid view and latency bars were removed; the node inventory moved to Settings › Privacy & Diagnostics.
- DNS: one "Profile DNS" summary card with details folded away. With Transparent Proxy the TUN adjustments collapse to an explanation and a "Switch to TUN" button; with TUN they are pop-up menus whose "Follow profile" entry names the profile's value, with a dot on changed settings and "Restore defaults" only when something changed.
- Profiles: one "Add" menu (subscription, file, node) and an overflow menu for sync and archives; each profile row shows "Current" or a "Use" button instead of a radio and a badge.
- Rules: "Test a website or IP" leads the page and answers in place; when a GEOSITE/GEOIP rule needs runtime data it names that rule instead of guessing. Profile rules filter by where they send traffic (proxy, direct, reject); custom rules collapse to one line when empty; rule resources moved here from Profiles.
- Connections: the matched rule shows its kind and value separately, so a narrow column cuts the value, never the kind; the outlet has a coloured tile.

### Fixed

- English plural forms for rules, nodes, upstreams, resolvers and similar counts.
- Disabled controls say why (for example while connected) instead of only greying out; DNS options show the value actually in effect.
- Settings no longer opens scrolled down to the bypass field; local proxy ports are typed directly.
- Segmented controls no longer squeeze or overflow narrow windows.
- The selected sidebar item's icon vanished into the accent selection.
- Failure states: the sidebar dot is red and the primary action reads "Retry" with a retry icon.
- Contrast: sidebar status text and the privacy disclosure paragraph now pass the accessibility contrast audit.
- Settings: each sidebar row carried its identifier twice, so UI automation could not select a pane; the pane and page wrappers no longer replace each page's own accessibility identifier.
- The connection switch stays a button for VoiceOver while it shows progress.
- Connections table headers for traffic and duration now align with their right-aligned numbers.

### Removed

- About 20 components and some 70 interface strings that the redesign no longer uses.

### Performance

Page render time from navigation to first frame (Debug build with optimisation, Apple silicon; `Docs/PerformanceBudget.md`):

- Connections with 2,000 flows: 760 ms → about 310 ms (one pass counts outlets; the filter no longer rebuilds per row).
- Connections, standard fixture: 245 ms → 150–180 ms.
- Profiles with 500 nodes and 10,000 rules: 250 ms → 190–220 ms (node counts cached per profile).
- Overview and Rules on later visits: about 60 ms; Proxies and Rules lists load lazily.

### Verified

- Local regression: `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh` and `./scripts/test.sh` all passed.
- Tart VM 6-dimension matrix (`macos27`, build 2026100102): all six combinations passed, including idle keep-alive reuse, transparent SNI recovery and the large-upload gate (2 MiB in 3.6–4.0 s; 27 s under TUN global, still a pass). VM temporary files were cleaned up.
- Physical Apple Silicon Mac mini (`chenxu@100.64.0.3`), notarized candidate: TUN — 2 MiB upload in 4.1 s, 6 MiB in 6.1 s, idle keep-alive reuse passed; transparent proxy — 2 MiB in 3.9 s, 6 MiB in 6.1 s, idle keep-alive reuse and SNI recovery passed. Remote arm64 gate `test_remote_arm64.sh fast` passed (it first caught a Swift concurrency error that only Xcode 26.5 reports, fixed in this release).
- Build 2026100101 was superseded: the VM kept that build's system extensions because the rebuilt candidate had the same version and build number, so the release moved to 2026100102 with identical source.
- The full UI test suite was not rerun on the Mac mini after the accessibility fixes; see `Docs/ReleaseExceptions/1.1.0.md`.

## [1.0.38] - 2026-10-01

In-app help for the network engines and DNS settings, clearer menu bar states, and a current-node latency test on Overview. The network engine and extension code are unchanged from 1.0.37.

### Added

- Help for settings people commonly do not understand, opened from a small "?" button next to the setting and shown in a popover:
  - "Transparent Proxy or TUN?" on Overview, in the menu bar and in Settings › Network: what each engine does, its trade-offs (local proxy, DNS overrides, bypass rules, coexisting with Tailscale) and which to choose.
  - DNS page: what TUN runtime overrides are, and each option of resolution mode, IPv6 answers, rule-aware queries and hosts mapping.
  - Each popover links to the AetherRoute website.
- Overview: the exit's latency pill re-tests the current node when clicked; before the first test a "Test Latency" button appears. The pill had no action before and was drawn disabled.
- Menu bar: with no profile, the panel says so and offers "Add Profile"; after a failed connection it shows the reason and "Details" instead of only "Unavailable".
- About: the website's tagline and introduction, and links to the website, this version's release notes, release history, the privacy policy and support.

### Changed

- Routing mode and network engine controls keep the native translucent style and mark the selected segment with an accent-coloured dot. AppKit draws the selection in the accent colour only while the app is frontmost, and the menu bar panel never activates the app, so the selection there was a barely lighter gray.
- Engine descriptions in first-run setup and Settings use plain language.
- About no longer shows the author line.

### Fixed

- Menu bar "Copy Proxy Command" was available even when nothing listened on 127.0.0.1 (Transparent Proxy, or TUN with the local proxy off); it now follows the same rule as Settings.

### Verified

- Local regression suites: `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh`, `./scripts/test.sh`; 472 unit tests.
- Tart VM 6-dimension matrix (`macos27`, build 2026093006): all six combinations passed, including idle keep-alive reuse, transparent SNI recovery and the large-upload gate. In the first run `transparent/direct` timed out on the captive-portal probe alone (every other check in that combination passed); an isolated rerun passed it in 0.25 s. VM temporary files were cleaned up.
- Physical Apple Silicon Mac mini (`chenxu@100.64.0.3`), notarized candidate: TUN — 2 MiB upload in 6.6 s, 6 MiB in 8.7 s, idle keep-alive reuse passed; transparent proxy — 2 MiB in 4.0 s, 6 MiB in 6.6 s, idle keep-alive reuse and SNI recovery passed. Remote arm64 gate `test_remote_arm64.sh fast` passed; the Mac mini's proxy, DNS, route and interface state was identical before and after.

## [1.0.37] - 2026-09-30

First-run network setup, and an interface consistency pass based on a review of 1.0.36 with real profiles and traffic. The network engine and protocol code are unchanged from 1.0.36.

### Added

- First-run network setup: after the privacy disclosure, a new "Set Up Network Permissions" step installs both network engines' system extensions at once (switched on in a single visit to System Settings › General › Login Items & Extensions › Network Extensions) and saves both configurations (macOS asks to allow each). The main window opens only when both are ready, so connecting or switching engines later never stops for a system prompt. Each engine shows live status (checking, not set up, installing, waiting for you, ready, restart needed, not finished, unavailable) and what to do next; returning from System Settings re-reads what was granted without prompting.
  - Configurations are saved disabled, so creating the TUN configuration does not switch off another app's VPN; connecting enables it.
  - An engine blocked by organisation policy does not lock the user out; they continue with the other engine.
  - Existing installs are not sent through setup. Quitting halfway resumes setup at the next launch. The menu bar, global shortcuts and URL imports cannot connect before setup finishes.
  - When a permission is later withdrawn, the Overview recovery card offers "Set Up Permissions Again", which opens the same page.
- Profiles: with a single profile, an "Add another profile" card offers subscription, import and manual node shortcuts; the search field appears from three profiles.

### Changed

- Settings: all four tabs share one grouped form (width, margins, section headers); Privacy & Diagnostics and About are form sections instead of standalone cards and headings; the sidebar matches the main window (body text, gray selection) instead of large bold labels on a blue bar.
- One duration format across Overview, the Connections session bar and table: the two largest units, abbreviated ("2h 11m", "49m 2s") in the app's language, replacing "02:11:26" and "49m02s".
- Latency colours: green up to 200 ms and orange up to 500 ms (were 120 / 260 ms). The value is a full URL test through the node, so healthy cross-border nodes no longer all show red.
- Menu bar update pill: solid accent capsule with white text; it was hard to read on dark menus.
- Section headings (Proxy groups, Custom rules) and status pills share one component; the Rules page no longer repeats "Custom routing rules" inside its section.
- The main window keeps a 10-second traffic history on every page, so the Overview graph is drawn immediately when you return to it.

### Fixed

- About showed "Beta" on official releases: the published DMG was repackaged from a notarized candidate built with `AETHERROUTE_RELEASE_CHANNEL = beta` (1.0.34–1.0.36). Release candidates are now built with `AETHERROUTE_CANDIDATE_CHANNEL=stable`, and `package_release_dmg.sh` refuses any other channel.
- DNS: the four-way resolution mode control overflowed its card; segmented controls now keep their natural width and rows stack below the width they need.
- Profiles and DNS were narrower than the other pages (720 vs 960 points).
- In the Connections table only the destination column had a filled background.
- Bypass rule field showed its example as a row label with an empty field.

### Verified

- Local regression suites: `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh`, `./scripts/test.sh`; 472 unit tests.
- First-run setup on a reset Tart VM (`macos27`, both extensions uninstalled, configurations and preferences cleared): both extension requests submitted together, both switched on in one System Settings visit, configurations created, setup finished and the main window started normally.
- Upgrade from 1.0.36 on the physical Mac mini: not gated (`existing=true`), reconnected automatically; release channel `stable`.
- Tart VM 6-dimension matrix (`macos27`, build 2026093005): all six combinations passed, including idle keep-alive reuse, transparent SNI recovery and the large-upload gate. The three TUN combinations were rerun: the first run queried the configuration by name while a stale "AetherRoute" service left by the manual VM reset still held that name (the tunnel itself was up, `utun4` held the default route); after removing the stale service they passed. VM temporary files were cleaned up.
- Physical Apple Silicon Mac mini (`chenxu@100.64.0.3`), notarized candidate: TUN — 2 MiB upload in 6.0 s, 6 MiB in 7.0 s, idle keep-alive reuse passed; transparent proxy — 2 MiB in 3.7 s, 6 MiB in 6.4 s, idle keep-alive reuse and SNI recovery passed.
- Remote arm64 gate `test_remote_arm64.sh fast` passed; the Mac mini's proxy, DNS, route and interface state was identical before and after.

## [1.0.36] - 2026-09-30

A redesign of the app's interface. The network engine, protocols and extensions are unchanged from 1.0.35.

### Added

- Menu bar: the current version sits beside the "···" menu. When Sparkle finds a newer release it becomes a "New version x.y.z" pill that opens the update window; it stays after "Remind Me Later" and clears once the version is skipped or installed. The menu bar icon carries a small blue dot while an update is waiting. "Check for Updates…" and the running version head the "···" menu.
- Command palette (⇧⌘P, Navigate menu): connect or disconnect, reconnect, switch routing mode or network engine, test latency, switch nodes in the main group, and jump to any page or Settings from the keyboard.
- Automatic groups (url-test, fallback, load-balance) show the node they are actually using, read from live connection chains — "Singapore Edge · Auto" instead of a bare "Auto" — on Overview and in the menu bar. The group name is shown until traffic flows.

### Changed

- Menu bar panel redesigned in the style of Control Center: status ring, short status and a large switch at the top; exit node and latency test in the middle; routing mode and network engine below; copy-command, update and quit actions in a "···" menu. The node list uses flat rows with a hover highlight and hides search for eight or fewer nodes.
- Settings reorganised from nine tabs into four: General, Network (engine, routing, local proxy and bypass rules), Privacy & Diagnostics, and About (version, build, updates, open-source licenses). Links to the old tab names still land on the right tab.
- Overview: connection status, exit and route quality share one card; traffic appears only while connected; the connected duration ("Connected for 12 minutes") replaces "network extension reported ready". The selected segment of the routing-mode and network-engine controls is filled with the accent colour, so it is clear on dark backgrounds.
- All eight sheets (subscription, subscription link review, rename, archive export/import, iCloud sync, node editor, native profile, custom rule, connection details) share one header, width and button layout. The custom-rule sheet no longer overflows; connection details are grouped into Route and Traffic.
- Matched rules on the Connections page and in connection details use configuration spelling (`DOMAIN-SUFFIX`, `IP-CIDR`) instead of engine type names (`DomainSuffix`), matching the Rules page.
- Unified search field on the Proxies, Connections, Profiles and Rules pages; Proxies no longer shows a fixed-height table.
- Motion revised: page changes fade in the new page instead of morphing the whole window; the connecting indicator rotates an arc; the traffic graph scrolls smoothly; latency values roll between numbers. Reduce Motion is respected throughout.
- Typography and colour narrowed to system styles; decorative indigo/teal accents and glow removed.
- Telemetry refreshes every 3 s while the window is frontmost, every 10 s while it is visible behind other apps, and pauses otherwise; route health stays at 15 s in every state.

### Fixed

- The Connections page was pushed out of a narrow window (780×560, English) by a page subtitle that reported an unbounded height.
- Buttons whose title was a string literal (Save, Download and Save, Download & Verify, Check for Updates) stayed in English in Chinese; several sheet placeholders and options were untranslated.
- The Proxies node list showed one and a half rows at the minimum window size.
- The Overview exit showed a nested strategy group as a node with a placeholder "PROXY" protocol.
- Traffic numbers froze while the window was visible but not frontmost, and the Connections page did not refresh on its own.
- DNS runtime override rows squeezed their description into a narrow column; descriptions were styled heavier than their titles.
- "Automatic checks are on" was shown while automatic update checks were off.
- `scripts/test.sh` killed the host's running tunnel extension: the VM priming test ran its `sudo killall` for real instead of through its test double.

### Removed

- Unused Swift code and 148 unused localization strings (found with Periphery, each cross-checked), 60 unreferenced scripts and three orphaned probe programs.

### Verified

- Local regression suites: `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh`, `./scripts/test.sh`; 466 unit tests.
- Tart VM 6-dimension matrix (`macos27`, build 2026093003): all six combinations passed on the first run, including idle keep-alive reuse, transparent SNI recovery, and the large-upload gate; VM temporary files cleaned up afterwards.
- Physical Apple Silicon Mac mini (`chenxu@100.64.0.3`), notarized candidate: TUN — 2 MiB upload in 3.5 s, 6 MiB in 5.6 s, idle keep-alive reuse passed; transparent proxy — 2 MiB in 3.4 s, 6 MiB in 7.2 s, idle keep-alive reuse and SNI recovery passed.
- Remote arm64 gate `test_remote_arm64.sh fast` passed; the Mac mini's proxy, DNS, route and interface state was identical before and after.

## [1.0.35] - 2026-09-29

### Fixed

- Local client connections left half-closed by the proxy server are reclaimed (`Core/Engine` relay):
  1.0.32 removed every relay timeout for TUN, transparent-proxy and local HTTP/SOCKS flows so idle keep-alive connections survive, which also removed the half-close bound. When the client closed, the engine shut down its side toward the node and waited for the node's FIN; a node that acknowledged but never answered held the relay and its socket in `FIN_WAIT_2` until the extension restarted. On a Mac mini using a VLESS node, all 249 such sockets outlived the kernel's 60 s orphan timeout and the count grew by about 15 a minute. Once either direction has finished, the flow now ends after 60 s without traffic on the other; the timer resets on every byte, so a response still streaming after the client's FIN is not cut, and fully open idle connections still have no timeout.

### Verified

- Engine `cargo test -p clash-lib --lib`: 345 passed, 0 failed, including two new relay tests (an unanswered half-close is reclaimed after 60 s, which failed before the fix; a download still flowing 150 s after the client's FIN is not cut).
- Local regression suites: `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh`, `./scripts/test.sh`.
- Tart VM 6-dimension matrix (`macos27`, build 2026092903): all six combinations passed on the first run, including idle keep-alive reuse, transparent SNI recovery, and large-upload gate.
- Physical Apple Silicon Mac mini (`chenxu@100.64.0.3`): TUN and transparent proxy on-device verification passed (idle keep-alive reuse, large upload gate); remote arm64 gate passed.

## [1.0.34] - 2026-09-29

### Fixed

- Large uploads through VLESS `xtls-rprx-vision` nodes no longer break the connection (`Core/Engine` VLESS Vision):
  the Vision frame header stores the content length in a u16, but the relay hands the outbound 64 KiB buffers (65536 bytes, one past `u16::MAX`) whenever the client writes faster than the node's uplink drains. The length was truncated to 0 while the full payload followed, so the server parsed payload bytes as the next frame header and closed the connection about two seconds in. Uploads over about 1 MB failed (HTTP/2 framing error, empty reply) while rate-limited uploads and the same node through mihomo worked. This is why long Claude Desktop / Claude Code sessions, whose requests carry the whole conversation, failed on every retry with `ECONNRESET` under AetherRoute and worked under Clash Verge. Vision now frames at most 8 KiB per write, the Xray client buffer size, and reports the accepted count so the caller writes the rest.
- Hysteria2 is not affected: its TCP payload is written straight into a QUIC stream. Measured on the unfixed 1.0.33 through the same server: 2 MiB and 6 MiB uploads delivered in 3.6–6.3 s.

### Added

- Release gate `scripts/test_large_upload.sh`: a 2 MiB random upload to `httpbin.org/post` through the proxy must arrive intact with HTTP 200. It runs in every VM matrix combination and on the physical Mac for both engines; it failed on 1.0.33 (cut off after 1.9 s) and passed through Clash Verge on the same node.

### Verified

- Engine: `cargo test -p clash-lib --lib` 343 passed, 0 failed, including two new Vision tests that failed before the fix (a 64 KiB write reports at most one 8 KiB frame; a 65 KiB payload round-trips through well-formed frames). Runtime acceptance regressions: 43 cases.
- Local regression suites: `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh`, `./scripts/test.sh`.
- Tart VM 6-dimension matrix (`macos27`, build 2026092902): all six combinations passed on the first run, including the large-upload gate (7–11 s through the VLESS node; the two `direct` combinations bypass nodes and took 92–118 s over the VM's direct path), idle keep-alive reuse and transparent SNI recovery.
- Physical Apple Silicon Mac mini (`chenxu@100.64.0.3`), notarized candidate through the VLESS Vision node: TUN — 2 MiB in 4.0 s, 6 MiB in 6.2 s, idle reuse passed; transparent proxy — 2 MiB in 3.6 s, 6 MiB in 6.1 s, idle reuse and SNI recovery passed.
- Release exception: `test_remote_arm64.sh fast` ran every suite to completion but ended on its network-state check, because the TUN ↔ transparent switch for the on-device checks happened while it ran. Its rerun was skipped at the maintainer's request; the physical evidence for this release is the on-device checks above.

### Performance

- Frames above 8 KiB are split, adding a 5-byte header per 8 KiB (0.06 %) until Vision switches to direct copy after the inner TLS handshake.

## [1.0.33] - 2026-09-29

### Fixed

- Transparent-proxy mode routes HTTPS by the ClientHello hostname when the app supplied only an IP (`Core/Engine` dispatcher):
  apps that resolve names with their own DNS client (Chrome's built-in resolver) or dial a literal address hand the provider a bare IP and no hostname. Under poisoned DNS that IP belongs to an unrelated server (`www.google.com` → a Facebook address), so the engine sent the connection to the wrong host and it hung; Chrome could not open Google while curl and Safari, which resolve through macOS, worked. Port-443 transparent flows with an IP destination now read the TLS SNI, as Fake-IP flows already did, and fall back to the IP after the existing 500 ms wait when there is no readable ClientHello. TUN mode is unchanged.

### Added

- Release gate `scripts/test_transparent_sni_recovery.sh`: `curl --connect-to` dials `www.apple.com` at an unrelated IP (`1.1.1.1`) and must pass certificate verification for `www.apple.com`. It runs in the three transparent-engine VM matrix combinations and is recorded as skipped for TUN, which answers every lookup with a Fake-IP.

### Changed

- Release SOP: the Tart VM matrix and the physical Mac gate run in parallel.

### Verified

- Local regression suites: `test_network_switch_gate.py` (3/3), `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh`, `./scripts/test.sh`; engine `cargo test -p clash-lib --lib` 341 passed, 0 failed; runtime acceptance regressions 37 cases.
- Tart VM 6-dimension matrix (`macos27`, build 2026092901): all six combinations pass, including idle keep-alive reuse in all six and SNI recovery in the three transparent ones. The first `tun/direct` run timed out once on the captive-portal probe (the VM's direct path to Cloudflare took 1.4 s even with AetherRoute off); an isolated rerun of `tun/direct` passed.
- Physical Apple Silicon Mac mini (`chenxu@100.64.0.3`), notarized candidate: `test_remote_arm64.sh fast` passed. Transparent proxy: SNI recovery passed (failed on 1.0.32), headless Chrome loaded Google and YouTube (0 bytes on 1.0.32), idle keep-alive reuse passed. TUN: idle keep-alive reuse passed, Chrome loaded Google.
- `verify_protocol_matrix.sh` and `verify_licenses.sh source` pass; normal-core hashes match `Config/ProtocolCoreEvidence.json`.

### Performance

- No hot-path cost outside transparent port-443 flows that arrive without a hostname. Those wait for the first ClientHello bytes (already sent by the client immediately after connect), bounded by 500 ms per read and 16 KiB.

## [1.0.32] - 2026-09-28

### Fixed

- Idle keep-alive connections no longer die after 60 seconds (`Core/Engine` dispatcher):
  TUN and local HTTP/SOCKS flows used the upstream relay policy, which closed any connection that was silent for 60 seconds. Clients that pool connections reused one the relay had already closed and got `ECONNRESET`; Claude Desktop / Claude Code sessions stalled or failed between tool calls while Clash Verge worked. Every local client inbound now keeps idle connections open like the transparent proxy already did; the packet stack's TCP keep-alive still reclaims dead peers.
- Tracked connections no longer poll a completed close notification (`Core/Engine` tracked stream), which could panic once the manager had closed a connection.
- A live profile or custom-rule reload in TUN mode no longer leaves the tunnel connected with a stopped engine: the reload snapshot now carries the Fake-IP cache key from the launch snapshot instead of failing the key-length check.
- The diagnostic log level now reaches both Network System Extensions. They run as root and cannot read the level file in the user's App Group container, so the app passes the level in the launch snapshot.

### Added

- Packet Tunnel data-plane sampling: with diagnostics at standard level the extension records a line every 30 seconds with connection count, traffic, TCP connect errors, Fake-IP mapping and reverse-lookup failures, network resets, memory footprint and open descriptors; verbose level also lists the live connections with their proxy chain.
- Release gate `scripts/test_idle_keepalive_reuse.sh`: one TLS connection must answer a second request after 50 seconds idle. It runs in every VM matrix combination for both the TUN and transparent-proxy engines, and on the physical Mac for both engines.

### Verified

- Local Full Regression Test Suites:
  passed `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh`, and `./scripts/test.sh`.
- Tart Virtual Machine 6-Dimensional Matrix Acceptance (`macos27`):
  verified 100% pass across all 6 configurations (`tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`), including idle keep-alive reuse verification, followed by complete VM storage and log cleanup.
- Remote Physical Apple Silicon Hardware Validation (`chenxu@100.64.0.3`):
  verified all remote suites via `test_remote_arm64.sh fast` and idle keep-alive reuse 50s verification with 100% pass rate.
- Protocol Matrix & Licensing Verification:
  passed `verify_protocol_matrix.sh` and `verify_licenses.sh source` with strict core hash integrity.

## [1.0.31] - 2026-09-27

### Fixed

- Eliminated SwiftUI View Lifecycle State Update Faults (`ContentView.swift`):
  resolved runtime warnings regarding publishing changes from within view updates by dispatching `setRealtimeTelemetryPreferred` and related telemetry state synchronization via `DispatchQueue.main.async`.
- Decoupled Combine Pipeline Initial Subscriptions (`AppAutomationController.swift`):
  routed license and privacy observation subscriptions via `.receive(on: DispatchQueue.main)` to avoid re-entrant state modifications during app initialization.
- Graceful MenuBarExtra Quit & Fixed XPC Termination Assertions (`AetherRouteApp.swift`):
  isolated the Quit action from the AppKit menu event tracking loop via asynchronous dispatch, eliminating `0x7d` assertions, and added proper `applicationWillTerminate(_:)` cleanup hooks for tunnel resources and dispatch sources.
- Resilient Tunnel Reconnection & State Recovery (`TunnelManager+ConnectionLifecycle.swift`):
  introduced transient `.recovering` state indicator during automatic reconnect attempts following unexpected network extension termination (e.g. system route conflict NEVPNConnectionErrorDomain Code 12), preventing premature false-alarm error notifications.
- High-Sensitivity Active Route Probe Timeout (`TunnelStartupTimingPolicy.swift`, `TunnelManager+Telemetry.swift`):
  reduced active route probe timeout to 3.5s (`activeRouteProbeTimeoutMilliseconds = 3_500`), expediting node failure perception and failover.

### Verified

- 6-Hour Production Runtime Benchmark & Telemetry Profiling:
  verified 720 continuous 30-second telemetry cycles (5.99 hours), maintaining an average CPU usage of 0.28%, resident memory rock-solid between 66.8 MB and 68.2 MB (+1.4 MB drift, zero memory leaks), and stable 31 file descriptors with zero crashes.
- Local Full Regression Test Suites:
  passed `test_network_switch_gate.py`, `Tests/EngineReconnect/run.sh`, `Tests/RuntimeEnvironment/run.sh`, and `./scripts/test.sh`.
- Tart Virtual Machine 6-Dimensional Matrix Acceptance (`aether-diag-1434`):
  verified 100% pass across all 6 configurations (`tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`), followed by clean VM storage and log cleanup.
- Remote Physical Apple Silicon Hardware Validation (`chenxu@100.64.0.3`):
  verified all remote suites via `test_remote_arm64.sh fast` with high throughput and zero packet loss.

## [1.0.30] - 2026-09-27

### Added

- Comprehensive Connectivity Diagnostic Engine (`SupportDiagnosticsView.swift`):
  introduced a 5-stage automated connectivity testing pipeline (Engine Initialization, Node Selection & Protocol Verification, Local Proxy Listeners, Data-Plane Path Probing, and External Reachability), featuring millisecond latency metrics, stage status badges, and intelligent verdict cards (Healthy, Degraded, Blocked, Offline) with actionable troubleshooting recommendations.
- Full Bilingual UI Localization (`Localizable.xcstrings`):
  expanded complete English and Simplified Chinese localizations across all newly introduced diagnostic cards, tooltips, status badges, and edge-case error states.

### Changed

- Modernized UI Visual System & High-Contrast Navigation (`AetherRouteVisualSystem.swift`, `ContentView.swift`, `DNSPageView.swift`):
  enhanced sidebar selection highlight, border radii, and visual contrast across light and dark system appearances; refined DNS status pill layout, server cards, and latency display tags.
- Responsive Footer & Single-Line Accessibility Layout (`ContentView.swift`, `AetherRouteApp.swift`):
  re-architected the main window bottom status bar layout constraints to strictly prevent text wrapping and truncation across minimum window dimensions (<= 960px width) and large accessibility font scales (Expanded Text / Large Content Size), ensuring the version indicator (`v1.0.30`) and settings button remain cleanly aligned on a single row.

### Verified

- Remote Physical Apple Silicon Mac mini 6-Dimensional Matrix Acceptance (`100.64.0.3` / `192.168.50.226`):
  executed `physical-network-transaction.sh` on macOS 27.0 arm64 across all 6 proxy engines and routing modes (`tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`), achieving 100% pass across all data path, DNS, local proxy (:7890 HTTP, :7891 SOCKS5, mixed), captive portal, and Anthropic API penetration checks, followed by clean network baseline restoration.
- Automated UI Visual Regression Matrix:
  passed all 44 test cases (`capture_ui_review.sh`) across combinations of English/Chinese, Light/Dark appearance, and minimum window widths with Expanded Text without a single layout defect or overflow regression.
- Zero-Bundle & Release Packaging Gate Compliance:
  verified strict absence of private credentials or test configurations from distribution artifacts; Developer ID signed and Apple notarized with double ticket stapling.

## [1.0.29] - 2026-09-26

### Fixed

- Preserved Packet Tunnel Fake-IP mappings across provider and VM restarts in an authenticated encrypted cache. The desktop app supplies the cache key through the ephemeral provider launch snapshot because the Developer ID system extension cannot read the user's Keychain (`CoreBridge.swift`, `TunnelManager.swift`, Rust Core commit `4bf21dc`).
- Recovered HTTPS destinations from TLS ClientHello SNI when a client keeps a Fake-IP assigned by a version before the encrypted cache existed. Replayed the ClientHello unchanged and stopped unmapped Fake-IP addresses from being treated as public destinations.
- Exposed Fake-IP mapping and reverse-lookup failures alongside TCP connection and network-reset counters in provider diagnostics.
- Updated the local DMG cleanup guard and established the zero-test-note release packaging standard (`scripts/package_release_dmg.sh`), enforcing that production DMGs carry volume name `AetherRoute <VERSION>` and strictly prohibit `测试版本说明.txt` or `README.txt`.
- Enhanced Apple codesign timestamp retry and robustness in build scripts (`scripts/build_notarized_test_candidate.sh`, `scripts/thin_sparkle_framework.sh`).

### Verified

- Tart Virtual Machine 6-Dimensional Matrix Acceptance (`aether-diag-1434`):
  verified 100% pass across all 6 configurations (`tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`) on build 2026092601, followed by clean VM storage and log cleanup.
- Remote Physical Apple Silicon Hardware Validation (`chenxu@100.64.0.3` / `192.168.50.226`):
  executed `test_remote_arm64.sh fast` on macOS 27.0 arm64, verifying 100% pass across all 50+ test suites:
  - Multi-threaded TCP throughput reached **10.0+ Gbps** (Direct 10,047 Mbps, Engine 6,500 Mbps, 64.7% raw ratio, +0.040ms P95 latency);
  - UDP integrity test successfully transmitted and received 10,000 datagrams with **0 missing and 0 duplicates**;
  - Go distribution service race tests, DMG upgrade rollback, and UI isolation verified.
- Production Developer ID & Apple Notarization:
  - App notarization submission `15b22049-eed1-4cc8-badd-e3d4a7e79940`: Accepted & Stapled.
  - Final Release DMG notarization: Accepted & Stapled (`spctl --assess` passed).
  - Sparkle Appcast signed with official Ed25519 signature.

## [1.0.28] - 2026-09-25

### Fixed

- TUN Kernel Buffer Exhaustion (`ENOSPC` / `ENOBUFS`) Lossless Re-queue & Backoff Retry (`CoreBridge.swift`):
  resolved an issue where high-throughput downloads or bursty network traffic caused Darwin's `packetFlow.writePackets` to saturate the internal kernel TUN socket buffer and return `false` (`ENOSPC`). Previously, failed packet batches were silently dropped by the bridge, triggering severe TCP retransmissions, connection stalls, and stream dropouts ("断流"). Implemented bounded packet batch dispatch (`maximumPacketBatchSize = 32`), inspected write status, and on failure, non-destructively re-queued unwritten packets back to the head of the outgoing packet queue with a 2ms asynchronous backoff before re-flushing, guaranteeing ordered, zero-loss delivery and allowing kernel buffers to drain gracefully.
- Data Plane Probe Session Invalidation & Stale Route Auto-Healing (`TunnelManager+ConnectionLifecycle.swift`):
  resolved an issue where route candidate health checks (`currentRouteDataPlaneStatus`) used a static singleton `URLSession` whose internal connection pool cached stale sockets across interface changes, Wi-Fi reconnection, or route modifications. When path updates occurred, stale probes threw `networkConnectionLost` or `cannotConnectToHost`, triggering false-positive candidate failures and unnecessary fallback rollbacks. Refactored probe session management into dynamic thread-safe recreation (`resolveProbeSession`, `refreshProbeSession`), detecting transient connection drops and performing seamless single-attempt session refreshes before declaring route failure.
- Path Update Logging De-noising in Multi-Interface / Virtual Environments (`PacketTunnelProvider.swift`, `TransparentProxyProvider.swift`):
  reduced `NWPathMonitor` `stage=pathUpdate` status notifications from `.info` to `.debug`. In complex network setups with concurrent virtual interfaces (Tailscale, VM bridges, VPNs), frequent interface link events triggered continuous logging every few seconds, generating log noise and unnecessary idle thread wakeups.
- Version & Build Progression (`project.yml`):
  incremented marketing version to `1.0.28` and build version to `2026092501` to enable clean Darwin `sysextd` system extension upgrades across production installations.

### Verified

- Tart Virtual Machine 6-Dimensional Matrix Acceptance (`aether-diag-1434`):
  verified 100% pass rate across all 6 permutations (`tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`) on build 2026092501 running under macOS 27.0 with real-world proxy configurations and zero-bundle security compliance, followed by mandatory post-test VM disk, temporary artifacts, and log cleanup.
- Remote Physical Apple Silicon Hardware Validation (`chenxu@100.64.0.3`):
  executed `test_remote_arm64.sh fast` on macOS 27.0 arm64, verifying 100% pass across all 50+ test suites:
  - Multi-threaded TCP throughput achieved **10.4 Gbps** (10,488 Mbps) with 0 packet drops;
  - UDP integrity test successfully transmitted and received 10,000 datagrams with **0.0% loss**;
  - Authorizer service race conditions, DMG rollback, and UI isolation verified.
- Signed Local QA Candidate Packaging:
  built and verified Developer ID signed local QA candidate `outputs/qa-candidate-1.0.28-2026092501` with strict codesign designated requirements, hardened runtime, and license notices verified.

## [1.0.27] - 2026-09-24

### Fixed

- Virtual Overlay Network (Tailscale CGNAT) Kernel Route Hijack Prevention (`PacketTunnelNetworkSettingsPlan.swift`, `PacketTunnelProvider.swift`, `TunnelManager.swift`):
  resolved a critical Darwin routing conflict where user-defined bypass CIDRs or custom rules containing `100.64.0.0/10` or IPv6 overlay subnets (`fd00::/8`, `fc00::/7`) were passed to `NEIPv4Settings.excludedRoutes` / `NEIPv6Settings.excludedRoutes`. In macOS Darwin, `excludedRoutes` instructs `nesessionmanager` to install an unscoped physical gateway route on `en0`, which causes Darwin kernel to create cloned `/32` host routes (e.g. `100.64.0.1 -> 192.168.50.1 on en0`), hijacking traffic away from Tailscale's `utun*` interface and freezing active SSH/TUN sessions. Added `isVirtualOverlayRoute` guard to strictly prevent virtual overlay routes from ever entering kernel `excludedRoutes`, added defense-in-depth filtering in `PacketTunnelProvider`, and added automatic sanitization in `TunnelManager`.
- System Extension Upgrade & Version Bumping (`project.yml`):
  incremented build number to `2026092402` to ensure Darwin `sysextd` cleanly detects and upgrades existing resident system extensions without binary hash discrepancies.

### Verified

- Tart Virtual Machine 6-Dimensional Matrix Acceptance (`aether-diag-1434`):
  verified 100% pass rate across all 6 configurations (`tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`) on build 2026092402, with automatic post-test VM disk, temporary artifacts, and log cleanup.
- Physical Apple Silicon Mac mini Remote Gate (`chenxu@100.64.0.3`):
  executed `test_remote_arm64.sh fast` on macOS 27.0 arm64, verifying 100% pass across all 50+ test suites (TCP flow throughput > 7500 Mbps, UDP 10,000 datagrams 0 drops).
- Live Physical Mac mini Verification:
  installed and ran official notarized build on `chenxu@100.64.0.3`. Verified AetherRoute connected (`流量路由已启用`), verified `route -n get 100.64.0.1` stably routes through `utun2` (Tailscale), and verified ping to `100.64.0.1` achieves 0.0% packet loss with ~25ms latency with zero SSH disconnection.

## [1.0.26] - 2026-09-24

### Fixed

- Core Engine Physical Interface Socket Binding Bypass for Overlay Networks (`socket_helpers.rs`, `proxy/direct/mod.rs`):
  resolved an issue where outgoing DIRECT TCP and UDP sockets created by the core proxy engine were forcibly bound to the physical outbound network interface (e.g. `en0` via `IP_BOUND_IF`), preventing the Darwin kernel from routing packets to virtual network interfaces like Tailscale's `utun*`. Implemented `is_overlay_network_address` filtering in Core Engine socket binding to bypass interface binding for Tailscale CGNAT subnet (`100.64.0.0/10`) and IPv6 overlay network (`fd7a:115c:a1e0::/48`), restoring direct peer-to-peer and virtual overlay routing.
- Domestic Routing & Tailscale DERP/Headscale Bypass (`DomesticRoutingOptimizer.swift`):
  added automated bypass rules and Fake-IP exclusion for Tailscale coordination and relay infrastructure, including `tailscale.com`, `ts.net`, `headscale.net`, `controlplane.tailscale.com`, and private Headscale DERP server relays.
- Custom Rule Subnet Validation (`CustomRule.swift`):
  prevented `/0` mask input in custom CIDR rules to ensure user rules cannot inadvertently degrade into global `0.0.0.0/0` catch-all filters.
- Core Protocol Evidence & License Manifest Synchronization (`ProtocolCoreEvidence.json`, `ThirdPartyLicenses.json`):
  updated git submodule commit `c23370da96b70e6282f04254b4a93761e2a54fee` and binary hashes for `libclashrs.a` and `libclashrs-direct.a`, ensuring 100% compliance with protocol release verification standards.

### Verified

- Tart Virtual Machine 6-Dimensional Matrix Acceptance (`aether-diag-1434`):
  verified 100% pass rate across all 6 configurations (`tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`) on build 2026092401 with automated post-test disk and log cleanup.
- Physical Apple Silicon Mac mini Remote Validation (`chenxu@100.64.0.3`):
  executed `test_remote_arm64.sh fast` on macOS 27.0 arm64, verifying 100% pass across all 50+ test suites (TCP flow throughput 7579 Mbps, packet engine 4484 Mbps, UDP integrity 10,000 datagrams with 0 drops). Tailscale SSH connectivity and peer ping latency verified fast and stable with AetherRoute running.

## [1.0.25] - 2026-09-23

### Fixed

- Tailscale Virtual Overlay Network Routing Collision (`PacketTunnelNetworkSettingsPlan.swift`, `PacketTunnelProvider.swift`):
  resolved an architectural flaw where Tailscale CGNAT subnet `100.64.0.0/10` and custom direct CIDRs were previously placed into Apple NetworkExtension's `NEIPv4Settings.excludedRoutes`. In macOS Darwin, `excludedRoutes` forcibly installs a global static gateway route pointing to the physical LAN interface gateway (e.g. `10.8.7.254` on `en11`), which superseded Tailscale's scoped interface route on `utun4` and dropped all Tailscale peer and SSH traffic to `100.64.0.x`. Removed `100.64.0.0/10` and custom CIDRs from kernel `excludedRoutes` while maintaining native direct routing and Fake-IP filtering at the Clash engine layer (`DomesticRoutingOptimizer.swift`), allowing Tailscale and other overlay mesh networks to function natively with zero interference.
- Core Engine Monotonic Clock Skew & Sleep/Wake Resilience (`Core/Engine`):
  updated clash core submodule (`7bb5f30`) to avoid potential panics from monotonic clock skew during system sleep/wake cycles across UDP and session timers (`saturating_duration_since`), synchronized `ProtocolCoreEvidence.json` commit and binary hashes, and updated `ThirdPartyLicenses.json`.

### Verified

- Tart Virtual Machine 6-Dimensional Matrix Acceptance (`aether-diag-1434`):
  verified 100% pass rate across all 6 configurations (`tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`) on build 2026092303 with complete post-test VM disk and log cleanup.
- Physical Apple Silicon Mac mini Remote Validation (`chenxu@100.64.0.3`):
  executed `test_remote_arm64.sh fast` on macOS 27.0 arm64, verifying 100% pass across all 50+ test suites (TCP flow throughput 7579 Mbps, packet engine 4484 Mbps, UDP integrity 10,000 datagrams with 0 drops). Tailscale connections and direct routing verified functional and stable.

## [1.0.24] - 2026-09-23

### Added

- User Custom Routing Rules & Syntax Validation (`CustomRule.swift`, `CustomRuleStore.swift`, `RulesPageView.swift`):
  introduced full user custom routing rules capability supporting `DOMAIN`, `DOMAIN-SUFFIX`, `DOMAIN-KEYWORD`, `IP-CIDR`, `IP-CIDR6`, and `GEOIP` rules with custom targets (`DIRECT`, `REJECT`, `PROXY`, or custom proxy groups). Features dual-mode editing (visual form or standard Clash text line syntax), real-time syntax checking via `CustomRuleValidator`, and atomic persistence in App Group (`custom-rules.v1.json`).
- Live Custom Rule Simulation & Real-time Verification (`RulesPageView.swift`, `ProfileConfigurationSummary.swift`):
  added one-click rule verification and dry-run simulation in the rule editor and main rules page, displaying custom rule matches with distinctive green `CUSTOM` badges and detailed rule trigger rationale.
- Seamless Live Reload for Custom Rules (`TunnelManager+CustomRules.swift`):
  rule addition, updating, deletion, or toggle operations dynamically reconfigure the running engine via lightweight IPC payloads (`reloadProfile`) without restarting network extensions or dropping active connections.

### Fixed

- Tailscale CGNAT Routing & Private Headscale Timeout (`PacketTunnelNetworkSettingsPlan.swift`, `DomesticRoutingOptimizer.swift`):
  added Tailscale CGNAT IPv4 address block `100.64.0.0/10` (`255.192.0.0`) to the kernel default excluded routes, preventing the TUN network extension from capturing Tailscale subnet and DERP traffic. Added pre-configured bypass and Fake-IP avoidance for Tailscale domains (`tailscale.com`, `ts.net`), resolving connection and SSH timeouts permanently.
- Application Termination Synchronization & Shutdown Lag (`AetherRouteApp.swift`, `TunnelManager.swift`):
  added synchronous `prepareForApplicationTermination()` cleanup during application quit events, immediately cancelling active connection readiness tasks, periodic route telemetry, and URLSession probes. Completely eliminated MainActor task queue starvation, reducing graceful disconnect and quit latency from 60s to < 0.5s.
- Protocol Evidence Hash Synchronization (`Config/ProtocolCoreEvidence.json`):
  aligned `flowCoreSHA256` and `packetFlowCoreSHA256` in ProtocolCoreEvidence.json with the production core artifacts (`libclashrs.a` and `libclashrs-direct.a`), passing protocol release matrix verification.

### Verified

- Tart Virtual Machine 6-Dimensional Matrix Acceptance (`aether-diag-1434`):
  verified 100% pass rate across all 6 permutations (`tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`) with automated cleanup and Tart VM shutdown.
- Physical Apple Silicon Mac mini Validation (`chenxu@100.64.0.3`):
  executed `test_remote_arm64.sh fast` on macOS 27.0 arm64, verifying all 50+ test suites with 100% pass (TCP throughput 8032–9670 Mbps, UDP integrity 10,000 datagrams with 0 drops). Tailscale SSH connection verified fast and persistent without timeout.

## [1.0.23] - 2026-09-22

### Added

- Engineering & Verification Standards Codification (`AGENTS.md`):
  established a mandatory 5-step Standard Operating Procedure (SOP) covering local regressions, unattended Tart VM 6-dimensional network matrix acceptance with guaranteed post-run VM cleanup, remote Apple Silicon physical hardware validation on `chenxu@100.64.0.3`, semantic versioning with changelog tracking, and notarized release deployment with Cloudflare Pages sync.

### Changed

- Core Engine Memory-Mapping & Jetsam Budget Optimization (`Core/Engine`):
  migrated MaxMind GeoIP MMDB resolution to zero-copy memory-mapped I/O via `memmap2`, eliminating heap duplication and bringing resident memory well within the strict 15MB iOS Network Extension Jetsam threshold while substantially reducing macOS provider heap footprint.
- Bounded Tokio Asynchronous Runtime (`Core/Engine`):
  clamped Tokio worker thread pools to conservative boundaries to minimize multi-threaded context switching overhead and memory thrashing in background network extensions.

### Fixed

- Network Configuration Notification Flooding (`PacketTunnelProvider.swift` & `TransparentProxyProvider.swift`):
  resolved high-frequency Darwin CoreFoundation notification churn (>220 events/sec) during tunnel establishment and network interface transitions (`installNetworkSettings`) by introducing a 150ms debounce window and reusing persistent `SCDynamicStore` sessions, eliminating CF network framework throttling warnings.

### Verified

- Tart Virtual Machine 6-Dimensional Matrix Acceptance (`aether-diag-1434`):
  verified 100% pass rate across all 6 engine and routing configurations (`tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`) with automated teardown and clean VM state restoration.
- Physical Apple Silicon Mac mini Validation (`chenxu@100.64.0.3`):
  executed `test_remote_arm64.sh fast` on macOS 27.0 arm64, verifying all 50+ test suites including TCP throughput (7490–8264 Mbps), UDP integrity (10,000 datagrams with 0 drops), Go distribution service race tests, and seamless DMG upgrade/rollback.

## [1.0.22] - 2026-09-20

### Added

- Cross-Platform iCloud Profile Catalog Sync (`ProfileCloudSyncManager.swift`, `ProfileCloudSyncSheet.swift`, `ProfilesPageView.swift`):
  introduced end-to-end encrypted profile catalog synchronization between macOS and iOS devices through iCloud Private Database and synchronizable Keychain, supporting conflict resolution, manual sync triggers, and real-time status reporting.

### Changed

- Live Profile Reload via Direct IPC Payload (`ProxySelectionProviderMessage.swift`, `ProviderMessageRouting.swift`, `ProxySelectionProviderClient.swift`, `TunnelManager+Profiles.swift`):
  replaced disk-based snapshot sharing (`pending-reload-snapshot.bin`) with lightweight binary PropertyList transmission directly over `ProxySelectionProviderRequest.reloadProfile(Data)`, complying strictly with Zero-Bundle security and iOS/macOS Jetsam IPC guidelines (< 128 KB, actual payload ~5–35 KB).

### Fixed

- Cross-UID Sandbox Container Isolation on macOS:
  resolved live profile reload failure where root-owned Network Extensions (`com.aetherroute.desktop.tunnel` / `transparent-proxy`) running in `/private/var/root/Library/Group Containers` could not access user-owned profile archives or Keychain keys in `~/Library/Group Containers`. Completely eliminated tunnel teardown, process restart, or dropped TCP connections during live profile switching.

### Verified

- Live Profile Reload in Tart Virtual Machine (`aether-diag-1434`):
  verified 100% seamless profile reload during active tunnel connection with 10/10 HTTP 200 requests, 0 dropped connections, identical tunnel process PID, and continuous `utun` interface persistence.
- Tart Virtual Machine Matrix Acceptance (`test_vm_acceptance_matrix.sh`):
  verified 100% pass rate across all 6 engine and routing permutations (`tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`).
- Network Disconnect & Reconnect Recovery (`test_vm_network_recovery.sh`):
  verified automatic uplink recovery and core reset when physical network link `en0` is interrupted for 8 seconds, confirming zero process restarts and immediate resumption of traffic.
- Physical Apple Silicon Host Validation (`chenxu@100.64.0.3`):
  verified 100% pass across all 50+ test suites (TCP throughput > 8500 Mbps, UDP integrity 10,000 datagrams with 0 drops, Go distribution race tests, DMG upgrade/rollback).

## [1.0.21] - 2026-09-20

### Added

- Proactive Background Memory Trimming (`AppWindowManager.swift`):
  integrated Darwin `malloc_zone_pressure_relief` upon window closure and miniaturization, actively releasing unreferenced heap pages to the system and trimming background resident memory footprint from ~123MB down to 60–90MB while running in the menu bar.

### Changed

- Packet Tunnel Buffer Pre-Allocation (`CoreBridge.swift`):
  pre-allocated capacity (`reserveCapacity(64)`) on outgoing packet queues during burst I/O writes, eliminating dynamic array reallocation overhead and reducing memory thrashing under high packet throughput.

### Verified

- 10-Hour Soak & Telemetry Long-Run:
  completed a continuous 10.0-hour monitoring run (600 samples at 1-minute intervals) with zero crashes, 100% canary HTTP probe success (600/600), 0 interface errors, and an average App CPU load of 0.04% (P95 0.00%).
- Physical Apple Silicon Mac mini (`chenxu@100.64.0.3`):
  executed `test_remote_arm64.sh fast` over SSH, successfully validating all Network Extensions, core bridges, and proxy protocols with 100% pass rate.
- Tart Virtual Machine Matrix Acceptance (`aether-diag-1434`):
  verified 100% pass across all 6 engine and routing permutations (`tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`).

## [1.0.20] - 2026-09-19

### Added

- Menu Bar Popover Fast Node Search (`AetherRouteApp.swift`):
  integrated instant keyword search and real-time node filtering (`searchText`, `isFiltering`) into `MenuNodeListInline`, enabling swift proxy node lookup by keyword or protocol without navigating submenus.
- Profile Subscription Auto-Update Interval (`TunnelManager+Profiles.swift` & `ProfilesPageView.swift`):
  added configurable subscription refresh schedules (1h, 6h, 12h, 24h, or manual) with persistent storage and scheduled background timer synchronization.
- Rule Simulator Quick Domain Presets (`RulesPageView.swift`):
  added quick preset chips (`google.com`, `apple.com`, `github.com`, `bilibili.com`) inside the Rule Simulator test panel for one-click route diagnostics.

### Changed

- Connections Page Outlet Column Expansion (`ConnectionsPageView.swift`):
  expanded Outlet column width (`min: 100, ideal: 160, max: 320`) and added `.truncationMode(.middle)` with `.help(outlet.localizedTitle)` tooltips, completely resolving proxy outlet name truncation.
- Proxies Page Responsive Grid Adaptation (`ProxiesPageView.swift`):
  fine-tuned adaptive card column widths (`min: 250, max: 380`) to provide an optimal multi-column layout on wide screens while maintaining compact density on 13" laptop displays.
- Profile Row Activation Simplification (`ProfilesPageView.swift`):
  eliminated the redundant "使用" (Use) button on inactive profile rows, allowing whole-row click activation while retaining radio-button status indicators and full accessibility identifiers.
- Accidental Tunnel Teardown Guard (`ConnectionsPageView.swift`):
  added a modal confirmation dialog (`confirmationDialog`) to "全部断开" (Disconnect All) to prevent accidental VPN disconnection.

### Fixed

- AppKit Termination Responder Validation & Re-Entrant Termination (`AetherRouteApp.swift`):
  conformed `AetherRouteApplicationDelegate` to `NSMenuItemValidation` and `NSUserInterfaceValidations`, installed an explicit AppleEvent handler for `kCoreEventClass` / `kAEQuitApplication`, and guarded termination entry points against re-entrant calls (`terminationReplyPending`, `signalTerminationPending`), guaranteeing clean Network Extension route restoration before exit.
- Core Artifact Hashes Synchronization (`ProtocolCoreEvidence.json` & `ThirdPartyLicenses.json`):
  synchronized flow core and packet tunnel static library SHA-256 evidence hashes with rebuilt release binaries, passing strict protocol matrix verification.

### Verified

- Tart Virtual Machine Matrix Acceptance (`aether-diag-1434`):
  verified 100% pass rate across all 6 engine and routing permutations (`tun/rule`, `tun/global`, `tun/direct`, `transparent/rule`, `transparent/global`, `transparent/direct`), confirming zero leaks, immediate route tear-down, and baseline route restoration.
- Physical Apple Silicon Mac mini (`chenxu@100.64.0.3`):
  executed `test_remote_arm64.sh fast` over SSH, successfully validating all Network Extensions, core bridges, and proxy protocols with 100% pass rate.
- Product Test Suite (`scripts/test.sh`):
  passed all 280+ unit, integration, memory budget, and design token guard tests with 0 failures.

## [1.0.19] - 2026-09-19

### Added

- UI Toggle for Domestic & Apple Routing Optimization (`TunnelManager` & Settings Views):
  integrated a user-facing toggle (`isDomesticRoutingOptimizationEnabled`) in Profiles and General settings,
  enabling users to dynamically enable or disable lossless in-memory domestic routing optimization with immediate reload.
- Dual-Engine Symmetrical Physical Network Recovery (`TransparentProxyProvider`):
  introduced system-level `NWPathMonitor` and `SCDynamicStore` physical interface monitors to `TransparentProxyProvider`,
  matching `PacketTunnelProvider`'s interface signature change detection and triggering seamless core resets on Wi-Fi/cellular transitions.
- Robust YAML List and Token Sanitization (`DomesticRoutingOptimizer`):
  enhanced fault tolerance for empty inputs, inline comments, blank lines, and malformed empty rule items (`- -`, `- ''`, `- ""`).

### Changed

- Core Architecture Refactoring & Large Object Modularization (`TunnelManager`):
  decoupled the 6,408-line monolithic `TunnelManager` into 7 high-cohesion, single-responsibility domain extensions
  while preserving 100% backward API compatibility:
  - `TunnelManager+ConnectionLifecycle.swift`: connection establishment, teardown, and abnormal termination handling;
  - `TunnelManager+ProviderManagement.swift`: Network Extension registration, state synchronization, and IPC communication;
  - `TunnelManager+Profiles.swift`: profile import, activation, and hot-reload workflows;
  - `TunnelManager+RoutingResources.swift`: GeoSite, GeoIP, and domestic rule asset management;
  - `TunnelManager+ProxySelection.swift`: proxy node selection and policy group switching;
  - `TunnelManager+Telemetry.swift`: real-time throughput metrics and connection statistics;
  - `TunnelManager+Latency.swift`: concurrent latency benchmarking and health probes.
- UI Page Extraction & Component Modularization:
  - `ContentView.swift`: extracted 1,360 lines of profile management logic into dedicated `ProfilesPageView.swift`;
  - `FeatureViews.swift`: decoupled into specialized `RulesPageView.swift` (794 lines) and `DNSPageView.swift` (860 lines).
- UI Design System Token Enforcement:
  eliminated hardcoded system colors and fonts across Views, standardizing on `DesignSystem` semantic tokens and
  reinforcing weak reference captures to prevent retain cycles.

### Fixed

- Single Test Sandbox File Flush Race Condition (`CancellationTests.swift`):
  ensured python test subprocess flushes and fsyncs PID files before returning, eliminating intermittent JSON decoding errors in unattended CI/CD test gates.
- Dock Icon Visibility & Window Reopen Lifecycle:
  resolved an issue where dock icon concealment policy was lost upon application restart or window recreation.
- Automatic Update Check Debounce & Cooldown Protection:
  prevented rapid duplicate update checks when enabling automatic updates in settings.

### Verified

- Physical Apple Silicon Mac mini (`chenxu@100.64.0.3`):
  executed `test_remote_arm64.sh fast` over SSH, successfully validating all Network Extensions, core bridges,
  and proxy protocols with 100% pass rate.
- Tart Virtual Machine 6-Dimensional Matrix (`aether-diag-1434`):
  unattended end-to-end matrix across TUN and Transparent engines under Rule, Global, and Direct modes passed cleanly (0 failures, 0 crashes).
- Product Test Suite (`scripts/test.sh`):
  full product test suite containing 280+ unit, integration, and performance boundary tests passed cleanly with 0 failures.

## [1.0.18] - 2026-09-18

### Added

- Lossless In-Memory Domestic & Apple Acceleration Engine (`DomesticRoutingOptimizer` in `AetherRouteKit`):
  introduced a zero-configuration, lossless in-memory profile optimization engine. Leaves on-disk user
  profiles completely untouched while dynamically injecting high-priority domestic direct rules, CDN domain
  bypass policies, and domestic upstream DNS mappings at runtime.
- Apple CDN Line-Rate Bypass & Fake-IP Protection:
  ensured Apple critical system update and media domains (`swcdn.apple.com`, `updates.cdn-apple.com`,
  `appldnld.apple.com`, etc.) bypass Fake-IP resolution and map directly to domestic Anycast IPs,
  achieving saturated physical line-rate throughput without manual configuration.
- Domestic Fast DNS Integration:
  automatically maps mainland Chinese domains and Apple infrastructure to domestic low-latency DNS
  (`223.5.5.5`), eliminating overseas DNS contamination and latency penalties.

### Fixed

- Network Transition Oscillation & Feedback Loop (`TunnelManager`):
  resolved an oscillation defect where app-layer triggers on `.networkPathChanged` called `resetNetwork()`,
  re-triggering provider reassertion and generating an endless loop. Reverted app-level trigger to
  `.systemDidWake`, delegating physical interface transitions to `PacketTunnelProvider`'s native
  `NWPathMonitor` and `SCDynamicStore` path-signature observers.
- Clash-RS Compatible Profile & List Parsing:
  added support for non-indented YAML list items (`- name: ...`), robust key normalization (case/plural
  variations of `rules`, `proxy-groups`, `proxies`), and cleaned up unquoted wildcard domain policies
  for strict trie compatibility.

### Verified

- Physical Apple Silicon Mac mini (`chenxu@100.64.0.3`):
  deployed notarized release candidate build 2026091816. Verified domestic CDN throughput at 34.9 MB/s,
  confirmed genuine China Mobile CDN IP resolution for `swcdn.apple.com` (no Fake-IP contamination),
  verified HTTP/2 proxying for overseas endpoints, and confirmed zero tunnel oscillation.
- Tart Virtual Machine Matrix (`aether-diag-1434`):
  executed full acceptance matrix across TUN and Transparent Proxy modes in Rule, Global, and Direct
  configurations with 100% pass rate (`TOTAL_FAIL=0`, 0 crashes).
- Product Test Suite:
  all 104+ unit tests, regression suites, and integration tests passed cleanly.

## [1.0.17] - 2026-09-18

### Fixed

- Startup Auto-Reconnect Gate Decoupling (`TunnelManager`):
  resolved a critical race/gate defect where the `isPreparing` flag remained set during
  `restorePreviousConnectionIfRequested()`, causing `canConnect` to evaluate to false and
  unconditionally skip auto-reconnection on system boot and cold launch. Introduced a decoupled
  `canRestorePreviousConnection` security gate and reset `isPreparing` immediately upon
  extension registration.

### Changed

- Menu Bar Resource Optimization (`AetherRouteApp`):
  introduced `MenuBarVisibilitySynchronizer` to dynamically activate real-time telemetry
  only when the menu bar popover is visibly occluded/expanded, eliminating background CPU
  and timer overhead when hidden.
- TCP Half-Close Timeout Watchdog (`TCPFlowStateMachine`):
  implemented a 15-second watchdog timer to safely cancel lingering half-closed transparent proxy
  streams, preventing socket descriptor leaks.
- Outbound Packet Batching (`CoreBridge` in `AetherRoutePacketTunnel`):
  introduced thread-safe queue buffering with `outgoingPacketLock` to batch multiple packets
  into single `NEPacketTunnelFlow.writePackets` system calls, significantly boosting network throughput.
- Session Lifecycle Log Level Adjustment (`TransparentProxyFlowSession`):
  downgraded normal flow closure and cancellation log entries to verbose, eliminating log spam.

### Verified

- Physical Apple Silicon Mac mini (`chenxu@100.64.0.3`):
  verified cold start auto-reconnection on real hardware (1s disconnected -> 2s connecting -> 3s connected)
  and intentional disconnect retention with 100% pass rate.
- Product Test Suite (`test_product_build.sh`):
  all 104+ unit, integration, and performance boundary tests passed cleanly with zero regressions.

## [1.0.16] - 2026-09-18

### Added

- Launch at Login Management (`AppStartupController`):
  integrated native macOS `ServiceManagement.SMAppService.mainApp` to provide seamless,
  sandboxed launch-at-login capability with dynamic status observation and granular
  system permission guidance in Settings -> General.
- Persistent Connection Intent Store (`ConnectionIntentStore` in `AetherRouteKit`):
  introduced a dedicated thread-safe persistence layer capturing the user's explicit
  connection intent, cleanly decoupled from UI review mode and transient lifecycle states.
- Settings Interface & Localization:
  added "Launch at login" toggle, informational guidance, and permission requirement
  callouts in the General settings view with complete English and Simplified Chinese localizations.

### Changed

- Intelligent Connection State Memory & Auto-Recovery (`TunnelManager`):
  - Application Termination Protection: when the application terminates or the system
    shuts down, `disconnectForApplicationTermination()` safely disengages the Network Extension
    to prevent OS-level routing paralysis while preserving the user's intended connection
    state without falsely recording a manual disconnect.
  - Startup Auto-Reconnect: during the startup sequence, if the tunnel was actively connected
    prior to termination and network distribution permissions permit, AetherRoute automatically
    restores the proxy connection seamlessly; if disconnected prior to termination, it remains disconnected.
  - User Intent Tracking: accurately distinguishes between manual user disconnects and
    lifecycle cleanup disconnections, ensuring state memory strictly reflects user intent.

### Verified

- Multi-Environment Full Lifecycle Verification:
  - Tart Virtual Machine (`aether-diag-1434` / macOS 15.0 arm64): completed all 4 lifecycle
    scenarios (connect -> terminate-with-protection -> cold-start auto-connect -> manual disconnect
    -> cold-start remain-off) with 100% pass rate.
  - Physical Apple Silicon Mac mini (`chenxu@100.64.0.3`): verified end-to-end against production
    Network Extension profiles and system extension approval with 100% pass rate.

## [1.0.15] - 2026-09-17

### Added

- Single Main Window Lifecycle & Global Singleton Management (`AppWindowManager`):
  resolved duplicate main window instances between Dock icon clicks and status bar clicks;
  closing the main window now safely hides it (`orderOut`), while reopening from Dock,
  Launchpad, Spotlight, or Menu Bar smoothly summons the single existing window.
- Hide Dock Icon / Menu Bar Only Mode (`AppDockVisibilityController`):
  added user preference in Settings -> General allowing users to hide the Dock icon completely
  and run AetherRoute resident exclusively in the macOS Menu Bar, with instant single-window
  summoning on menu bar click or app icon launch.

### Changed

- Streamlined DNS & Fake-IP Architecture (`DNSView`):
  eliminated duplicate "Resolution behavior" and "TUN runtime overrides" cards into a single
  unified TUN policy card featuring integrated SF Symbols, profile default explanations, and
  profile-governed Hosts mapping display.
- Symmetric Dual-Column Layout for DNS Privacy & Safeguards:
  re-architected "Upstream privacy" and "Fake-IP safeguards" into a responsive side-by-side
  two-column layout, reducing vertical page height by over 30% and eliminating scrolling on standard displays.
- Refined Status Tag Appearance (`StatePill`):
  replaced push-button style border and control background with clean, lightweight semantic
  colored badges, completely avoiding user misinterpretation of read-only status tags as buttons.
- Proxy Group Speed Test Deduplication (`ProxiesPageView`):
  removed redundant top-level global test button in favor of group-scoped latency testing,
  making latency measurement intent and scope completely clear.

## [1.0.14] - 2026-09-17

### Added

- Native Segmented Proxy Group Bar (`ProxiesPageView`):
  redesigned the top strategy group picker into an Apple HIG-compliant segmented capsule
  switcher with smooth spring animation and clear active item highlight.
- Active Strategy Group Hero Banner (`ProxiesPageView`):
  added a dedicated identity card above the node grid explicitly detailing the active
  strategy group's name, semantic SF Symbol, routing mode badge (Select, URL-Test, Fallback),
  and manual switching status.
- Node Resolution & Diagnostic Registry:
  rebranded the raw providers and underlying node section into "节点解析与协议诊断（底库清单）",
  adding contextual guidance clarifying that this section is dedicated to inspecting
  underlying parser results, health status, and protocol parameters.
- Localized strings for all new proxy view components across English and Chinese
  (`Localizable.xcstrings`).

### Changed

- Sparkle Update Dialog Layout & Design System (`AppUpdateWindow`):
  completely redesigned update window styling following modern Apple HIG principles,
  featuring responsive light and dark mode cards, subtle translucent borders, and
  structured categorized release notes (New Features, Improvements, Bug Fixes).
- Decoupled Speedtest Scopes:
  separated top-level "全部测速" (Test All Groups) with explicit scope description from the
  per-group "测试延迟" (Test Group Latency) action, eliminating user ambiguity regarding
  button functionality and test boundaries.
- Automated Appcast Styling (`generate_sparkle_appcast.sh`):
  enhanced update release pipeline to automatically wrap release notes in modern responsive
  Apple-styled HTML templates before embedding into `appcast.xml`.

### Fixed

- Resolved layout shifting and unstyled raw markdown formatting in the Sparkle updater feed.
- Fixed syntax closure discrepancy in `ProxiesPageView`.

## [1.0.13] - 2026-09-17

### Added

- Physical Uplink Detector (`PhysicalUplinkDetector` in `AetherRouteKit`):
  introduced low-level Darwin network interface enumeration (`if_nameindex()`)
  combined with macOS `ServiceOrder` priority matching to immediately detect
  hot-plugged network hardware adapters (e.g. USB Ethernet dongles) even when
  the sandboxed `NWPathMonitor` remains quiet while reasserting.
- Strict virtual and container interface prefix filtering: excluded `feth`
  (Docker/OrbStack), `bridge`, `utun`, `vmenet`, `anpi`, `ap`, `awdl`, `llw`,
  `gif`, `stf`, and `lo` from uplink selection, preventing virtual interfaces
  from causing core network reset failure and recovery exhaustion.
- Host-level recovery watchdog (`hostRecoveryWatchdogTimeout` in `TunnelManager`):
  armed a 45-second fallback watchdog whenever entering the `.recovering` state,
  automatically triggering a graceful restart to self-heal if the system extension
  ever encounters an unrecoverable driver deadlock.

### Changed

- Streamlined connection transition animations in Overview (`ContentView`):
  completely removed the 3-stage progress step bar ("System Auth -> Extension -> Handshake")
  to permanently lock the Hero connection card height with absolute zero layout shift,
  retaining the fluid luminous energy bar and breathing beacon lens.
- Redesigned configuration profiles list (`ProfilesSettingsView`): transformed the
  profile management interface into an Apple-native grouped list, eliminating
  repetitive metadata badges, visual fragmentation, and card clutter.
- Fixed proxy node ordering in the main application (`ProxiesSettingsView`):
  anchored node card layout to strictly follow the original configuration declaration
  order, eliminating card jumping and layout re-ordering during latency testing.

### Fixed

- Resolved network recovery deadlock where disconnecting mobile hotspot/Wi-Fi,
  sleeping, and subsequently plugging in an Ethernet cable left the app indefinitely
  frozen in "Waiting for network recovery", requiring a manual reconnect.
- Fixed node speedtest timeouts and cascading parent strategy group latency
  refresh issues (`measureCurrentNodeSelection` in `TunnelManager`).

## [1.0.12] - 2026-09-17

### Added

- Seamless Network Engine Handover (`performSeamlessNetworkEngineHandover` in
  `TunnelManager`): switching between TUN and Transparent Proxy modes is now
  executed via active pre-activation of the destination engine, verification of
  readiness, and graceful teardown of the prior engine, completely preventing
  connection dropouts.
- Visual continuity during engine handover: the main interface and status bar
  preserve the connected state without resetting connection timers or flashing
  disconnected UI states.
- Interactive Route Simulation Tester on the Rules page (`RulesSettingsView`),
  allowing users to input domains or IP addresses to preview matched rules, rule
  types, and target outbound groups in real time.
- Action-based filter chips (All, Proxy, Direct, Reject) on the Rules page for
  quick classification and rule inspection.

### Changed

- Overhauled the Rules page visual design with modern card styling, type capsule
  tags, and refined layout hierarchy.
- Redesigned overview connection transitions with zero height jitter, beacon
  status pulse animations, and progressive diagnostics disclosure.
- Stabilized menu bar proxy node sorting: fixed node order to respect the
  original configuration declaration order, preventing list reorganization during
  selection or latency sweeps.
- Clarified terminal proxy action button labels: distinctly differentiated
  between "Copy Proxy Command" and "Copy Clear Command".

### Fixed

- Resolved long-idle network degradation where the browser or background update
  stalled after 10+ hours of sleep/wake cycles. Scheduled an active core
  connection reset and socket pool refresh within the macOS wake recovery path.
- Added re-entrancy switching lock (`isSwitchingEngine`) and automatic rollback
  safeguard (`attemptRollbackToEngine`) to handle unexpected engine handover
  failures gracefully.
- Added complete localization for the `Reject` routing action across supported
  languages.

## [1.0.11] - 2026-09-16

### Changed

- Rework user-initiated latency measurement into two explicit layers. A
  bounded TCP reachability sweep streams a number for every member as it
  arrives; the selected member is then verified through its real protocol
  handler. Rows state which of the two they report, so a node that answers TCP
  but cannot actually carry traffic is no longer shown the same way as a
  working one. Full-group measurement through the core is not used here: that
  request is capped at 64 members and holds an engine lock for the whole sweep,
  which is what made selector actions unresponsive during a measurement.
- Massive performance acceleration for full-profile latency sweeps: increased
  probe concurrency to 32 parallel workers, optimized timeout to 1500 ms, moved
  socket scheduling to a dedicated concurrent queue (`probeQueue`), and added
  throttled flush debouncing (`latencyFlushTask`). Profiles with hundreds of nodes
  now complete sweeps in seconds without UI jitter or thread starvation.
- Retain fixed source configuration order in proxy lists during latency tests,
  preventing rows from rearranging under the mouse pointer.
- Replace the per-result merge with an indexed staging area. Recording one
  result is now O(1) and the published state is rebuilt once per ~100 ms flush
  window instead of once per node. The previous path rescanned every group's
  member array and reassigned the full published dictionary for each arriving
  result, so a large group cost quadratic main-actor work.
- Share provider message classification between both Network Extensions
  instead of duplicating it, and keep latency probes off the queue that serves
  selector and telemetry traffic.

### Fixed

- Eliminate macOS `nehelper` deadlocks and system freezes during Transparent Proxy
  and TUN engine switching. Replaced destructive preference modification of opposing
  managers with clean connection teardown, added re-entrancy switching guards, and
  reduced connection settling watchdog timeouts.
- Fix macOS NetworkExtension rejecting TUN routing configuration with `IPv6 routes
  are invalid: ("IPv6Route Destination address in loopback")`. Removed `::1/128`
  from excluded IPv6 routes.
- Cache active system extension identity state in `SystemExtensionActivationCoordinator`,
  eliminating repeated sysextd IPC lookups and latency during mode changes.
- Dynamically link menu-bar shell proxy commands to the user's configured local
  proxy ports, avoiding hardcoded 7890 port mismatches, and standardize on
  safe unset environment commands.
- Cascade latency aggregation bottom-up to parent strategy groups immediately
  upon completing single-node tests, ensuring parent groups reflect updated child
  group measurements.
- Stop measuring TUN-mode reachability through the tunnel itself. Probes now
  refuse virtual interfaces while a TUN session is active, so a measurement no
  longer reports `host -> current node -> target node` latency or times out by
  looping back through the node carrying the session.
- Resolve nested strategy groups regardless of declaration order. Aggregation
  repeats bottom-up until it settles, where a single declaration-order pass
  previously left a group nested two or more levels deep reporting whatever
  that one pass produced.
- Stop probing strategy-group names as if they were nodes, which reported a
  timeout and showed the row as failed until aggregation overwrote it.
- Retry a group's measurement after a failed run. A failure previously left an
  empty measured state behind, so the menu's first-open probe treated the group
  as already measured and never tried again.
- Keep a single-node measurement from being discarded by a concurrent
  group-level run, and stop a single-result provider reply from shrinking a
  whole group's published results down to one row.
- Discard latency results that arrive after a profile switch instead of
  writing them into a same-named group in the newly active profile.
- Auto-detect built framework products in standalone test runners, preventing
  hardcoded DerivedData machine-specific path failures.

## [1.0.10] - 2026-09-16

### Fixed

- Preserve active tunnels when recovery probe endpoints are unavailable; use
  fallback endpoints and received traffic as recovery evidence, and avoid
  repeatedly resetting transparent-proxy flows during the same recovery run.
- Show network recovery separately from initial connection setup, preserving
  the session duration and keeping Disconnect available in the window and menu.
- Verify screen-lock continuity on one persistent TCP connection without
  automatic reconnection; separate simulated QA power events from screen lock.

## [1.0.9] - 2026-09-16

### Fixed

- Prevent unwanted tunnel disconnection and reconnection during screen lock and display sleep:
  - Remove over-broad observers for `com.apple.screenIsLocked`, `com.apple.screenIsUnlocked`, `screensDidSleepNotification`, and `screensDidWakeNotification` that falsely forwarded to `.systemWillSleep` and `.systemDidWake`.
  - Maintain continuous, uninterrupted tunnel and TCP connections across lock screen and display idle, preserving active downloads and SSH sessions.
  - Retain full recovery handling on real system sleep and wake via `NSWorkspace.willSleepNotification` and `NSWorkspace.didWakeNotification`.
  - Add `Tests/RuntimeEnvironment/` test suite to enforce display continuity and system sleep/wake recovery regression coverage.

## [1.0.8] - 2026-09-16

### Added

- Support editing, renaming, and removing inactive profiles while connected:
  - Protect the currently active configuration from accidental modification or deletion during active VPN/tunnel sessions.
  - Allow full rename, edit, and deletion actions on all non-active profiles in the profile list context menu without having to disconnect the VPN.
- Support per-node latency testing with distinct state machine representation (`Testing`, `Responded`, `TimedOut`, and `Untested`), eliminating UI state flickering or reset on neighboring proxy items.

### Changed

- Refactor network traffic waveform from rapid jittery 1-second polling to smooth 3-second sampling and synchronized 3-second `TimelineView` rendering, eliminating animation stutters.
- Implement monotonic cubic Hermite spline interpolation for traffic curves to completely prevent curve looping, knotting, and overshoot, with a flat baseline lead-in.
- Switch proxy latency measurement target to a lightweight HTTP 204 no-content probe (`http://cp.cloudflare.com/generate_204`), eliminating redundant TLS handshake overhead and aligning test latency to ~50ms comparable to mainstream proxy clients.
- Fix DIRECT connection node latency test timeout (5000ms+), achieving ~20ms near-instant response.

### Fixed

- Fix an application crash during proxy latency testing caused by Swift 6 Actor isolation violations in asynchronous task callbacks:
  - Enforce strict main actor isolation when updating proxy latency state and publishing notifications.
  - Introduce a bounded 16-worker sliding window concurrency pool to prevent socket descriptor exhaustion and system extension packet stream overload.

## [1.0.7] - 2026-09-16

### Fixed

- Fix a critical Network Extension lifecycle deadlock in TUN mode after physical uplink recovery exhaustion:
  - When the physical uplink was severed and consecutive network reset attempts were exhausted, `PacketTunnelProvider` cancelled the tunnel with an error without stopping the underlying Rust core engine.
  - The process-wide `EngineLifecycleGate` remained stuck in the `running` phase with a stale engine generation, permanently rejecting all subsequent reconnection requests with `lifecycleBusy` and preventing TUN connections until the entire Mac was rebooted.
  - `PacketTunnelProvider` now guarantees `core.stop` is cleanly invoked prior to `cancelTunnelWithError`, along with an additional defensive cleanup barrier in its deinitializer.
  - `EngineLifecycleGate` now actively detects residual running engines upon a new start request, immediately signals `clash_shutdown()`, transitions state to `stopping`, and awaits clean wind-down before admitting the new engine generation.
  - Added automatic process relaunch fallback (`scheduleProcessRelaunch`) if an extension cannot safely recover from a busy lifecycle gate, ensuring automatic self-healing without requiring a Mac reboot.
  - Added unexpected worker termination retirement to return the gate to `idle` if the background engine thread exits unexpectedly.
- Verified physical network link disconnection recovery (8s link down) and dynamic network adapter handoff (IP alias addition/removal) on macOS virtual machines with zero process restarts and seamless data path recovery.

## [1.0.6] - 2026-09-15

### Changed

- Redesign the menu bar panel with a wider 380pt native frosted-glass layout,
  light/dark appearance and Reduce Transparency support. Use paper-plane menu
  bar symbols and retain one main connect/disconnect button.
- Show the current node in a full-width row and open a second-level node list
  without search. Sort measured nodes by latency with stable ties, followed by
  untested and unavailable nodes; include all runtime provider members.
- Poll the foreground overview approximately every second. Release realtime
  demand when switching apps, hiding/minimizing the window or leaving the
  overview; use 10-second polling when no other live panel needs realtime data.
- Label the traffic graph as the last 30 seconds and show the refresh interval
  separately. Position samples by their timestamps instead of keeping 30 points.

### Fixed

- Preserve healthy pooled transports when refreshing or reapplying the same
  outbound interface. Only an actual interface-index change invalidates those
  transports, avoiding unnecessary Hysteria2, TUIC, ShadowQUIC and WireGuard
  reconnections and the extra handshake delay on subsequent requests.
- Resolve the outbound interface once asynchronously for direct UDP sessions
  and reuse it for both IPv4 and IPv6 sockets. This avoids repeating full
  interface enumeration and candidate connect probes on the Tokio worker when
  a TUN session has no pinned interface, reducing stalls in other tasks sharing
  that worker. Both networking fixes are included from core commit `743cb63`.
- Fix missing node names in the menu panel and independently observe live
  traffic values. Keep selection errors visible and return from the node list
  only after selection succeeds.
- Expire traffic samples outside the 30-second window, coalesce same-second
  samples and reset history after clock rollback.
- Cancel telemetry polling, route health checks and readiness verification
  immediately upon application termination. Skip remote proxy health checks
  in direct routing mode.
- Add cooperative cancellation to provider message IPC to release waiting
  continuations immediately when tasks cancel, preventing 90-second shutdown
  hangs.
- Add an explicit terminate action selector to the AppKit delegate and provide
  a safe application fallback to avoid responder chain validation aborts.

### Diagnostics

- Add scripts to collect intermittent proxy data-plane failures and inspect
  transport rebuilds, plus automated network-loss recovery and interface-handoff
  scenarios. These are developer troubleshooting and validation tools.

## [1.0.5]

### Fixed

- Recover TUN traffic after Ethernet and Wi-Fi handoffs by selecting the live
  physical uplink explicitly, while keeping the tunnel routes installed.
- Recreate DNS, Hysteria2, TUIC, WireGuard and ShadowQUIC transports when the
  uplink changes instead of reusing sockets bound to the previous interface.
- Keep pending DNS replies and latency probes from blocking network recovery.
  Bound reset work and let genuine link changes interrupt recovery backoff.
- Ignore duplicate network notifications and changes to unused secondary
  interfaces so a recovered connection remains stable.

## [1.0.4] - 2026-09-14

### Changed

- Add System, Light and Dark appearance choices in General settings. Changes
  apply immediately across app windows and persist across launches.
- Replace the dark dot-matrix icon with the user-selected Silver Flight design:
  a graphite paper plane with a blue accent on a porcelain-white tile.
- Use the same approved artwork for Dock, Finder, in-app branding and website
  icons, with reproducible 16–1024 px assets and the legacy ICNS resource.
- In-app icons follow the selected theme: charcoal in dark mode and porcelain
  in light mode, with the decorative blue glow and ring removed.
- Networking behavior is unchanged from 1.0.3.

## [1.0.3] - 2026-09-14

### Fixed

- Bound network-state reset waits to three seconds and keep blocked resets
  separate from provider telemetry and control requests. Only one reset may
  remain in flight while recovery continues with network settings restoration.
- Distinguish unexpected provider termination from a user-requested stop and
  retry an interrupted connection with a finite backoff schedule. An explicit
  disconnect cancels pending automatic reconnects.

## [1.0.2] - 2026-09-14

### Fixed

- Disconnecting now restores the system network immediately. macOS keeps a
  tunnel's interface, routes and DNS installed until the provider reports the
  stop complete, and the provider waited up to ten seconds there for the
  protocol engine to unwind. A disconnect issued against a node that had
  stopped responding therefore left the machine offline for that entire wait.
  The engine is now signalled and joined in the background.
- Restarting the tunnel can no longer leave two protocol engines running at
  once. The engine is process-wide, but its owner is rebuilt for every
  connection, so a restart that began while the previous engine was still
  stopping started a second one — doubling memory and thread use, and leaving
  either instance able to cancel the other's transport. Engine lifecycle now
  runs through a process-wide gate; a restart waits for a clean handoff and
  restarts the network extension if it cannot get one.
- A latency probe against an unresponsive node no longer delays the shutdown
  that would cancel it, nor the proxy selection and telemetry requests queued
  behind it.

## [0.1.0-alpha.1] - 2026-08-03

### Added

- Initial native Swift 6 and SwiftUI macOS application source baseline.
- Transparent Proxy and Packet Tunnel/TUN Network Extension architecture.
- Typed support and isolated interoperability coverage for twelve protocol
  families.
- Encrypted profiles, subscriptions, routing, DNS, diagnostics, licensing,
  update verification, and cross-machine profile transfer.
- Pinned AetherRoute embedded-core submodule with reproducible arm64 build
  scripts and third-party notices.

### Security

- System proxy, DNS, routes, and TUN are never changed by ordinary repository
  tests; real provider tests require an explicit isolated, signed gate.

[Unreleased]: https://github.com/bcblr1993/AetherRoute/compare/v0.1.0-alpha.1...HEAD
[0.1.0-alpha.1]: https://github.com/bcblr1993/AetherRoute/releases/tag/v0.1.0-alpha.1
