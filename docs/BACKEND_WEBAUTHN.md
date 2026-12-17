# 通行密钥（WebAuthn）后端最小增量方案

> 结论先行：仓库 `main@648ee28` 没有 WebAuthn 实现，现有登录是“用户名密码 + TOTP/恢复码 + 图形验证码 + qv_session Cookie + CSRF”。  
> App 已完整实现原生 `ASAuthorization` 通行密钥流程，但要在真实后端跑通，必须增加少量后端接口。本补丁即该**最小增量**：不改现有登录、文章、设置、评论模块的任何逻辑，只新增通行密钥所需的路由、存储与 AASA 输出。

## 1. 为什么需要增量（而不是直接复用现有登录）

- 现有登录没有 WebAuthn 注册/挑战/校验接口，`/api/login` 只接受 `username/password/code/captcha_*`。
- 原生 `ASAuthorizationPlatformPublicKeyCredentialProvider` 需要服务端提供标准 WebAuthn `PublicKeyCredentialCreationOptions` / `PublicKeyCredentialRequestOptions`，并在服务端校验 `clientDataJSON`、`authenticatorData`、attestation/assertion 签名与 challenge。
- 校验通过后可以**完全复用**现有的会话签发与 Cookie / CSRF / 审计 / 限流机制，因此不需要改会话模型，也不需要改 App 的后续请求方式（仍走 `qv_session` + `X-CSRF-Token`）。

## 2. 后端改动清单（独立、局限在鉴权与路由）

补丁文件：`backend-webauthn/webauthn.patch`（基于 `main@648ee28`，已实测 `git apply --check` 通过）。

| 文件 | 改动 | 所属模块 |
| --- | --- | --- |
| `go.mod` / `go.sum` | 新增 `github.com/go-webauthn/webauthn v0.18.2` 及其传递依赖；`go mod tidy` 同时升级 `golang.org/x/crypto`→v0.57.0、`golang.org/x/net`→v0.58.0，并清理仓库里未被引用的旧依赖条目（gopsutil 等） | 依赖 |
| `internal/store/schema.sql` | 新增 `webauthn_credentials` 表与 `idx_webauthn_credentials_user` 索引（`CREATE TABLE IF NOT EXISTS`，已有库启动自动迁移） | store（仅新增表） |
| `internal/store/webauthn.go` | 新增：凭据增删查、更新签名计数/最近使用时间 | store（新文件） |
| `internal/web/auth_webauthn.go` | 新增：WebAuthn 配置、内存一次性挑战流（5 分钟 TTL）、`webauthn.User` 适配、7 个 `/api/webauthn/*` 处理器、AASA 处理器 | web（新文件） |
| `internal/web/server.go` | 仅追加 7 条后台子路由与 1 条 `/.well-known/apple-app-site-association` 路由 | 路由注册 |

**未改动**：`auth_admin.go`（现有密码/TOTP 登录、logout、session）、`helpers.go`（Cookie/CSRF/requireAuth）、`admin_posts.go`、`admin_content.go`、`admin_ops.go`、`setting`、`store/auth.go`、`store/content.go`、`store/comments.go`。

新增路由（均挂在可配置的 `/{admin_path}` 下，除 AASA）：

| 方法 | 路径 | 鉴权 | 说明 |
| --- | --- | --- | --- |
| GET | `/api/webauthn/status` | 公开 | 查询能力与 RP ID |
| POST | `/api/webauthn/login/options` | 公开（同源 + 30 次/分钟限流） | 生成登录挑战与 allowCredentials |
| POST | `/api/webauthn/login/verify` | 公开（同源 + 限流 + 失败锁定） | 校验断言，签发与原登录相同的会话与 Cookie |
| POST | `/api/webauthn/register/options` | `requireAuth`（含 CSRF） | 生成绑定挑战与 excludeCredentials |
| POST | `/api/webauthn/register/verify` | `requireAuth`（含 CSRF） | 校验注册凭据并保存 |
| GET | `/api/webauthn/credentials` | `requireAuth` | 列出已绑定凭据（不返回公钥） |
| DELETE | `/api/webauthn/credentials/{id}` | `requireAuth` | 删除凭据（`id` 为 base64url） |
| GET | `/.well-known/apple-app-site-association` | 公开 | 输出 `webcredentials` 关联文件（环境变量配置） |

## 3. 接口契约

通用约定同 `API_CONTRACT.md`：成功返回 JSON 对象；失败 `{"ok":false,"error":"..."}`；登录后的写请求带 Cookie `qv_session` 与 `X-CSRF-Token`。  

配置来源：
- **RP ID** = 设置项 `site_url` 的主机名（小写、去掉端口）。
- **允许的 Origin** = `https://<site_url host>`，若带非默认端口或与 RP ID 不同，额外允许 `https://<rpID>`（iOS 原生通行密钥的 `clientDataJSON.origin` 为 `https://<rpId>`）。
- 若 `site_url` 不是 `https://` 域名，所有通行密钥接口返回 400 并提示：`请先将站点地址设置为 HTTPS 域名（设置 → 站点信息 → 站点地址）`。

### 3.1 能力探测

`GET /{admin_path}/api/webauthn/status`

```json
{"supported": true, "rp_id": "blog.example.com"}
```

未配置 HTTPS 站点地址时：

```json
{"supported": false, "reason": "请先将站点地址设置为 HTTPS 域名（设置 → 站点信息 → 站点地址）"}
```

> 未打补丁的旧后端此路径返回 404；App 会将其视为“未启用通行密钥”，不影响账号密码登录。

### 3.2 开始绑定（需已登录 + CSRF）

`POST /{admin_path}/api/webauthn/register/options`，请求体 `{}`。

实测响应：

```json
{
  "flow_id": "2e3111ab72d1295302794da8c478a332e3e73c78f5cccaca",
  "publicKey": {
    "rp": {"name": "Quvyn", "id": "blog.example.com"},
    "user": {"name": "admin", "displayName": "admin", "id": "YmxvZy11c2VyLTE"},
    "challenge": "CN6rFVP3kVYmymZS6Z1Je9v4nRFYcJWDUjxc0YDVCkk",
    "pubKeyCredParams": [{"type": "public-key", "alg": -7}, "...（算法列表）"],
    "timeout": 300000,
    "authenticatorSelection": {"residentKey": "preferred", "userVerification": "preferred"},
    "excludeCredentials": [{"type": "public-key", "id": "<已有凭据 base64url>"}]
  }
}
```

- `challenge`、`user.id`、`excludeCredentials[].id` 均为 base64url（无填充）。
- `authenticatorSelection` 使用 `residentKey=preferred`、`userVerification=preferred`，兼容平台通行密钥（Face ID / Touch ID）与安全密钥。
- 挑战与校验会话只存服务端内存，**5 分钟过期、一次性消费**（`takeWAFlow` 取出即删除）；进程重启或多实例部署会使未完成挑战失效（文档见第 7 节）。
- 若已绑定过同一认证器，`excludeCredentials` 会阻止重复创建。

### 3.3 完成绑定（需已登录 + CSRF）

`POST /{admin_path}/api/webauthn/register/verify`

请求体为标准 WebAuthn 凭据外包一层 `flow_id` 与 `name`：

```json
{
  "flow_id": "2e3111ab72d1295302794da8c478a332e3e73c78f5cccaca",
  "name": "我的 iPhone",
  "credential": {
    "id": "<base64url credentialID>",
    "rawId": "<base64url credentialID>",
    "type": "public-key",
    "response": {
      "clientDataJSON": "<base64url>",
      "attestationObject": "<base64url>"
    }
  }
}
```

成功响应：

```json
{"id": "<base64url>", "name": "我的 iPhone", "message": "通行密钥已添加"}
```

失败：
- 400 `{"ok":false,"error":"注册会话已过期，请重试"}`（flow 不存在/过期/类型或用户不匹配）；
- 400 `{"ok":false,"error":"通行密钥校验失败"}`（go-webauthn 校验或解析失败，详细原因写服务端日志）；
- 400 `{"ok":false,"error":"请先将站点地址设置为 HTTPS 域名..."}`；
- 403 CSRF / 来源校验失败；401 未登录。

成功后：
- 凭据以 go-webauthn `Credential` JSON 存入 `webauthn_credentials.credential`（主键为 base64url 凭据 ID），同时保存显示名、创建时间、最近使用时间；
- 写审计：`webauthn_register`。

### 3.4 开始登录（公开）

`POST /{admin_path}/api/webauthn/login/options`，请求体 `{}`。

成功响应（实测，含一条占位凭据时）：

```json
{
  "flow_id": "ef03e896a9b412aacaf67a9450caf3dc4313bcd67fa0d847",
  "publicKey": {
    "challenge": "oCJerxUAqeuMW_KsqmcZsW25C6suOsd1oMQtgctXubM",
    "timeout": 300000,
    "rpId": "blog.example.com",
    "allowCredentials": [{"type": "public-key", "id": "ZmFrZS1jcmVkLWlk"}],
    "userVerification": "preferred"
  }
}
```

- 无已绑定凭据时：400 `{"ok":false,"error":"尚未绑定通行密钥，请先登录后添加"}`。
- 限流 30 次/分钟/IP（`RateAllow("wa_login", ...)`），超限 429 `请求太频繁`。

### 3.5 完成登录（公开）

`POST /{admin_path}/api/webauthn/login/verify`

请求体：

```json
{
  "flow_id": "ef03e896a9b412aacaf67a9450caf3dc4313bcd67fa0d847",
  "credential": {
    "id": "<base64url credentialID>",
    "rawId": "<base64url credentialID>",
    "type": "public-key",
    "response": {
      "clientDataJSON": "<base64url>",
      "authenticatorData": "<base64url>",
      "signature": "<base64url>"
    }
  }
}
```

成功响应（`Set-Cookie: qv_session=...` 头与密码登录一致）：

```json
{"csrf": "f5781cd835254143ec547dc0dfb51b98", "username": "admin"}
```

- 后续请求与密码登录完全相同：Cookie `qv_session` + 写操作 `X-CSRF-Token`。
- 失败：
  - 流程过期/不存在：400 `{"ok":false,"error":"登录会话已过期，请重试"}`；
  - 校验失败：401 `{"ok":false,"error":"通行密钥校验失败"}`，同时累计该 IP 的登录失败次数（达到 `login_max_fails` 锁定 `login_lock_minutes` 分钟，返回 429 与倒计时），写审计 `webauthn_login_fail` 并触发 `Bark.NotifyEvent("login_fail", ...)`；
  - 锁定中：429 `尝试次数过多，请 N 秒后再试`；
  - 来源校验失败 403；限流 429。
- 成功后更新该凭据的签名计数与 `last_used_at`，重置该 IP 失败计数，写审计 `login_webauthn`，并触发 Bark `login` 通知。

### 3.6 凭据列表 / 删除（需已登录 + CSRF）

`GET /{admin_path}/api/webauthn/credentials`

```json
{"items": [{"id": "ZmFrZS1jcmVkLWlk", "name": "我的 iPhone", "created_at": "2026-12-18 07:00:00", "last_used_at": ""}]}
```

`DELETE /{admin_path}/api/webauthn/credentials/{id}` → `{"ok":true}`；不存在 404 `通行密钥不存在`；写审计 `webauthn_delete`。  
删除只移除该通行密钥，不影响原有密码/TOTP 登录，也不会删除其他通行密钥。

### 3.7 iOS 关联域名文件（AASA）

`GET /.well-known/apple-app-site-association`

通过环境变量 `BLOG_APPLE_APP_ID` 配置，格式 `TEAMID.bundle.id`，多个用英文逗号分隔；未配置时返回 404。

示例：`BLOG_APPLE_APP_ID=TEAM123456.com.example.blogdesk`

实测响应（`Content-Type: application/json`）：

```json
{"webcredentials": {"apps": ["TEAM123456.com.example.blogdesk"]}}
```

要求：
- 该路径必须通过 `https://<rpID>/.well-known/apple-app-site-association` 直接可访问（无重定向、无认证、无 HTML 包装）。
- App 的 Associated Domains 能力中需有 `webcredentials:<rpID>`，且 entitlement 与苹果开发者后台一致。
- 苹果 CDN 会缓存该文件，修改后需等待或开发阶段关闭 Associated Domains 缓存（真机可卸载重装 / 重启设备或使用开发模式）。

## 4. App 侧对应的原生实现

- `BlogDesk/Core/PasskeyCoordinator.swift`：封装 `ASAuthorizationController`；使用 `ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier:)`：
  - 注册：`createCredentialRegistrationRequest(challenge:name:userID:)`，读取 `credentialID` / `rawClientDataJSON` / `rawAttestationObject`；
  - 登录：`createCredentialAssertionRequest(challenge:)`，按 `allowCredentials` 设置 `allowedCredentials`，读取 `credentialID` / `rawClientDataJSON` / `rawAuthenticatorData` / `signature`；
  - 全部二进制转为 base64url（无填充）填入 `credential` 对象；`rawId` 与 `id` 相同。
- 登录页：先探测 `/webauthn/status`；支持时显示“使用通行密钥登录”；`/webauthn/login/options` 取 `rpId`、`challenge`、`allowCredentials`，完成后提交 `/webauthn/login/verify`，拿到 `csrf` 与 `Set-Cookie` 后与密码登录一样写入 Keychain 并进入主界面。
- “我的”页：显示已绑定凭据、添加（先输入名称）与删除；绑定必须先由现有密码 + TOTP/验证码登录获得会话（首绑引导），符合“不做密码重置流程”的约束——通行密钥丢失时仍可用原有账号密码/TOTP 恢复访问并重新绑定。
- 若需要“仅允许通行密钥、禁用密码登录”，属于额外产品变更（需同时定义无通行密钥时的兜底/恢复策略），本补丁不包含。当前设计是把通行密钥作为默认首选登录，密码+TOTP 保留为应急通道。

## 5. 应用补丁与运行

在博客后端仓库根目录（干净 `main@648ee28`）执行：

```bash
git apply --check /path/to/backend-webauthn/webauthn.patch
git apply /path/to/backend-webauthn/webauthn.patch
go mod download
go build ./...
```

启动：

```bash
BLOG_ADDR=:8090 BLOG_DATA_DIR=/var/lib/blog \
BLOG_APPLE_APP_ID=TEAM123456.com.example.blogdesk \
./blog
```

注意：
1. 启动后登录网页后台，把「设置 → 站点信息 → 站点地址」改成一个真实的 HTTPS 域名（例如 `https://blog.example.com`），`admin_path` 如需修改也要重启生效；否则通行密钥接口会返回 “需要 HTTPS 站点地址”。
2. 本文验证时使用 `site_url=https://blog.example.com` 和临时数据目录；实际部署时 RP ID = 你的域名，App 登录页输入的站点地址必须是同一域名（`https://blog.example.com`），否则浏览器/系统不会提供同一通行密钥。
3. 回滚：`git apply -R backend-webauthn/webauthn.patch`；已创建的表与数据不会自动删除（可手动 `DROP TABLE webauthn_credentials`），不影响现有数据。

## 6. 本补丁已做的验证（在 Linux 沙箱）

- `go build ./...`、`go vet ./internal/store ./internal/web`、`go test ./internal/store ./internal/web`（仓库基线无测试文件）全部通过；对干净基线应用补丁后再次从零 `go build` 通过。
- 启动带补丁的服务并实测：
  - `GET /.well-known/apple-app-site-association` 返回上述 JSON；
  - `GET /admin/api/webauthn/status` 在 `site_url=http://localhost:8090` 时返回 `supported:false`+原因；通过 `PUT /api/settings` 将 `site_url` 改为 `https://blog.example.com` 后返回 `supported:true, rp_id:"blog.example.com"`；
  - `POST /admin/api/webauthn/register/options` 返回完整 `publicKey`（含 rp/user/challenge/authenticatorSelection）；
  - `POST /admin/api/webauthn/register/verify` 传入伪造凭据返回 400 `通行密钥校验失败`（流程消费并报错，不崩溃）；
  - 无凭据时 `POST /admin/api/webauthn/login/options` 返回 400 `尚未绑定通行密钥，请先登录后添加`；
  - 向表内插入占位凭据后，`login/options` 返回 `flow_id` + `publicKey`（`rpId`、`allowCredentials`、`userVerification`、`timeout`）；
  - `GET /admin/api/webauthn/credentials` 返回列表，`DELETE /admin/api/webauthn/credentials/{id}` 返回 `{"ok":true}` 且列表清空。

## 7. 尚未验证 / 已知边界

- **真实通行密钥注册与登录的全流程未验证**：Linux 沙箱无 iOS/macOS 认证器，无法生成真实 attestation/assertion 响应；需要在 Mac + iPhone 模拟器/真机上按 `BUILD_AND_RUN.md` 完成。服务端校验使用 go-webauthn v0.18.2 标准实现，但 `clientDataJSON.origin`（iOS 原生为 `https://<rpId>`）与 `rpId` 必须一致；若真机联调出现 origin 校验失败，请查看服务端日志中的 go-webauthn 详细错误（处理器已用 `log.Printf` 输出）。
- **挑战流保存在进程内存**（`waFlows` map，5 分钟 TTL）：单进程部署可用；多实例/负载均衡需改为 Redis/DB，本最小补丁未做。
- **attestation 验证级别**：使用 go-webauthn 默认策略（无 MDS 元数据服务）；满足一般自托管博客登录需求，如需硬件认证器溯源需额外接入 MDS。
- **AASA 文件由苹果 CDN 拉取**：沙箱无法验证 Apple 侧抓取与缓存；环境变量需填真实 Team ID 与 Bundle ID。
- **未实现仅通行密钥策略/恢复码**：按产品要求不做密码重置流程；通行密钥仍需先通过现有登录引导绑定，密码+TOTP 继续作为兜底。若后续要强制仅通行密钥，需要另行设计引导与恢复策略。
