#### 项目简介
go-admin-server 是 go-admin 项目的服务端程序，基于 RBAC 的权限模型，集成运维管理等功能，支持 Web Shell、一键部署等，基于 go + gin + gorm 开发。
前端源码（Vue3 + ElementPlus + Vite）位于本仓库 `web/` 目录，构建产物经 `go:embed` 嵌入服务端二进制，**单进程**即可同时提供管理界面与 API 服务，无需 nginx 或独立静态服务器。

#### 项目源码
- GitHub: https://github.com/MarchGe/go-admin-server
- Gitee: https://gitee.com/go-admin_1/go-admin-server

#### 在线体验
- https://go-admin.dy-technology.com
  ```text
  账号：root@example.com
  密码：123456
  ```

#### 单进程部署（二进制 + 配置 + MySQL）
运行时只依赖 MySQL（8.x）；Node.js（含 npm）仅在构建前端/发布包时需要，运行服务不需要 Node.js。

1. 构建（任选其一）
   - 本机构建：
     ```bash
     cd web && npm ci && npm run build    # 前端产物输出到 app/web/dist
     cd .. && go build -o go-admin-server .
     ```
   - 发布脚本：`build.bat`（Windows）或 `build.sh`（Linux/macOS）会自动执行 `cd web && npm ci && npm run build`，再交叉编译 Linux amd64/arm64 二进制到 `.build/` 目录。
   - Docker（多阶段构建：Node 构建前端 → Go 编译 → Alpine 运行层）：
     ```bash
     docker build -t go-admin-server .
     ```

2. 准备配置文件：直接使用 `config-example.json`，或复制为 `config.json` 后修改。关键项：
   - `contextPath`：API 前缀，默认 `/admin`，需与前端 `serverContextPath`（固定 `/admin`）一致；
   - `mysql`：数据库连接；首次部署可将 `mysql.autoMigrate` 设为 `true` 以自动创建表结构；
   - `listen`：监听地址，示例为 `:14040`。

3. 初始化数据库：首次部署完成建表后，导入 `ml_admin.sql` 中的初始图标与菜单数据（若 MySQL 开启严格模式，导入前先执行 `SET SESSION sql_mode='';` 以兼容脚本中的零日期）。服务首次启动时会自动创建 root 超级账号：
   ```text
   Email:    root@example.com
   Password: 123456
   ```

4. 启动并访问：以本机构建为例（发布脚本产物在 `.build/` 下，Docker 镜像使用内置入口）：
   ```bash
   ./go-admin-server server -c ./config.json
   ```
   浏览器访问 `http://<host>:14040/`，使用 root 账号登录即可使用完整管理界面；接口文档地址为 `http://<host>:14040/admin/swagger/index.html`。

> 提示：仓库仅提交占位文件 `app/web/dist/index.html`。若未执行前端构建就直接编译启动，页面会显示"前端未构建"提示页及构建命令；执行 `cd web && npm ci && npm run build` 后重新编译即可。

#### 从旧 nginx 部署迁移
旧部署由 nginx 承担四项职责：静态资源托管、`/bg-admin` → `/admin` 前缀重写、WebSocket/SSE 代理、上传大小限额。合并后前端 API 前缀统一为 `/admin`（无前缀重写），WebSocket 地址改为运行时从当前页面地址推导（旧 `config.ws.host` 配置作废），SSE 与上传由服务端直接处理。

迁移步骤：
1. 用新二进制（已内嵌前端产物）替换旧服务端二进制，确认配置文件 `contextPath` 为 `/admin`（或与前端一致的统一前缀）。
2. 处理 nginx（二选一）：
   - **退役 nginx（推荐）**：将 DNS/入口负载均衡直接指向服务端端口（如 `:14040`），删除 nginx 上的静态目录托管与全部 `/bg-admin` 规则；上传大小不再受 nginx `client_max_body_size` 限制。
   - **仅保留 TLS 终结**：`location /` 整体反向代理到服务端，删除 `try_files`、静态 `root`、`/bg-admin` rewrite、上传限额与 `/sse` 特判；WebSocket 路径 `/admin/terminal/ws` 保留 `Upgrade`/`Connection` 头与较长的 `proxy_read_timeout`。前端在 `https` 页面会自动使用 `wss://` 同源连接，无需重新构建。
3. 清理存量配置中所有 `/bg-admin` 引用与 `ws.host` 配置项。
4. 回滚：换回旧二进制、旧前端产物与旧 nginx 配置即可；数据库表结构与配置键均无变更。

#### go-admin-agent
部署在各个主机上，用于收集主机性能数据，通过 rpc 上报给 go-admin-server 服务，go-admin-server 中的
服务器性能监控功能，需要使用 go-admin-agent 上报的数据。使用示例：
```bash
go-admin-agent -H 192.168.1.10 -p 9080 -f 5
```
命令行参数含义，可通过 -h 查看帮助。
