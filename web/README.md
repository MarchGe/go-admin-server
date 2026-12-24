# go-admin-web（已并入 go-admin-server/web）

#### 介绍
本目录是 go-admin 管理平台的前端工程，采用 Vue3 + ElementPlus + Vite 技术栈，实现基于 RBAC 的权限管理，提供服务器性能监控、Web Shell、一键部署等功能。
原 go-admin-web 仓库源码已快照并入 go-admin-server 的 `web/` 目录（git 历史保留在原仓库）；构建产物输出到 `../app/web/dist`，由 go-admin-server 通过 `go:embed` 嵌入二进制，单进程提供完整页面功能。

#### 项目源码
- GitHub: https://github.com/MarchGe/go-admin-web
- Gitee: https://gitee.com/go-admin_1/go-admin-web

#### 开发
要求 Node.js（含 npm）。
```bash
npm install
npm run dev     # http://localhost:8081，/admin 与 /admin/terminal/ws 代理到 http://127.0.0.1:14040
```
- API 前缀统一为 `/admin`（`src/config.js` 的 `serverContextPath`），与后端 `contextPath` 一致，开发代理不做前缀重写；
- WebSocket 地址在运行时由 `window.location` 推导（`src/utils/ws-utils.js`：`https` 页面自动使用 `wss`），同源直连，无需人工配置连接地址。

#### 构建（供服务端嵌入）
```bash
npm ci
npm run build   # 产物写入 ../app/web/dist
```
随后在仓库根目录重新编译并启动 go-admin-server，即可访问完整页面。

#### 部署（单进程）
无需单独部署前端静态文件，也无需 nginx：**二进制 + 配置 + MySQL** 即可。浏览器直接访问服务端地址 `http://<host>:14040/`；完整步骤见 `go-admin-server/README.md` 的"单进程部署"章节。

旧 nginx 部署迁移指引：
- **退役 nginx（推荐）**：DNS/入口直接指向服务端端口，删除静态目录托管与全部 `/bg-admin` 规则；
- **仅保留 TLS 终结**：`location /` 整体反向代理到服务端，删除 `try_files`、`/bg-admin` rewrite、上传限额与 `/sse` 特判，`/admin/terminal/ws` 保留 WebSocket 升级头与长超时；
- 前端 API 前缀已由 `/bg-admin` 改为 `/admin`，存量 nginx 的 rewrite 规则作废；`config.ws.host` 配置已移除，无需迁移。
