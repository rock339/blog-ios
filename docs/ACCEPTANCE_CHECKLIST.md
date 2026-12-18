# BlogDesk 验收清单（模拟器 / 真机）

说明：

- 「模拟器」指 macOS 虚拟机内通过 `scripts/verify-in-vm.sh` 或 Xcode 运行的 iOS Simulator；「真机」指真实 iPhone/iPad。
- 本清单是 **待执行验收项**，不代表已完成；Linux 沙箱只完成了静态检查。执行时请逐项填写结果与证据路径。
- 当前仓库 **没有实现推送通知**（无 `aps-environment` entitlement、无 APNs 注册代码），因此推送项标注为 N/A，后续若加入需在真机验证。

## A. 必须在 iOS 模拟器验证

| ID | 验收项 | 操作 / 命令 | 预期结果 | 证据 |
| --- | --- | --- | --- | --- |
| SIM-01 | 工程可被 Xcode 识别 | `xcodebuild -project BlogDesk.xcodeproj -list` | 列出 Target `BlogDesk`、`BlogDeskTests`、`BlogDeskUITests` 与 Scheme `BlogDesk`；退出码 0 | `artifacts/macos-vm/logs/xcodebuild-list.log` |
| SIM-02 | 模拟器目标可构建 | 运行 `bash scripts/verify-in-vm.sh` 的 `build-for-testing` 步骤 | 构建成功，退出码 0，生成 `BlogDesk.app` 与 `.xctestrun` | `artifacts/macos-vm/logs/build-for-testing.log` |
| SIM-03 | 单元测试通过 | 脚本内 `test-without-building -only-testing:BlogDeskTests` | `BlogDeskTests` 全部通过，无失败/崩溃；生成 `UnitTests.xcresult` | `artifacts/macos-vm/results/UnitTests.xcresult` |
| SIM-04 | `ServerURL` 安全规则 | 运行 `BlogDeskTests.testServerURL*` | 自动补 `https://`、去除 query/fragment/尾斜杠；远程 `http://` 抛 `insecureConnection`；DEBUG 下仅 `localhost`/`127.0.0.1` 允许 `http` | `UnitTests.xcresult` |
| SIM-05 | 纯逻辑与模型解码 | 运行 `BlogDeskTests` 其余用例 | `Base64URL` 往返、`parseTags` 去重、`normalizeAdminPath`、状态标签与模型蛇形字段解码均符合断言 | `UnitTests.xcresult` |
| SIM-06 | UI 启动冒烟测试 | 脚本内 `test-without-building -only-testing:BlogDeskUITests` | App 启动后进入登录页或主 Tab 界面（无崩溃/白屏），UI 测试通过；生成 `UITests.xcresult` | `artifacts/macos-vm/results/UITests.xcresult` |
| SIM-07 | 登录页关键元素（未登录状态） | 全新模拟器跑 `testLoginScreenElementsWhenLoggedOut`，或手动打开 App | 出现「墨台」「博客站点」「通行密钥」「管理员账号」「登录后台」；有截图附件 | `screenshots/xcresult/` 或 Xcode 打开 `UITests.xcresult` |
| SIM-08 | 模拟器截图产物 | 脚本截图步骤 | `screenshots/simctl-launch.png` 存在且非空；UI 测试 XCTAttachment 截图存在于 `UITests.xcresult`（Xcode 16+ 可选导出到 `screenshots/xcresult/`） | 文件列表与截图本身 |
| SIM-09 | 本机回环联调（DEBUG） | 宿主机/guest 启动后端，模拟器填写 `http://127.0.0.1:8090`、后台路径 `admin`，使用默认账号登录 | 登录页能拉取图形验证码并显示；登录成功后进入文章/评论/设置/我的；`GET /api/posts` 等请求正常 | 手动记录 + 后端日志 |
| SIM-10 | 布局与可用性 | 在浅色/深色模式、iPhone SE 尺寸与常规尺寸下走查各页面 | 文字不截断、可滚动、按钮命中区不小于 44pt、键盘不遮挡关键输入；无崩溃 | 截图/录屏 |
| SIM-11 | 登录错误路径 | 登录页留空用户名/密码点击登录；或填错密码 | 出现对应错误提示（「请填写用户名和密码」/服务端错误），不崩溃；验证码可刷新 | 手动记录 |
| SIM-12 | 通行密钥未启用态 | 未打后端补丁或非 HTTPS 地址时观察登录页 | 通行密钥卡片提示未启用/不支持原因，账号密码登录仍可用 | 截图 |
| SIM-13 | 会话 Keychain 基本读写 | 模拟器登录后杀掉 App 重开（可联网）；再退出登录 | 重开后能恢复会话；退出登录后 Keychain 条目删除并回到登录页。**仅证明基本读写，设备级安全属性以真机为准** | 手动记录 |
| SIM-14 | 基础功能回归 | 用真实后端走查文章筛选/预览/保存草稿、评论筛选/回复、设置分组渲染与保存 | 请求成功、错误提示可读、无崩溃（对应 `docs/BUILD_AND_RUN.md` 第 4 节） | 手动记录 |

## B. 必须在真机验证

| ID | 验收项 | 操作 | 预期结果 | 原因（为何模拟器不够） |
| --- | --- | --- | --- | --- |
| DEV-01 | 真机签名与安装 | 在 Xcode 设置 Team、唯一 Bundle ID（替换 `com.example.blogdesk`），连接 iPhone 运行 | 构建成功、设备信任后可启动 App；无签名/描述文件错误 | 模拟器不校验签名与描述文件 |
| DEV-02 | Keychain 会话存储与设备绑定 | 真机登录，杀掉 App 重开；重启设备后再打开；退出登录 | 会话仅保存在 Keychain，重开/重启后可恢复或按预期重新鉴权；退出后条目清除；不被 iCloud 备份迁移 | `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` 的设备级/不可迁移语义需真实设备验证；模拟器 Keychain 行为不同 |
| DEV-03 | 真机网络与 ATS | 真机填写稳定 HTTPS 域名（如 `https://blog.yourdomain.com`），使用系统信任证书 | HTTPS 请求成功；`http://` 远程地址被拒绝并提示仅允许 HTTPS；无 ATS 拦截异常 | 真机有真实网络栈与证书信任链；模拟器共享宿主网络，`127.0.0.1` 语义不同 |
| DEV-04 | 真机登录（账号密码 + 验证码 + TOTP） | 开启后台 TOTP，先用账号密码登录触发 `need_totp`，再填 6 位动态码或恢复码 | 首次提示双因子，补码后登录成功；图形验证码正常显示与刷新 | 真实键盘、输入法、TOTP 流程与设备时间 |
| DEV-05 | 通行密钥注册/登录（WebAuthn） | 部署后端补丁、配置 HTTPS `site_url`、AASA 与 Associated Domains `webcredentials:<domain>`（`BLOG_APPLE_APP_ID=TEAMID.<bundle-id>`），真机登录后添加通行密钥，再退出用通行密钥登录 | Face ID / Touch ID 验证成功；凭据出现在列表；退出后可用通行密钥登录；后端日志无 origin/rpIdHash 错误 | 需要真实认证器（Secure Enclave / Face ID / Touch ID）、Associated Domains 能力与 Apple CDN 拉取 AASA |
| DEV-06 | Associated Domains / AASA 生效 | 真机重装 App 后访问 `https://<domain>/.well-known/apple-app-site-association` 并触发通行密钥 | AASA 无重定向、`Content-Type: application/json`、包含 `webcredentials.apps`；系统能关联域名 | 模拟器不能完整验证苹果 CDN 抓取与真机域名关联 |
| DEV-07 | 推送通知（APNs） | **当前仓库未实现推送**，无相关 entitlement/代码 | N/A；若后续加入推送，必须在真机验证 APNs 注册、前台/后台/点击跳转与权限弹窗 | 模拟器没有真实 APNs token；VM 模拟器不能替代真机推送链路 |
| DEV-08 | 网络权限/系统隐私提示 | 检查 `Info.plist` 当前仅配置 Face ID 用途说明；真机首次触发 Face ID/通行密钥时确认系统弹窗 | 权限文案正常展示；无未声明权限导致的崩溃或静默失败；无本地网络/相机等未使用权限弹窗 | 系统权限弹窗与设备安全策略只在真机完整呈现 |
| DEV-09 | 真机 HTTPS 隧道/证书异常路径 | 使用自签或错误域名证书访问；切换飞行模式/断网再恢复 | 给出可读错误提示，不崩溃；恢复网络后可重试成功 | 真机网络切换、ATS 证书校验与代理环境更真实 |
| DEV-10 | 真机性能与生命周期 | 真机冷启动、切后台恢复、旋转/分屏（iPad）、低电量/内存压力 | 启动与页面切换流畅；会话与表单状态符合预期；无异常退出 | 真机内存/温度/多任务行为与模拟器差异大 |
| DEV-11 | 真机 Release 构建与归档 | 用真机 Team 配置 Release，`xcodebuild archive` 或在 Xcode 归档 | Release 构建成功；确认 Release 下强制 HTTPS（本机 `http://` 不再放行） | Release 签名、归档与 Release 条件编译只能在 Mac 侧完成 |

## C. 当前不适用 / 需后续确认

| ID | 项目 | 说明 |
| --- | --- | --- |
| N/A-01 | 推送通知 | 仓库尚无推送实现与 entitlement，本清单不虚构推送验收结果 |
| N/A-02 | 多主题 / 插件系统 | 产品决策明确不实现，无验收项 |
| N/A-03 | 密码重置流程 | 产品决策明确不做，无验收项 |

## D. 执行记录（由 Mac 执行者填写）

| 日期 | 环境（Apple Silicon + UTM / Intel + Fusion） | 执行人 | SIM 结论 | DEV 结论 | 产物位置 |
| --- | --- | --- | --- | --- | --- |
|  |  |  |  |  |  |
