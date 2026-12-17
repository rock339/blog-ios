# 后端通行密钥最小增量补丁

文件：`webauthn.patch`（统一 diff，基线 `main@648ee28be3dedba2efafa1c1ead7683f26953dee`）。

## 应用

```bash
cd /path/to/blog
git apply --check /path/to/webauthn.patch
git apply /path/to/webauthn.patch
go mod download
go build ./...
```

启动时配置 AASA 的 App 标识（TeamID.BundleID，多个用逗号分隔）：

```bash
BLOG_APPLE_APP_ID=TEAM123456.com.example.blogdesk ./blog
```

并确保后台设置 `site_url` 是真实 HTTPS 域名（RP ID 取其主机名）。

## 改了什么

- `go.mod` / `go.sum`：新增 `github.com/go-webauthn/webauthn v0.18.2`（含传递依赖；tidy 清理了基线中未被引用的旧依赖条目并升级 x/crypto、x/net）。
- `internal/store/schema.sql`：新增 `webauthn_credentials` 表及索引（启动自动建表）。
- `internal/store/webauthn.go`：新增凭据 CRUD。
- `internal/web/auth_webauthn.go`：新增 7 个 `/api/webauthn/*` 处理器 + `/.well-known/apple-app-site-association`。
- `internal/web/server.go`：追加 8 条路由注册。

不修改现有密码/TOTP 登录、会话、CSRF、文章、设置、评论等模块。

## 接口与注意事项

完整契约、App 对应实现、安全边界与未验证项见仓库根目录 `docs/BACKEND_WEBAUTHN.md`。

已在本沙箱完成：`go build`、`go vet`、干净基线应用补丁后重建，以及 status / register options / register verify（拒绝伪造）/ login options / credentials 列表与删除 / AASA 的 HTTP 实测。真实认证器的完整注册与登录流程、苹果 CDN 拉取 AASA 需在真机环境验证。
