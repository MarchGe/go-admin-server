# AGENTS.md

## Project

Full-stack go-admin admin platform (RBAC, devops features, Web Shell): Go 1.23, gin + gorm + casbin + cobra + viper backend, Vue 3 + Element Plus + Vite frontend in `web/`. The frontend build output is embedded into the Go binary (`app/web`), so a single process serves both the UI and the API. Node.js (with npm) is required at build time for frontend/release builds; plain `go build ./...` works without Node thanks to the placeholder `dist/index.html`.

Conventions: code comments, log messages, and swagger annotations are in Chinese; commit messages use `feat:|fix:|chore:` prefixes. Work lands on `develop` and is merged to `master` via PR.

## OpenSpec — specs live in a separate store repo

Changes are managed with OpenSpec, but **no specs/changes live in this repo**. `openspec/config.yaml` here is a config-only pointer (`store: go-admin-spec-store`) to the standalone spec repo (sibling checkout `../go-admin-spec-store`, schema `spec-driven`). Register it once per machine:

```bash
openspec store register ../go-admin-spec-store --id go-admin-spec-store --yes
```

After that, every `openspec` command run from anywhere in this repo resolves to the store as root (`openspec list --json` shows `source: "declared"`). Proposals, specs, design and tasks are written there, not here. Never create `openspec/specs/` or `openspec/changes/` in this repo — a local planning shape would shadow the store declaration. If `openspec` errors with `Declared in ...` / `Invalid store declaration`, the store is not registered (or misregistered) on this machine; fix the registration instead of initializing a local root.

## Module layout — watch the nested module

- Root module (`github.com/MarchGe/go-admin-server`) is the HTTP API server. Entry: `main.go` → `cmd.Execute()` (cobra subcommands: `server`, `gen`).
- `app/agent` is a **separate nested Go module** (`github.com/MarchGe/go-admin-server/agent`) — the host-monitoring agent binary that reports stats to the server via gRPC. Root `go build/test ./...` silently skips it; build it with `go build -C app/agent ./...`.
- `app/admin` — main app: `apis` (handlers + `routes`), `service`, `model`, `scheduler`, `grpc` (server side for agent stats).
- `app/common` — shared: `middleware` (authz, recorder, session), `database` init, `R` (response wrapper), `E` (errors), `utils`.
- `web/` — frontend npm project (Vue 3 + Element Plus + Vite), owned by this repo. `npm run build` writes the bundle directly to `../app/web/dist`; `npm run dev` proxies `/admin` and `/admin/terminal/ws` to `http://127.0.0.1:14040` without prefix rewrite.
- `app/web` — embed Go package: `embed.go` (`//go:embed all:dist`) and `handler.go` (`RegisterWebUI(engine, contextPath)`, mounted in `cmd/server/server.go` after route registration). It serves embedded static files + SPA fallback (`index.html`) on non-API paths, and returns an `R`-wrapped JSON 404 for unknown paths under `contextPath`.
- `app/web/dist/` — build output directory; only the placeholder `index.html` ("前端未构建" notice page) is committed and the rest is gitignored. Before the first frontend build, `go build ./...` and server startup still work but only show the notice page; run `cd web && npm ci && npm run build` to generate the real bundle.
- `app/test` — integration-style unit tests; colocated unit tests also live next to `app/web` and `app/common/middleware`.
- `app/demo` — demo module, blank-imported by `cmd/server/server.go`.

## Commands

```bash
go build ./...                     # compiles server module (agent NOT included)
go build -C app/agent ./...        # build the agent module
go test -vet=off ./...             # see vet note below
go test ./app/test/admin/apis/devops -run TestFilenameCheck -vet=off   # single test
go test -vet=off ./app/web/... ./app/common/middleware/...             # web UI + auth gate unit tests
go run . server -c ./config-example.json   # run server (needs MySQL)
go run . gen -r 32                  # random string, for generating config keys
cd web && npm ci && npm run build   # build frontend into app/web/dist (needs Node.js + npm)
cd web && npm run dev               # vite dev server on :8081, proxies /admin to :14040
```

- **`go test ./...` fails as-is**: the default vet pass flags two pre-existing `slog.Error("-", err)` calls in `cmd/server/server.go` (lines ~75/86). Use `-vet=off`, or fix those call sites properly (`slog.Any("err", err)`).
- Tests are pure unit tests — no MySQL/services required.
- Config: `-c <file>` (local, viper: json/yaml/...) or `-C <nacos-config-file>`; the two flags are mutually exclusive and one is required. All keys documented in `config/config.go`.
- First-run bootstrap: set `mysql.autoMigrate: true` to create tables; seed initial menus/icons by importing `ml_admin.sql`; root user `root@example.com / 123456` is auto-created on first startup.
- `environment: dev|test|prod` (required, validated) selects gin mode. Runtime data goes to `workDir` (default `./.goadmin`, gitignored).
- Redis/Mongo/RabbitMQ are optional — each has an `enable` flag in config; core features don't need them.
- Release builds: `build.bat` / `build.sh` run `cd web && npm ci && npm run build` first (they abort with an error if `npm` is missing), then cross-compile Linux amd64+arm64 into `./.build/` (gitignored). `Dockerfile` is a self-contained multi-stage build (`node` builds the frontend → `golang` compiles the server with the embedded dist → `alpine` runtime), so `docker build` no longer needs local `.build/` binaries.

## Generated code

- `docs/` (swagger) — generated by swaggo from `@Summary/@Router` annotations on handlers in `app/admin/apis/`. Header says DO NOT EDIT; regenerate with `swag init` after changing annotations (tool not preinstalled: `go install github.com/swaggo/swag/cmd/swag@latest`).
- gRPC protobuf — sources in `proto/grpc/{model,service}/*.proto`. `build-rpc.bat` runs protoc (v25.0) into `rpc_build/go` (gitignored), output is then committed under `app/admin/grpc/pb/` (plus agent-side copies in `app/agent/grpc/pb/`). The script hardcodes `C:/Workspace/git/GO-ADMIN/...` — fix that path for your checkout before running it.

## Wiring gotchas

- **Routes self-register**: each file in `app/admin/apis/routes/` (and `routes/dvroutes/`) calls `app.RouterRegister(...)` in `init()`. A brand-new routes package must also be blank-imported in `cmd/server/server.go` or it silently never registers.
- Route middleware conventions: `authz.RequiresPermissions("role:add")` — casbin; permission strings are strictly `obj:act`; the root user bypasses all permission checks. `recorder.RecordOpLog("资源名")` on mutating endpoints.
- Casbin policies are stored in MySQL (gorm adapter). A new permission is unusable by non-root users until matching menu/permission rows exist (see `ml_admin.sql` for the pattern).
- Handler style: per-file singleton (`var _roleApi` + `GetRoleApi()`); errors go through `E.PanicErr(err)` and are recovered by `middleware.GlobalErrHandler` into a uniform `R.Result` JSON response — don't use gin's `c.Error`/`c.AbortWithError` pattern.
- Config is a global: `config.GetConfig()` after `config.Setup` — nothing reads flags or env vars directly.
- Auth boundary: `AuthenticationHandler` only enforces login for registered routes under `contextPath` (`/admin`); page/static paths outside the prefix pass through, and unmatched API paths fall through to `NoRoute` (JSON 404). Frontend API base is `web/src/config.js` (`serverContextPath: "/admin"`, no prefix rewrite) and websocket URLs are derived at runtime from `window.location` (`web/src/utils/ws-utils.js`) — keep `contextPath` and `serverContextPath` aligned when changing the prefix.
