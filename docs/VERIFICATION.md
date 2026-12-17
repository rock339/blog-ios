# 验证记录与未验证项（诚实清单）

环境：Linux 沙箱（无 Xcode / iOS SDK / Swift 编译器；无模拟器、无真机、无认证器）。
所有验证均在本沙箱真实执行，未伪造 Xcode 编译或运行结果。

## 1. 已验证（可在本沙箱复现）

### 1.1 仓库与后端契约

- 使用镜像 `https://gh-proxy.com/https://github.com/rock339/blog.git` 克隆成功；`git ls-remote` 直连 GitHub 也能读取引用。实际用于代码分析的是镜像克隆的 `main@648ee28`。
- 核对 `internal/web/server.go` 路由：注册在 `/{admin_path}` 下的路由 80 条，其中 API 78 条、包 `requireAuth` 的 74 条；公开会话接口 4 条；额外检查远端分支 `trae/agent-aiMwKG`（`5024b2b`）也无 WebAuthn。
- 用 Go 1.26 编译原始后端（`go build -o blog-server ./cmd/blog`）并启动 `127.0.0.1:18090`：
  - 图形验证码获取、从 SQLite 验证码哈希反解算术答案、带验证码登录、取得 `Set-Cookie: qv_session` 与 `csrf`；
  - `GET /session` 未登录与已登录两种响应；
  - 文章列表/详情/新建草稿/更新发布/预览/批量转草稿；
  - 分类列表；设置 GET（137 键）与 schema（7 组 87 字段）；设置 PUT 单键；
  - 评论列表（真实 JSON 字段逐一核对）、单条审核、标记、回复、删除；
  - 缺 CSRF Header 与不匹配 Origin 分别 403；
  - 登出后旧 Cookie 请求返回 401。
- 结论：`docs/API_CONTRACT.md` 中的请求/响应结构、错误码、字段名均来自代码阅读 + 真实服务实测。

### 1.2 后端 WebAuthn 增量补丁

- 在工作副本应用补丁后：`go build ./...`、`go vet ./internal/store ./internal/web`、`go test ./internal/store ./internal/web` 通过。
- 将 `backend-webauthn/webauthn.patch` 应用到干净的 `main@648ee28` 新副本：`git apply --check` 与 `git apply` 成功，重新 `go build` 通过。
- 启动带补丁的服务（`127.0.0.1:18091`，`site_url=https://blog.example.com`，`BLOG_APPLE_APP_ID=TEAM123456.com.example.blogdesk`）实测：
  - AASA 返回 `{"webcredentials":{"apps":["TEAM123456.com.example.blogdesk"]}}`，`Content-Type: application/json`；
  - `GET /api/webauthn/status`：http 站点地址时 `supported:false` + 原因；改为 https 后 `supported:true, rp_id:"blog.example.com"`；
  - `POST /api/webauthn/register/options`（带 Cookie+CSRF）返回完整 options（rp/user/challenge/pubKeyCredParams/authenticatorSelection）；
  - `POST /api/webauthn/register/verify` 伪造凭据返回 400 `通行密钥校验失败`（流程被消费、服务不崩溃）；
  - 无凭据时 `POST /api/webauthn/login/options` 返回 400 `尚未绑定通行密钥，请先登录后添加`；
  - 插入占位凭据记录后 `login/options` 返回 `flow_id` + `publicKey{rpId, allowCredentials, userVerification, timeout}`；
  - `GET /credentials` 列表、`DELETE /credentials/{id}` 删除均正常返回。

### 1.3 iOS 工程静态检查

- **Swift 语法解析**：用 `tree_sitter` + `tree_sitter_swift` 解析全部 21 个 Swift 源文件，0 个语法错误节点。
- **plist 校验**：用 Python `plistlib` 读取 `Info.plist`、`BlogDesk.entitlements` 成功，键值结构合法。
- **XML 校验**：`contents.xcworkspacedata`、`BlogDesk.xcscheme` 通过 `xml.etree.ElementTree` 解析。
- **资源校验**：`Assets.xcassets` 各 `Contents.json` 通过 JSON 解析；`AppIcon-1024.png` 存在且为 1024×1024；AccentColor 与 LaunchBackground 颜色集已定义。
- **Xcode 工程校验**：用 Python `pbxproj` 库加载 `BlogDesk.xcodeproj/project.pbxproj` 成功，识别出 target `BlogDesk`（165 个对象）；21 个 Swift 文件均在 Sources 构建阶段且文件存在；Info.plist / entitlements / Assets 路径均存在；共享 Scheme 的 BlueprintIdentifier 与 target 一致。
- **额外检查**：无第三方依赖声明；仅 import 系统框架（SwiftUI / Foundation / UIKit / Security / AuthenticationServices / WebKit）；会话令牌只写入 Keychain；网络层 HTTPS 校验逻辑与 ATS 配置一致；未使用参考站点图片/字体/品牌素材（图标由脚本自绘，界面使用系统字体与 SF Symbols）。

## 2. 未验证项（本沙箱无法执行，原因与替代命令）

| 未验证项 | 原因 | 在 macOS 上如何验证 |
| --- | --- | --- |
| Xcode 编译与类型检查（`xcodebuild build`） | Linux 无 Xcode、无 iOS SDK、无 SwiftUI/UIKit/AuthenticationServices 框架，无法编译 SwiftUI；tree-sitter 只验证语法，不验证类型与 API 签名 | `xcodebuild -project BlogDesk.xcodeproj -scheme BlogDesk -destination 'platform=iOS Simulator,name=iPhone 15' -configuration Debug build CODE_SIGNING_ALLOWED=NO`，在 Xcode 中修复可能出现的 API 签名/并发警告 |
| 模拟器运行与界面/交互验证 | 无 iOS 模拟器；无法渲染 SwiftUI、无法验证布局、深色模式、动态字体、键盘、下拉刷新、44pt 命中区等实际表现 | Xcode Run 到模拟器，按 `BUILD_AND_RUN.md` 第 4 节逐页走查；建议 iPhone SE 尺寸与深色模式各看一遍 |
| Keychain 读写与会话恢复运行时行为 | 依赖 iOS Security 框架运行时 | 模拟器/真机登录后杀掉 App 重开，确认自动恢复；退出登录后确认 Keychain 条目删除 |
| `URLSession` 手工 Cookie 提取（`Set-Cookie` / `HTTPCookie` 解析） | Linux 无 Darwin Foundation 实现 | 模拟器连接后端登录，确认后续 `GET /api/posts` 成功；若失败可看响应头抓包 |
| 图形验证码图片显示与刷新 | 未在 iOS 渲染 | 模拟器登录页确认 PNG 正常显示、点击刷新换图 |
| TOTP / 恢复码登录分支 | 未在 iOS 运行时触发 | 网页开启 TOTP 后在 App 登录，先留空动态码确认出现 `need_totp` 提示，再填 6 位码/恢复码登录成功 |
| 真机签名、安装、ATS 实际行为 | 无 Apple 账号/Xcode/真机 | 按 `BUILD_AND_RUN.md` 第 5 节配置 Team、Bundle ID、HTTPS 域名后真机运行 |
| 原生通行密钥注册/登录全流程（ASAuthorization + 后端 go-webauthn 校验） | 无认证器、无 Associated Domains 校验环境、无 Apple CDN 抓取 AASA 环境；仅验证了后端 options 返回、伪造凭据拒绝与 AASA 输出 | 按 `BUILD_AND_RUN.md` 第 5.3 节在真机 + 真实 HTTPS 域名 + 补丁后端上完成；若校验失败看后端日志 `webauthn finish ...` 的 go-webauthn 详细错误 |
| 苹果 `apple-app-site-association` 拉取与缓存 | 需真实公网域名与苹果 CDN | 部署后访问 `https://<domain>/.well-known/apple-app-site-association` 并用苹果 CDN 验证工具/真机重装触发 |
| `swift-format` / `swiftlint` 检查 | 沙箱无 Swift 工具链，无法安装 `swift-format`（其二进制依赖 Swift 工具链） | macOS 安装 Xcode 后执行 `xcrun swift-format lint --recursive BlogDesk`；本交付已用 tree-sitter 解析 + 人工复核替代 |
| Release 构建 / 归档 / App Store 校验 | 无 Xcode / 证书 | Xcode Archive 或 `xcodebuild archive`；注意 Release 下强制 HTTPS 与占位 Associated Domains 需替换 |

## 3. 环境限制说明

- 沙箱内 `which swift swift-format xcodebuild plutil` 均为空，只有 `git`、`go`、Python、Node 等。
- 后端 Go 工具链由 Go 1.25.1 自动下载切换到 `go1.26.0` 后完成编译；依赖通过 `GOPROXY=https://goproxy.cn,direct` 拉取。
- 所有对仓库的修改都在独立目录 `/workspace/blog-ios/` 内完成；未修改其他会话工作区，未做任何 `git commit` 或 `git push`。主仓库克隆保持原样（`repo/`），WebAuthn 改动只在副本 `backend-webauthn-work/` 与 `backend-webauthn/webauthn.patch` 中。
