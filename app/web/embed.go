package web

import "embed"

// distFS 内嵌管理界面前端构建产物。
// 仓库仅提交占位的 dist/index.html，其余产物由 `cd web && npm ci && npm run build` 生成并写入 dist。
//
//go:embed all:dist
var distFS embed.FS
