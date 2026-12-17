# 构建、运行与真机联调步骤（macOS / Xcode）

工程：`BlogDesk.xcodeproj`，SwiftUI 原生 App，无第三方依赖；最低部署目标 iOS 17.0，支持 iPhone 与 iPad。
Bundle ID 占位：`com.example.blogdesk`；显示名“墨台”。

> 本交付在 Linux 沙箱生成，未在 Xcode 中实际编译/运行（原因见 `VERIFICATION.md`）。以下命令与步骤供 macOS 侧执行。

## 1. 环境要求

- macOS 14 或更新版本，Xcode 15.x / 16.x（含 iOS 17+ SDK）。
- 一台可选真机（iPhone，iOS 17+）与 Apple ID / 开发者 Team（真机签名需要；模拟器通常不需要 Team，但通行密钥与 Associated Domains 建议使用真机验证）。
- 运行博客后端：Go 1.26+（仓库 `go.mod` 要求）；可本机运行或部署在 HTTPS 域名后。

## 2. 打开与首次配置

1. 解压 `BlogDesk-iOS.zip`。
2. 双击 `BlogDesk.xcodeproj`，选择 Scheme `BlogDesk` 与模拟器/真机。
3. **Signing & Capabilities → Team**：选择你的 Team；若真机运行，将 Bundle Identifier 改为你的唯一 ID（同步修改 `BlogDesk.entitlements` 与后续 AASA 中的 Bundle ID）。
4. **Associated Domains（通行密钥需要）**：
   - 当前 `BlogDesk/BlogDesk.entitlements` 是占位值 `webcredentials:blog.example.com`。
   - 若只验证账号密码登录：可暂不启用通行密钥，保留占位域名不影响模拟器构建；若真机签名提示 entitlement 不可用，请在 Xcode 中给 target 添加 Associated Domains 能力（或在 entitlements 中删除该项）。
   - 若要验证通行密钥：在 Xcode target 的 Signing & Capabilities 中添加 **Associated Domains**，把域名改成你的博客 HTTPS 域名，例如 `webcredentials:blog.yourdomain.com`；并在苹果开发者后台为该 App ID 启用 Associated Domains。
5. 检查 `Info.plist`：
   - `NSAppTransportSecurity.NSAllowsArbitraryLoads = false`，仅 `NSAllowsLocalNetworking = true`；
   - 代码层 `ServerURL.normalize` 强制 `https`，只有 **DEBUG 构建**允许 `http://localhost` / `http://127.0.0.1` / `http://[::1]` 本机联调；Release 构建一律拒绝非 HTTPS。
6. 无需额外 `Info.plist` 权限；会话令牌全部存 Keychain（`kSecClassGenericPassword`，`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`），不写 UserDefaults。

## 3. 启动博客后端（原始 main）

```bash
# 使用镜像拉取（示例）
git clone https://gh-proxy.com/https://github.com/rock339/blog.git blog
cd blog
go mod download
# 独立数据目录，避免污染现有数据
BLOG_ADDR=127.0.0.1:8090 BLOG_DATA_DIR=./data-ios-test go run ./cmd/blog
```

首次启动日志会打印默认管理员 `admin / admin123`，并生成示例分类与欢迎文章。

- 默认图形验证码开启（`login_captcha=1`），登录页需要按图填写算术答案。
- 建议联调时先在网页后台 `http://127.0.0.1:8090/admin/` 登录，按需在「设置」里检查：
  - `site_url`（若要让通行密钥生效，必须改成真实 HTTPS 域名）；
  - `admin_path`（默认 `admin`，修改后重启；App 登录页“高级设置”中可同步修改后台路径）；
  - 可选开启 TOTP 双因子，验证 App 的 `need_totp` 分支（可用任意 TOTP App 扫码/密钥录入）。

## 4. 在 iOS 模拟器运行

1. Xcode 选择例如 `iPhone 15` 模拟器，点击 Run。
2. 启动后进入“墨台”登录页：
   - 站点地址填 `http://127.0.0.1:8090`（仅 DEBUG 构建允许；模拟器与 Mac 共享回环网络）；
   - 后台路径保持 `admin`（如改过则填对应值）；
   - 点击站点地址输入框回车或刷新按钮，会拉取图形验证码并探测通行密钥能力；
   - 未打后端补丁时“通行密钥”卡片会提示当前后端未提供通行密钥接口，这是预期行为；
   - 输入 `admin` / `admin123` + 验证码答案 → 登录。
3. 预期功能：
   - **文章**：列表筛选/搜索/下拉刷新/分页；右上角新建；编辑标题、Markdown 正文、状态（草稿/已发布/隐藏）、分类、标签、摘要、封面、精选、允许评论；预览；存草稿/保存/发布；菜单改状态、移入回收站。
   - **评论**：筛选/搜索/分页；点开详情进行通过/待审核/拒绝、精选/私密开关、站长回复、删除。
   - **设置**：按 7 个分组动态渲染 87 个字段（文本/文本域/数字/开关/下拉/JSON/密码），只提交被修改的键，保存后重新拉取。
   - **我的**：站点/账号/版本、仪表盘统计、会话刷新、退出登录；通行密钥管理（后端支持时可用）。

命令行构建模拟器（可选）：

```bash
xcodebuild -project BlogDesk.xcodeproj -scheme BlogDesk \
  -destination 'platform=iOS Simulator,name=iPhone 15' \
  -configuration Debug build CODE_SIGNING_ALLOWED=NO
```

## 5. 真机联调

### 5.1 网络

App 强制 HTTPS（Release 全部 HTTPS；DEBUG 只额外允许本机回环）。真机上 `127.0.0.1` 指手机自身，不能用它访问 Mac 上的后端。请选一种：

**方案 A（推荐）：HTTPS 域名反向代理**

- 把博客部署到一台有公网 HTTPS 的服务器（或本机通过 Caddy/Nginx 反代 + 你自己的域名），保证 `https://your.domain/{admin_path}/api/...` 可达。
- 在博客后台「设置 → 站点信息 → 站点地址」填 `https://your.domain`。
- App 站点地址填 `https://your.domain`，后台路径按实际填写。
- 证书必须是系统信任的证书（Let's Encrypt 等）；自签证书需在真机安装并信任描述文件（不推荐）。

**方案 B：临时 HTTPS 隧道**

- 用 Cloudflare Tunnel / ngrok 等把本机 `127.0.0.1:8090` 暴露为 HTTPS（例如 `https://xxx.trycloudflare.com`）。
- 在后台设置中把 `site_url` 改为该隧道地址，App 填同一地址即可联调文章/评论/设置/密码登录。
- 注意：隧道域名与你的 App Associated Domains 不匹配，**通行密钥需使用方案 A 的稳定自有域名**。

### 5.2 安装到真机

1. Xcode 选择你的 iPhone（需在 iPhone 设置 → 隐私与安全性 → 开发者模式 中开启，并信任开发者证书）。
2. Signing 选择 Team 与唯一 Bundle ID。
3. Run；首次启动信任描述文件（设置 → 通用 → VPN 与设备管理）。
4. 如遇“无法验证应用”，检查证书/描述文件是否包含对应设备。

### 5.3 真机验证通行密钥（需后端补丁）

前提：
1. 后端已应用 `backend-webauthn/webauthn.patch` 并重启；
2. 后端 `site_url` 为稳定 HTTPS 域名（如 `https://blog.yourdomain.com`），`BLOG_APPLE_APP_ID` 设置为 `TEAMID.com.yourcompany.blogdesk`（多个用逗号分隔）；
3. `https://blog.yourdomain.com/.well-known/apple-app-site-association` 可直接访问（无重定向、`Content-Type: application/json`），内容包含 `webcredentials.apps`；
4. App target 已添加 Associated Domains：`webcredentials:blog.yourdomain.com`，entitlement 与开发者后台一致；Bundle ID/Team ID 与 `BLOG_APPLE_APP_ID` 一致；
5. 真机已登录 iCloud（通行密钥默认同步到 iCloud 钥匙串）。

步骤：
1. App 用账号密码 + TOTP/验证码登录到同一 HTTPS 域名；
2. 进入“我的 → 登录与安全”，应显示“已绑定通行密钥”（0 个）与“添加通行密钥”；
3. 输入名称（如“我的 iPhone”）→ 创建通行密钥 → Face ID / Touch ID 验证 → 成功后返回列表出现该凭据；
4. 退出登录回到登录页 → 点击“使用通行密钥登录” → Face ID / Touch ID → 直接进入主界面；
5. 在网页后台“设置”或数据库确认写操作仍带 `X-CSRF-Token` 正常工作（例如保存一篇文章、审核一条评论）。

若失败：
- 系统提示 `AuthorizationError` / “无法使用通行密钥”：先用 Safari 访问 `https://<domain>/.well-known/apple-app-site-association` 检查是否可达与内容正确；再检查 Associated Domains 与 Team/Bundle ID；卸载重装 App 以触发关联域名重新拉取。
- App 显示“服务器返回的通行密钥参数不完整”或 400/401：检查后端 `site_url` 是否与 App 填写的域名一致、后端日志中 `webauthn ...` 行的 go-webauthn 具体错误（常见为 origin 或 rpIdHash 不匹配）。

### 5.4 真机验证密码 + TOTP / 验证码

- 即使后端未打通行密钥补丁，上述网络、签名、安装步骤同样适用；App 会自动禁用通行密钥入口并引导使用账号密码。
- 开启 TOTP 后，登录先只填账号密码 → 服务端返回 401 `need_totp` → App 提示并保留输入，填写 6 位动态码或 `XXXX-XXXX` 恢复码后重新提交即可（App 也始终展示可选的动态码输入框）。

## 6. 常见问题排查

| 现象 | 排查 |
| --- | --- |
| 登录提示“出于安全考虑，仅允许 HTTPS…” | Release 构建填了 HTTP；改用 HTTPS 域名；模拟器调试请用 Debug 构建 + `http://127.0.0.1:8090` |
| 提示“服务器不支持此接口，请检查后台路径或后端版本”（404） | 检查登录页高级设置里的后台路径是否与后台 `admin_path` 一致；通行密钥接口需后端补丁 |
| 登录提示“验证码不正确或已过期” | 刷新验证码重新填写；若后台关闭了 `login_captcha` 可留空答案直接登录 |
| 401 / 自动回到登录页 | 会话过期（默认 7 天）、在网页改了密码或关闭了 TOTP 会吊销全部会话；重新登录 |
| 403 CSRF 校验失败 / 来源校验失败 | 确认 App 走自己的加密网络层（手工 Cookie + `X-CSRF-Token`，不设 Origin）；检查是否有代理注入了 Origin |
| 设置保存后部分字段回退 | 后端 `theme_preset` 会展开覆盖外观字段，保存后 App 已重新拉取；重新查看即可 |
| 真机通行密钥报错 | 见 5.3；AASA 必须苹果服务器可直连，不可 302 或需要登录 |
