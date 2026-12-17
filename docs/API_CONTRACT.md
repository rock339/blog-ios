# 博客后台接口契约（iOS App 适配范围）

> 对应仓库：`https://github.com/rock339/blog`
> 实际拉取方式：`git clone https://gh-proxy.com/https://github.com/rock339/blog.git`（镜像成功；`git ls-remote` 直连 `https://github.com/rock339/blog.git` 亦可通）
> 基线提交：`main` 分支 `648ee28be3dedba2efafa1c1ead7683f26953dee`（`Initial commit: Quvyn Blog`）
> 本文所有“实测”结论来自在 Linux 沙箱内用 Go 1.26 构建后台并启动 `127.0.0.1:18090`，用 Python 走通完整 HTTP 流程（含读取 SQLite 中验证码哈希解出算术答案）。

## 0. 现状与需求描述的差异（重要）

仓库 `main@648ee28` 的真实鉴权实现**没有 WebAuthn / 通行密钥**：

- 登录方式：用户名 + 密码（PBKDF2-SHA256，210000 轮）+ 可选 TOTP 动态码 / 一次性恢复码 + 可选图形验证码（默认开启）。
- 会话方式：登录成功后下发 `HttpOnly; SameSite=Lax` 的 `qv_session` Cookie；数据库只保存其 SHA-256 哈希；写操作要求 `X-CSRF-Token` 请求头。
- 启动时默认管理员：`admin / admin123`（首次启动自动创建，需尽快修改）。
- 路由数量：后台路径 `/{admin_path}` 下共注册 80 条路由，其中 78 条为 `/api/*`；**74 条**包在 `requireAuth` 中，4 条为公开会话接口（`GET captcha`、`POST login`、`POST logout`、`GET session`）。这与“约 74 个管理接口”吻合。
- 额外核对过远端唯一其他分支 `trae/agent-aiMwKG`（`5024b2b`）：同样没有 WebAuthn 相关代码。

因此本 App 的默认可用登录路径**复用现有登录方式**（POST `/api/login` + `qv_session` Cookie + `X-CSRF-Token`），并按原登录流程支持图形验证码与 TOTP/恢复码。通行密钥作为**前瞻可选项**实现：

1. iOS 端已用 `AuthenticationServices` 原生 `ASAuthorization` 写好通行密钥登录与绑定流程。
2. 后端增量补丁单独提供（见 `docs/BACKEND_WEBAUTHN.md` 与 `backend-webauthn/webauthn.patch`），只新增 `/api/webauthn/*`、一张表和 AASA 路由，不改动现有登录与业务模块。
3. 当前未打补丁的后端上，App 探测 `GET /api/webauthn/status` 得到 404 时，会禁用通行密钥按钮并提示，账号密码登录照常可用。

## 1. 通用约定

- 后台根路径：`https://<host>/<admin_path>`，`admin_path` 默认 `admin`，读取自设置项 `admin_path`，**修改后需重启服务**。App 登录页提供“高级设置 → 后台路径”。
- API 前缀：`https://<host>/<admin_path>/api`。
- 请求体：UTF-8 JSON；`Content-Type: application/json`；登录接口限制 4MB。
- 成功响应：HTTP 200，JSON 对象（部分接口带 `"ok": true`，其余为业务对象，如 `{"id":..,"slug":..}`、`{"items":[...]}`）。
- 失败响应：HTTP 4xx/5xx + `{"ok":false,"error":"中文错误信息"}`；登录需要 TOTP 时额外带 `"need_totp": true`。
- 所有 JSON 响应带 `Cache-Control: no-store`。
- 鉴权（`internal/web/helpers.go:requireAuth`）：
  - Cookie `qv_session=<token>`；
  - 非 `GET/HEAD` 必须带 `X-CSRF-Token: <csrf>`，否则 403 `{"error":"CSRF 校验失败"}`；
  - 若请求携带 `Origin` 或 `Referer`，其 host 必须与 `Host` 一致，否则 403 `{"error":"来源校验失败"}`。**原生 App 不发送 `Origin`/`Referer` 即可通过**（URLSession 默认也不会发）。
  - 未登录/过期：401 `{"ok":false,"error":"登录已过期，请重新登录"}`。
- HTTPS：后台在 TLS 或 `X-Forwarded-Proto: https` 下给 Cookie 加 `Secure`、给响应加 HSTS；`force_https` 设置开启时会把 `X-Forwarded-Proto: http` 的请求 301 到 HTTPS。App 网络层强制 HTTPS（仅 DEBUG 构建允许 `http://localhost` / `127.0.0.1` 本机联调）。
- 限流/锁定：登录失败默认 5 次锁定 5 分钟（隐藏设置 `login_max_fails` / `login_lock_minutes`），超限返回 429；验证码接口限流 20 次/分钟；评论提交有冷却（隐藏设置 `comment_cooldown` 默认 20 秒）。

## 2. 登录与会话

### 2.1 获取图形验证码（公开）

`GET /{admin_path}/api/captcha`

响应：

```json
{
  "nonce": "eaa2f62b0fcec6ee7c92122553b08d5f",
  "image": "data:image/png;base64,iVBORw0KGgo..."
}
```

- 图片为 132×44 PNG，内容为算术题（如 `3 + 4 = ?`），人工读取后填写答案。
- 验证码一次性消费，5 分钟过期。
- 是否强制校验由设置 `login_captcha` 决定（默认 `"1"` 开启）；该接口本身不校验开关，始终可调用。App 始终展示验证码输入，后端关闭时可留空。

### 2.2 登录

`POST /{admin_path}/api/login`（`authenticated: false`，无需 Cookie）

请求：

```json
{
  "username": "admin",
  "password": "admin123",
  "code": "",
  "captcha_nonce": "eaa2f62b0fcec6ee7c92122553b08d5f",
  "captcha_answer": "7"
}
```

字段说明：

| 字段 | 必填 | 说明 |
| --- | --- | --- |
| `username` | 是 | 管理员用户名（仅单管理员） |
| `password` | 是 | 密码 |
| `code` | 否 | 开启 TOTP 后填 6 位动态码，或 `XXXX-XXXX` 一次性恢复码 |
| `captcha_nonce` | 条件 | 设置 `login_captcha=1` 时必填，来自 `/api/captcha` |
| `captcha_answer` | 条件 | 图形算术答案 |

成功 `200`：

响应头：

```
Set-Cookie: qv_session=977bd0fee8801c5c1dfc332dd15025ce28927b11b44367503625f389af6610d3; Path=/; Expires=...; Max-Age=604800; HttpOnly; SameSite=Lax
```

响应体（实测）：

```json
{
  "csrf": "f5781cd835254143ec547dc0dfb51b98",
  "username": "admin",
  "recovery_used": false,
  "recovery_left": 0
}
```

失败情况：

| HTTP | 响应体 | 触发条件 |
| --- | --- | --- |
| 400 | `{"ok":false,"error":"验证码不正确或已过期"}` | 开启验证码时 nonce/答案错误或过期 |
| 401 | `{"ok":false,"error":"用户名或密码错误"}` | 账号或密码不匹配（同时累计失败次数） |
| 401 | `{"ok":false,"need_totp":true,"error":"请输入动态验证码"}` | 账号已开 TOTP 且 `code` 为空 |
| 401 | `{"ok":false,"error":"动态验证码不正确"}` / `"恢复码无效"` | TOTP 或恢复码错误 |
| 429 | `{"ok":false,"error":"尝试次数过多，请 N 秒后再试"}` | 当前 IP 处于锁定窗口 |
| 403 | `{"ok":false,"error":"来源校验失败"}` | 请求带了不匹配的 `Origin`/`Referer` |

App 处理：
- 从 `Set-Cookie` 提取 `qv_session` 值，仅存 Keychain；同时保存 `csrf`。
- 后续请求手工发送 `Cookie: qv_session=...` 与非 GET 的 `X-CSRF-Token: ...`；URLSession 禁用系统 Cookie 存储，避免令牌落到明文 Cookie 存储。
- `need_totp=true` 时提示填写动态码/恢复码并重试。
- 密码或验证码错误后自动刷新验证码。

### 2.3 会话信息

`GET /{admin_path}/api/session`

未登录（实测）：

```json
{"authenticated":false,"site":"Quvyn"}
```

已登录（实测）：

```json
{
  "authenticated": true,
  "username": "admin",
  "csrf": "f5781cd835254143ec547dc0dfb51b98",
  "totp_enabled": false,
  "recovery_left": 0,
  "site": "Quvyn",
  "version": "1.0.0"
}
```

- 该接口为公开路由，不会返回 401；App 启动时用它校验 Keychain 中的旧会话、刷新 `csrf` / 站点名 / 版本 / 双因子状态。
- 会话有效期来自设置 `session_days`（默认 7 天）；修改密码或关闭 TOTP 会吊销全部会话。

### 2.4 退出

`POST /{admin_path}/api/logout`

- 路由未包 `requireAuth`（不强制 CSRF），服务端按 Cookie 删除会话并清除 Cookie。
- 响应：`{"ok":true}`。
- App 无论请求是否成功都会清除 Keychain 中会话并回到登录页。

## 3. 文章：列表 / 新建 / 编辑 / 草稿 / 发布 / 删除

对应后端：`internal/web/admin_posts.go`、`internal/store/content.go`。

### 3.1 文章列表

`GET /{admin_path}/api/posts?page=1&per_page=15&status=&q=`

查询参数：

| 参数 | 默认 | 说明 |
| --- | --- | --- |
| `page` | 1 | 页码 |
| `per_page` | 15 | 每页数量（上限 1,000,000 解析保护） |
| `status` | 空 | 空或 `all` 为全部；`published` / `draft` / `hidden` |
| `q` | 空 | 标题或正文 LIKE 搜索 |

响应（实测，列表项包含完整 `content`）：

```json
{
  "items": [
    {
      "id": 2,
      "title": "iOS 联调草稿",
      "slug": "ios-draft",
      "content": "# Hello\n更新内容",
      "excerpt": "摘要",
      "tags": ["ios"],
      "cover": "",
      "read_time": 1,
      "views": 0,
      "status": "published",
      "featured": true,
      "allow_comment": false,
      "category_id": 1,
      "category_name": "随笔",
      "category_slug": "essay",
      "created_at": "2026-12-18 06:53:18",
      "updated_at": "2026-12-18 06:53:18",
      "deleted_at": "",
      "comment_count": 0
    }
  ],
  "total": 2,
  "page": 1,
  "per_page": 15
}
```

### 3.2 文章详情

`GET /{admin_path}/api/posts/{id}` → 返回单个 Post 对象（字段同上）；不存在 404 `{"ok":false,"error":"文章不存在"}`。

### 3.3 新建文章

`POST /{admin_path}/api/posts`

请求体：

```json
{
  "title": "标题（必填，≤120 字）",
  "slug": "留空则由标题生成",
  "content": "Markdown 正文",
  "excerpt": "留空则截取纯文本前 excerpt_length（默认 120）字",
  "cover": "封面 URL 或 /uploads/...",
  "tags": ["ios", "写作"],
  "status": "draft",
  "featured": false,
  "allow_comment": true,
  "category_id": 1,
  "category": "留空；若 category_id=0 且填了名称，会按名称查找或自动创建分类",
  "created_at": ""
}
```

后端语义（`postFromPayload`）：
- `title` 去空白后不能为空，按 rune 计 ≤120；否则 400。
- `status` 仅接受 `published` / `draft` / `hidden`，其他值**会被归一为 `published`**（App 只发合法值）。
- `slug` 为空由标题生成（保留中文，无效字符转 `-`），重复自动追加 `-2`、`-3`…。
- `excerpt` 为空自动截取纯文本；`read_time` 由服务端计算；`created_at` 为空取当前时间。
- 响应 `200`（实测）：`{"id":2,"slug":"ios-draft"}`。

### 3.4 更新文章

`PUT /{admin_path}/api/posts/{id}`

- 请求体同新建（`id` 以路径为准；请求体里的 `id` 被忽略）。
- `created_at` 为空/不传时保留原创建时间；`slug` 同样自动去重。
- 响应：`{"id":2,"slug":"ios-draft"}`；文章不存在 404。

### 3.5 草稿 / 发布 / 隐藏（批量接口）

`POST /{admin_path}/api/posts/batch`

```json
{"action": "publish", "ids": [2]}
```

`action` 取值：`publish`、`draft`、`hidden`、`trash`、`restore`、`purge`、`empty`、`featured`、`unfeatured`。未知 action 400；`ids` 为空 400。响应 `{"ok":true}`。

App 列表卡片菜单的“发布 / 转为草稿 / 隐藏”即调用该接口；编辑器保存时直接把目标 `status` 放进新建/更新请求体。

### 3.6 删除（软删除 / 回收站）

`DELETE /{admin_path}/api/posts/{id}` → 写入 `deleted_at`，响应 `{"ok":true}`。回收站列表：`GET /api/posts/trash`；恢复/彻底删除通过批量接口 `restore` / `purge`。

### 3.7 分类与标签

- `GET /{admin_path}/api/categories` → `{"items":[{"id":1,"name":"随笔","slug":"essay","description":"...","sort_order":1,"count":1,"created_at":"..."}]}`
- `GET /{admin_path}/api/tags` → `{"items":[...]}`（App 暂未使用，标签在编辑器自由输入）

### 3.8 Markdown 预览

`POST /{admin_path}/api/preview`

```json
{"content": "# 标题\n**粗体**"}
```

响应（实测）：`{"html":"<h1 id=\"标题\">标题</h1>\n<p><strong>粗体</strong></p>\n"}`。服务端用 goldmark + bluemonday 渲染并清洗；App 用 `WKWebView` 套自有样式展示，不加载外部脚本/样式。

## 4. 设置读写

对应后端：`internal/web/admin_posts.go`（`adminSettings` / `adminSettingsSave` / `adminSchema`）、`internal/setting/setting.go`。

### 4.1 读取设置值

`GET /{admin_path}/api/settings`

实测返回 137 个键（87 个可编辑字段 + 50 个隐藏字段），形如：

```json
{"values": {"site_name": "Quvyn", "site_subtitle": "Go · Code · Life", "...": "..."}}
```

### 4.2 读取设置结构

`GET /{admin_path}/api/schema`

```json
{
  "groups": [
    {"key": "site", "name": "站点信息", "icon": "globe", "intro": "站点名称、作者信息与页脚"}
  ],
  "fields": [
    {"key": "site_name", "label": "站点名称", "group": "site", "type": "text", "default": "Quvyn"},
    {"key": "home_layout", "label": "首页列表布局", "group": "content", "type": "select", "default": "list",
     "options": [{"value": "list", "label": "单列列表"}, {"value": "grid", "label": "卡片网格"}]}
  ]
}
```

- 实测 7 个分组、87 个字段。
- 分组：`site`（站点信息）、`content`（内容）、`appearance`（外观与导航）、`community`（互动）、`about`（关于与项目）、`notify`（通知）、`system`（系统）。
- 字段类型（`type`）：`text`、`textarea`、`number`、`bool`（值为 `"1"`/`"0"`）、`select`（带 `options`）、`json`、`password`；`help`、`wide` 可选。
- 隐藏字段（`hiddenFields`）不会出现在 schema 中，也不接受写入。

### 4.3 保存设置

`PUT /{admin_path}/api/settings`

请求体为**扁平字符串字典**，只包含要修改的字段：

```json
{"site_subtitle": "Go · Code · Life"}
```

后端行为：
- 遍历请求键，仅保留 `setting.Fields` 中存在的键（未知键静默忽略）；全部未知则 400 `{"ok":false,"error":"没有可保存的设置"}`。
- `theme_preset`（`simple`/`glass`/`reading`/`dark`）会展开覆盖一批外观字段后一起保存。
- 保存后清页面缓存、写审计；响应实测：`{"message":"设置已保存","saved":1}`。
- App 仅提交相对初始值有变化的可编辑字段；保存后重新 `GET /settings` 以吸收服务端展开结果，避免本地与后端漂移。

## 5. 评论：列表 / 审核 / 回复 / 删除 / 标记

对应后端：`internal/web/admin_content.go`、`internal/store/comments.go`。

### 5.1 评论列表

`GET /{admin_path}/api/comments?page=1&per_page=20&status=&q=&kind=`

| 参数 | 说明 |
| --- | --- |
| `page` / `per_page` | 默认 1 / 20 |
| `status` | 空或 `all` 全部；`pending` / `approved` / `rejected` |
| `q` | 搜索作者、内容、邮箱 |
| `kind` | `all` / `post` / `moment` |

实测响应项（仅未软删除记录，按创建时间倒序）：

```json
{
  "items": [
    {
      "id": 1,
      "post_id": 2,
      "moment_id": 0,
      "project_id": 0,
      "parent_id": 0,
      "author": "访客",
      "email": "guest@example.com",
      "website": "https://example.com",
      "content": "这是一条测试评论",
      "status": "pending",
      "private": false,
      "notify": true,
      "ip_text": "127.0.0.1",
      "ip_location": "本地",
      "user_agent": "SwiftUI",
      "ua_label": "SwiftUI",
      "is_ai": false,
      "ai_state": "idle",
      "ai_meta": "",
      "is_owner": false,
      "is_picked": false,
      "created_at": "2026-12-18 07:00:00",
      "deleted_at": "",
      "children": [],
      "reply_to": "",
      "post_title": "iOS 联调草稿",
      "moment_text": ""
    }
  ],
  "page": 1,
  "total": 1
}
```

注意 JSON 字段名是 `"private"`（不是 `is_private`），App 模型已按此映射；`post_id` 等在瞬间评论中可能为空，App 用可选值兼容。

### 5.2 单条审核

`POST /{admin_path}/api/comments/{id}/status`

```json
{"status": "approved"}
```

- `status` 只能是 `approved` / `pending` / `rejected`，否则 400 `{"ok":false,"error":"状态无效"}`。
- 通过时会按设置尝试给被回复者发通知邮件；响应 `{"ok":true}`（实测）。
- 评论不存在不会报错（UPDATE 影响 0 行）。

### 5.3 站长回复

`POST /{admin_path}/api/comments/{id}/reply`

```json
{"content": "感谢留言"}
```

- 父评论不存在 404；内容去空白后不能为空（400）。
- 新评论继承父评论的 `post_id` / `moment_id` / `project_id`，`parent_id=父 id`，`author=site_author`（空则“站长”），`email=site_email`，`status=approved`，`is_owner=true`，`ua_label="站长"`。
- 响应实测：`{"id":2}`；写审计并按 `mail_on_reply` 发邮件。

### 5.4 精选 / 私密标记

`POST /{admin_path}/api/comments/{id}/flags`

```json
{"picked": true, "private": false}
```

- **两个字段都要传**（Go bool 零值即 false，漏传会被当作取消该标记）；App 始终同时发送当前另一项的状态。
- 响应 `{"ok":true}`。

### 5.5 删除评论

`DELETE /{admin_path}/api/comments/{id}` → 软删除（写 `deleted_at`），响应 `{"ok":true}`；列表不再返回。

### 5.6 批量审核 / 删除

`POST /{admin_path}/api/comments/batch`

```json
{"action": "approve", "ids": [1, 2]}
```

`action`：`approve` / `reject` / `pending` / `delete`。App 当前使用单条接口，批量接口契约保留备用。

## 6. 附加接口（App 使用）

- `GET /{admin_path}/api/dashboard`（`requireAuth`）：App「我的」页内容概览使用。响应包含：
  - `stats`: `{posts, categories, tags, comments, pending, projects, links, pending_links, moments, views, words}`
  - `comments`: `{approved, pending, today, total}`
  - 以及 `recent`、`recent_posts`、`audits`、`db_size`、`go_version` 等（App 忽略）。
- 行为差异备注：`POST /api/login` 的 `sameOrigin` 检查只在带 `Origin`/`Referer` 时生效；App 不设置这两个头。

## 7. 实测记录摘要

在 Linux 沙箱用 Go 1.26 编译 `cmd/blog`，数据目录独立，执行并验证：

1. `GET /healthz` → 200 `ok`。
2. `GET /admin/api/captcha` → 拿到 nonce 与 PNG；用 SQLite 中 `captcha_tokens.answer_hash` 反推算术答案后 `POST /admin/api/login` → 200，`Set-Cookie: qv_session=...`，响应含 `csrf` / `username`。
3. `GET /admin/api/session`（带 Cookie）→ `authenticated:true`。
4. 文章：新建草稿（POST）、读取（GET）、更新并发布（PUT，含分类/标签/摘要/封面字段）、批量转草稿（POST batch）、删除（DELETE）均按上述结构返回。
5. 设置：GET `/settings` 137 键、GET `/schema` 7 组 87 字段；PUT 保存单键返回 `{"message":"设置已保存","saved":1}`。
6. 评论：直接向 SQLite 写入待审核评论后用 `GET /admin/api/comments?status=all` 验证完整字段；随后 `POST status`、`POST flags`、`POST reply`、`DELETE` 全部返回预期结果；缺失 `X-CSRF-Token` 与不匹配 `Origin` 分别实测 403。
7. `POST /admin/api/logout` 后 `GET /api/session` 返回 `authenticated:false`，旧 Cookie 调 `GET /api/posts` 返回 401 `{"ok":false,"error":"登录已过期，请重新登录"}`。

> 说明：公开评论提交接口在实测中触发了隐藏设置 `comment_cooldown` 的 429 限流，因此评论数据通过数据库直接造数验证后台管理接口；这不影响 App 使用的后台接口契约。
