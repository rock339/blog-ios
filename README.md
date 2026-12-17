# 墨台（BlogDesk）— 博客原生 iOS 管理端

面向 `https://github.com/rock339/blog`（Go + SQLite 自托管博客）的 SwiftUI 原生 iOS App，用于日常写文章、处理评论、修改设置。无第三方 UI / 网络依赖，界面为自有“纸墨”设计（系统字体 + SF Symbols + 自绘图标）。

## 包内容

```text
BlogDesk.xcodeproj/            # 可直接用 Xcode 打开的原生工程（含共享 Scheme）
BlogDesk/
  App/                         # 入口、会话状态、根视图
  Core/                        # APIClient（HTTPS 强制、Cookie/CSRF、Keychain）、通行密钥封装、格式化
  Models/                      # 与后端接口逐字段对齐的 Codable 模型
  Design/                      # 自有颜色/字体/组件
  Features/                    # 登录、文章列表与 Markdown 编辑器/预览、评论、设置、我的
  Resources/                   # Info.plist、Assets.xcassets（自绘 AppIcon + 配色）
  BlogDesk.entitlements        # Associated Domains 占位（通行密钥需要替换为你的域名）
docs/
  API_CONTRACT.md              # 登录会话 / 文章 / 设置 / 评论 接口契约（含实测示例）
  BACKEND_WEBAUTHN.md          # 通行密钥最小增量方案、接口契约与限制
  BUILD_AND_RUN.md             # macOS/Xcode 构建、模拟器与真机联调步骤
  VERIFICATION.md              # 已验证项、未验证项与原因
backend-webauthn/
  webauthn.patch               # 可选的后端 WebAuthn 最小增量补丁（基于 main@648ee28）
  README.md                    # 补丁说明与快速应用方式
```

## 重要事实（请先了解）

1. **仓库实况与任务描述存在差异**：实际拉取的 `main@648ee28` 没有 WebAuthn / 通行密钥实现，登录是“用户名 + 密码 + 可选 TOTP/恢复码 + 可选图形验证码（默认开启）”，会话为 `qv_session` HttpOnly Cookie，写操作需要 `X-CSRF-Token`；后台共 74 个需鉴权的管理接口（与描述吻合）。
2. 因此 App **默认登录路径复用现有 HTTP 接口与原登录方式**，并在登录页为通行密钥预留并实现了原生 `ASAuthorization` 流程：
   - 未打后端补丁时：自动探测接口 404 → 提示未启用，账号密码正常登录；
   - 应用 `backend-webauthn/webauthn.patch` 并通过 HTTPS 域名部署后：可在「我的」绑定通行密钥，并在登录页用 Face ID / Touch ID 登录。
3. 安全实现：
   - `qv_session` 与 CSRF Token 只保存在 Keychain（`AfterFirstUnlockThisDeviceOnly`），不写 UserDefaults；
   - URLSession 禁用系统 Cookie 存储，请求手工附带 Cookie / CSRF，且不发送 `Origin`/`Referer`；
   - 网络层强制 HTTPS（仅 DEBUG 构建允许 `http://localhost` / `127.0.0.1` 本机联调，ATS 仅开启 `NSAllowsLocalNetworking`）；
   - 无第三方 UI 组件库、无参考站点图片/字体/品牌素材。
4. **本交付在 Linux 沙箱生成，未实际运行 Xcode 编译或模拟器**；已做 tree-sitter 语法检查、plist/JSON/XML/pbxproj 校验与后端接口实测。详见 `docs/VERIFICATION.md`。

## 快速开始

- 详细步骤见 `docs/BUILD_AND_RUN.md`。
- 最小路径：解压 → 打开 `BlogDesk.xcodeproj` → 设置 Team/Bundle ID → 启动原始后端（`BLOG_ADDR=127.0.0.1:8090 BLOG_DATA_DIR=./data-ios-test go run ./cmd/blog`）→ Debug 模拟器运行 → 站点地址填 `http://127.0.0.1:8090`，后台路径 `admin` → 用 `admin / admin123` + 图形验证码登录。
- 真机与通行密钥联调：需要 HTTPS 域名、`site_url` 配置为同一域名、应用后端补丁并配置 AASA 与 Associated Domains，见 `docs/BUILD_AND_RUN.md` 第 5 节与 `docs/BACKEND_WEBAUTHN.md`。

## 拉取来源

- 实际克隆源：`https://gh-proxy.com/https://github.com/rock339/blog.git`（成功）。
- `git ls-remote https://github.com/rock339/blog.git` 也可通；`ghfast.top` 未使用（按任务说明不可解析）。
- 基线提交：`648ee28be3dedba2efafa1c1ead7683f26953dee`（`main`）。
- 全程未执行 `git commit` / `git push`。
