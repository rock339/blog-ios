# 在 macOS 虚拟机中构建并测试 BlogDesk

本方案用于在 **macOS 虚拟机（guest）** 中执行 BlogDesk iOS 工程的构建、单元测试与 UI 测试，产出 `.xcresult` 与模拟器截图。配套脚本为 `scripts/verify-in-vm.sh`，验收项见 `docs/ACCEPTANCE_CHECKLIST.md`。

> **边界声明**：当前交付环境是 Linux 沙箱，没有 Xcode、iOS SDK、CoreSimulator 与硬件虚拟化能力。因此本方案中的 `xcodebuild`、`xcrun simctl`、UI 测试与截图流程 **均未在 macOS 上实际运行过**；Linux 侧只完成了 `bash -n` 静态校验、XML/plist 校验与 `pbxproj` 结构校验。所有需要 Mac 才能确认的内容都列在文末「必须等 Mac 执行才能确认」。

## 1. 许可与硬件前提

1. **macOS guest 只能在 Apple 硬件上虚拟化**。Apple 的 macOS 软件许可仅允许在 Apple 品牌硬件上运行/虚拟化 macOS；不要把 macOS guest 部署到非 Apple 硬件、非 Apple 云主机或转售给第三方。具体条款以你所用 macOS 版本的 Apple 软件许可协议与开发者协议为准。
2. **架构限制**：
   - Apple Silicon Mac：使用 UTM（Virtualization 后端）或 Apple `Virtualization.framework`，只能虚拟化 **macOS 13 Ventura 及以上** 的 arm64 guest。
   - Intel Mac：使用 **VMware Fusion** 虚拟化 macOS guest；Apple Silicon 上的 VMware Fusion 不支持 macOS guest（只支持 ARM 版 Windows/Linux）。
3. 本仓库工程为 iOS 17.0 部署目标、Swift 5、Xcode 15 格式（`objectVersion = 56`），需要 **完整 Xcode**（仅 Command Line Tools 不能构建/测试 iOS App）。
4. 模拟器构建与测试不需要 Apple Developer Team 或真机签名；只有真机安装、Associated Domains 与通行密钥才需要开发者账号与真实 HTTPS 域名（见 `docs/BUILD_AND_RUN.md`）。

## 2. 内存、磁盘与 Xcode 版本建议

| 项目 | 最低建议 | 推荐 | 说明 |
| --- | --- | --- | --- |
| 宿主机内存 | 16 GB | 32 GB | Xcode 编译 SwiftUI + 启动模拟器较吃内存 |
| 宿主机可用磁盘 | 120 GB | 200 GB+ | 需要容纳 guest 虚拟磁盘、Xcode 与模拟器运行时 |
| guest CPU | 4 vCPU | 6–8 vCPU | 不要超过宿主机物理性能核数量 |
| guest 内存 | 8 GB | 12–16 GB | 低于 8 GB 时 Xcode 编译与 UI 测试容易卡死 |
| guest 磁盘 | 100 GB | 150 GB | Xcode 约十几 GB，每个 iOS Simulator runtime 数 GB，DerivedData 与 `.xcresult` 会持续增长 |
| guest macOS | macOS 13 Ventura | macOS 14 Sonoma / 15 Sequoia | Apple Silicon 路径要求 macOS 13+ guest |
| Xcode | Xcode 15.x（需 iOS 17 SDK） | Xcode 16.x（若 guest 为 macOS 14.5+） | 工程最低部署目标 iOS 17.0，必须 Xcode 15.0+ |

Xcode 与 macOS 的对应关系（请以 Apple Xcode 发行说明为准）：

- **Xcode 15.x**：要求 macOS 13.5 或更新，提供 iOS 17 SDK，与工程 `LastUpgradeCheck = 1500` 一致。等 macOS 13 guest 中建议使用它。
- **Xcode 16.x**：要求 macOS 14.5 或更新（更高小版本可能要求更新的 macOS）。若 guest 已升级到 macOS 14.5+，优先用 Xcode 16.x 获取较新的 iOS Simulator runtime。
- 还需安装 **iOS Simulator runtime**（Xcode 15+ 可用 `xcodebuild -downloadPlatform iOS`，或在 Xcode → Settings → Platforms 中下载）。
- Intel Mac 上 Xcode 对 macOS 版本的支持请查 Apple 发行说明；如果宿主机/guest 的系统版本受限，选 Xcode 15.x + iOS 17 SDK 即可满足本工程。

## 3. 路径 A：Apple Silicon（UTM / Virtualization.framework）

### 3.1 使用 UTM 安装 macOS 13+ guest

1. 在 Apple Silicon Mac 上安装 UTM 4.x（`https://mac.getutm.app/` 或 App Store）。
2. UTM → **New VM** → **Virtualize**（不要选 Emulate，模拟 x86 会极慢且不适用于 macOS guest）→ **macOS**。
3. 安装源选择 UTM 内置的 macOS installer 下载（推荐，自动获取 Apple 恢复镜像/IPSW），或选择本地 macOS 13+ 的 `.ipsw`。虚拟机配置建议：
   - CPU 4–8 核、内存 8–16 GB、磁盘 100–150 GB；
   - 网络：**Shared Network（NAT，默认）**；
   - 共享目录：可选，见 3.4 说明；本方案不依赖它。
4. 启动虚拟机，按向导安装 macOS，创建管理员账号；在 guest 中安装完整 Xcode（App Store 或 Apple Developer 下载），然后执行首次初始化：

   ```bash
   sudo xcodebuild -license accept
   sudo xcodebuild -runFirstLaunch
   xcode-select -p
   xcodebuild -version
   xcodebuild -showsdks
   xcodebuild -downloadPlatform iOS    # Xcode 15+；也可在 Xcode > Settings > Platforms 中安装
   ```

5. 开启 guest 的 SSH 便于从宿主机送代码（guest：System Settings → General → Sharing → **Remote Login** 打开）。在 guest 内查 IP：

   ```bash
   ipconfig getifaddr en0
   ```

   宿主机访问：`ssh <guest-user>@<guest-ip>`。UTM 的 Shared Network 下 guest 通常位于 `192.168.64.x`，仅宿主机与 guest 之间可达；guest 可经 NAT 访问外网。

### 3.2 使用 Virtualization.framework（自建宿主工具）

如果不想用 UTM，也可以直接基于 Apple `Virtualization.framework` 写一个 macOS 宿主 App 来创建/启动 macOS guest。核心 API（均需 macOS 13+，宿主 App 需 `com.apple.security.virtualization` entitlement）：

- `VZMacOSRestoreImage.fetchLatestSupported` 获取 Apple 提供的最新受支持恢复镜像；
- `VZMacPlatformConfiguration` / `VZMacHardwareModel` / `VZMacMachineIdentifier` 描述 macOS 虚拟硬件；
- `VZVirtualMachineConfiguration` 配置 CPU、内存、存储（`VZVirtioBlockDeviceConfiguration`）、图形（`VZMacGraphicsDeviceConfiguration`）、网络（`VZNATNetworkDeviceAttachment`）与引导（`VZMacOSBootLoader`）；
- `VZMacOSInstaller` 执行安装；`VZVirtualMachineView` 提供图形界面。

注意：

- 网络用 `VZNATNetworkDeviceAttachment`，guest 通过 SSH/rsync/git 交换仓库与产物；
- Virtualization.framework 的 virtiofs 共享目录面向 Linux guest，不能假定 macOS guest 可用共享目录；本方案统一走 SSH/rsync/git；
- 自建工具需要处理恢复镜像下载、安装进度、虚拟机状态机与图形窗口，维护成本高于 UTM；除非要自动化集群/CI，否则推荐 UTM。

### 3.3 把仓库送进 guest

推荐顺序：

1. **guest 内直接 clone**（网络用 UTM Shared Network / VZNAT）：

   ```bash
   git clone https://github.com/rock339/blog-ios.git
   cd blog-ios
   git checkout main
   ```

   直连 GitHub 慢时可临时用镜像，再改回 origin：

   ```bash
   git clone https://gh-proxy.com/https://github.com/rock339/blog-ios.git
   cd blog-ios
   git remote set-url origin https://github.com/rock339/blog-ios.git
   ```

2. **宿主机 rsync 到 guest**（适合本地有未提交改动时）：

   ```bash
   rsync -av --exclude artifacts --exclude DerivedData \
     /path/to/blog-ios/ <guest-user>@<guest-ip>:~/blog-ios/
   ```

3. **git bundle**（完全离线）：

   ```bash
   # 宿主机
   git bundle create /tmp/blog-ios.bundle --all
   scp /tmp/blog-ios.bundle <guest-user>@<guest-ip>:~/
   # guest
   git clone ~/blog-ios.bundle ~/blog-ios
   ```

### 3.4 共享目录的注意事项

- UTM 4.x 对 macOS guest 提供目录共享（SPICE WebDAV）的能力随版本与配置而变，挂载点/权限并不固定；本方案不假设固定路径。
- 若启用共享目录，先在 guest 里确认实际挂载位置与读写权限，再把仓库 **复制到 guest 本地磁盘**（例如 `~/blog-ios`）后构建；不要在共享目录里直接跑 `xcodebuild`，避免扩展属性、权限、文件锁和性能问题。
- 最稳妥的交付方式仍是 rsync/scp/git bundle。

## 4. 路径 B：Intel Mac + VMware Fusion

1. 在 Intel Mac 上安装 VMware Fusion 13.x（确认你的 Fusion 版本与 macOS guest 版本的兼容性；Fusion 的个人使用授权条款以 Broadcom/VMware 说明为准）。
2. Fusion → **New** → 安装 macOS：选择 Apple 官方渠道获取的 macOS 13+ 安装镜像（可引导 ISO 或 Fusion 支持的安装器来源）；分配 4–8 vCPU、8–16 GB 内存、100–150 GB 磁盘；网络选 **NAT**（默认）或 **Bridged**。
3. 安装 guest macOS 13+，创建管理员账号，在 guest 中安装完整 Xcode（版本要求同第 2 节：macOS 13 用 Xcode 15.x；macOS 14.5+ 可用 Xcode 16.x），执行与 3.1 相同的初始化命令：

   ```bash
   sudo xcodebuild -license accept
   sudo xcodebuild -runFirstLaunch
   xcode-select -p
   xcodebuild -version
   xcodebuild -downloadPlatform iOS
   ```

4. 网络与 SSH：guest 中打开 Remote Login，`ipconfig getifaddr en0` 查看 IP；宿主机 `ssh <guest-user>@<guest-ip>`。Fusion NAT 下 guest 可访问外网，宿主机可直连 guest IP。
5. 仓库传入 guest：与 3.3 相同，优先 guest 内 `git clone`，或宿主机 `rsync`/`scp`/`git bundle`。
6. 共享文件夹（可选）：在 Fusion 菜单安装 **VMware Tools** 后，在虚拟机设置中启用 Shared Folders。macOS guest 中通常挂载在 `/Volumes/VMware Shared Folders/`（不同 Fusion 版本可能显示在 Finder 侧栏，先 `ls` 确认）。仍然建议把仓库复制到 guest 本地磁盘再构建，不直接在共享目录运行测试。
7. Intel 注意事项：
   - iOS Simulator 在 Intel guest 内以 x86_64 运行；请确保 Xcode 版本仍支持你的 Intel 宿主机/guest 系统；
   - 给 guest 分配足够内存（12–16 GB 更稳），否则 UI 测试容易超时；
   - 若 Nokia/公司网络限制虚拟化，确认宿主机 BIOS/UEFI 已开启 VT-x 且未被 Hyper-V 等占用（仅在你确实遇到启动失败时排查）。

## 5. 在 guest 内一键验证

进入 guest 中的仓库根目录：

```bash
cd ~/blog-ios
bash scripts/verify-in-vm.sh
```

可选环境变量（全部有默认值，默认路径均相对仓库根）：

| 变量 | 默认值 | 作用 |
| --- | --- | --- |
| `SIM_NAME` | 空（自动选第一个可用 iPhone） | 按模拟器名称匹配，例如 `SIM_NAME="iPhone 15"` |
| `SIM_UDID` | 空 | 直接指定模拟器 UDID（优先级最高） |
| `CONFIGURATION` | `Debug` | 构建配置 |
| `ARTIFACTS_DIR` | `artifacts/macos-vm` | 固定产物目录（日志、`.xcresult`、截图） |
| `DERIVED_DATA` | `${ARTIFACTS_DIR}/DerivedData` | DerivedData 路径，避免污染全局缓存 |

脚本执行顺序（每步失败立即停止并打印诊断）：

1. 前置检查：必须是 Darwin、有 `xcodebuild`/`xcrun`、工程与共享 Scheme 存在；
2. `xcodebuild -project BlogDesk.xcodeproj -list`：验证 Target 与 Scheme 可被 Xcode 识别；
3. 选择并启动模拟器：`xcrun simctl list devices available` → `xcrun simctl bootstatus <UDID> -b`；
4. `xcodebuild -project BlogDesk.xcodeproj -scheme BlogDesk -configuration Debug -destination 'platform=iOS Simulator,id=<UDID>' -derivedDataPath <DERIVED_DATA> build-for-testing`；
5. `test-without-building -resultBundlePath artifacts/macos-vm/results/UnitTests.xcresult -only-testing:BlogDeskTests`；
6. `test-without-building -resultBundlePath artifacts/macos-vm/results/UITests.xcresult -only-testing:BlogDeskUITests`；
7. 安装并启动构建产物，用 `xcrun simctl io <UDID> screenshot` 输出 `screenshots/simctl-launch.png`；Xcode 16+ 还会尝试 `xcrun xcresulttool export attachments` 导出 UI 测试附件截图到 `screenshots/xcresult/`；
8. 打印产物路径并以非零退出码反映失败。

产物目录（固定）：

```text
artifacts/macos-vm/
  logs/
    environment.log         # sw_vers、xcodebuild -version、simulator runtimes
    xcodebuild-list.log
    simctl-devices.txt
    simctl-boot.log
    build-for-testing.log
    unit-tests.log
    ui-tests.log
    screenshots.log
  results/
    UnitTests.xcresult
    UITests.xcresult
  screenshots/
    simctl-launch.png
    xcresult/               # Xcode 16+ 可导出 UI 测试 XCTAttachment 截图
```

查看结果：

```bash
open artifacts/macos-vm/results/UnitTests.xcresult
open artifacts/macos-vm/results/UITests.xcresult
# Xcode 16+ 也可命令行查看摘要（旧版 Xcode 请用 Xcode 打开）
xcrun xcresulttool get test-results summary --path artifacts/macos-vm/results/UITests.xcresult
```

从宿主机取回产物：

```bash
rsync -av <guest-user>@<guest-ip>:~/blog-ios/artifacts/macos-vm/ ./artifacts-from-vm/
```

### 工程配置修复说明

为让 `xcodebuild` 能真正执行单元测试与 UI 测试，本次对工程配置做了以下修复（不改业务代码）：

- 新增 `BlogDeskTests`（unit-test，host 为 `BlogDesk.app`）与 `BlogDeskUITests`（ui-testing，`TEST_TARGET_NAME = BlogDesk`）两个 target，Bundle ID 分别为 `com.example.blogdesk.tests` / `com.example.blogdesk.uitests`；
- 在 `BlogDesk.xcscheme` 的 `TestAction` 中加入两个 `TestableReference`，并在 `BuildAction` 中为测试 target 设置 `buildForTesting = YES`；
- 新增最小单元测试 `BlogDeskTests/BlogDeskTests.swift` 与 UI 启动冒烟测试 `BlogDeskUITests/BlogDeskUITests.swift`；
- App target 的占位 Bundle ID `com.example.blogdesk` 与占位 Associated Domains `webcredentials:blog.example.com` 保持不变（模拟器构建/测试不需要 Team 与真实能力；真机前按 `docs/BUILD_AND_RUN.md` 第 5 节替换）。

## 6. 静态校验（Linux 沙箱可执行）

```bash
bash -n scripts/verify-in-vm.sh
# 若本机有 shellcheck：
shellcheck scripts/verify-in-vm.sh
```

注意：`bash -n` 与 `shellcheck` 只证明脚本语法/风格问题，不证明 `xcodebuild` 参数在本机 Xcode 版本上全部可用；参数均取自 `xcodebuild`/`simctl`/`xcresulttool` 的真实命令选项，实际行为仍需在 Mac 上跑一次确认。

## 7. 常见问题

| 现象 | 原因与处理 |
| --- | --- |
| `xcodebuild: command not found` 或只有 CLT | 安装完整 Xcode，执行 `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer` 和 `sudo xcodebuild -runFirstLaunch` |
| 提示需要接受许可 / 首次启动组件缺失 | `sudo xcodebuild -license accept && sudo xcodebuild -runFirstLaunch` |
| 找不到模拟器 / `Unable to find a destination` | 在 Xcode → Settings → Platforms 安装 iOS Simulator runtime；用 `xcrun simctl list devices available` 确认设备，必要时传 `SIM_UDID` |
| 模拟器构建报签名错误 | 确认 `-destination` 是 `platform=iOS Simulator` 而不是真机；模拟器不需要 Team。不要给模拟器测试传真机 Bundle ID/描述文件 |
| UI 测试登录页断言被跳过 | 模拟器里已有上一次的登录会话（Keychain 有值）；测试会 `XCTSkip` 登录页元素断言。用全新模拟器，或关闭模拟器后 `xcrun simctl erase <UDID>`（会清空该模拟器数据）再跑 |
| `xcodebuild` 报 API 签名/并发警告或编译错误 | 本仓库在 Linux 生成，未经过 Xcode 编译；按 Xcode 报错修复（属于 Mac 侧待验证项，见 `docs/VERIFICATION.md`） |
| UI 测试超时 | 给 VM 增加内存/CPU；确认 Xcode 与模拟器 runtime 版本匹配；查看 `artifacts/macos-vm/logs/ui-tests.log` 与 `~/Library/Logs/DiagnosticReports` |
| 共享目录里构建失败 | 把仓库复制到 guest 本地磁盘（如 `~/blog-ios`）再运行脚本 |

## 8. 必须等 Mac 执行才能确认的内容

以下内容在 Linux 沙箱无法验证，**本交付不声称已通过**：

1. Xcode 能否零错误编译全部 Swift 源码（包括新增测试 target 的编译、`@testable import BlogDesk` 与 host app 链接）；
2. `xcodebuild -list` 在真实 Xcode 15/16 下是否列出 `BlogDesk` Scheme 与三个 target；
3. `build-for-testing` 在 Apple Silicon / Intel 模拟器上的实际构建结果与签名行为；
4. `BlogDeskTests` 单元测试是否全部通过（特别是 `ServerURL` DEBUG 分支与模型解码）；
5. `BlogDeskUITests` 启动、等待根界面、截图附件在模拟器中的实际表现；
6. `xcrun simctl io ... screenshot` 与 `xcrun xcresulttool export attachments` 在具体 Xcode 版本下的输出路径与行为；
7. UTM / Virtualization.framework / VMware Fusion 在具体宿主机上的安装与网络连通性；
8. 真机相关项（Keychain 设备级可访问性、通行密钥/AASA、HTTPS 证书、TOTP、签名）必须按 `docs/ACCEPTANCE_CHECKLIST.md` 在真机验证。
