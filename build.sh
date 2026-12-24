#!/usr/bin/env bash
# ==============================
# 该脚本用于构建不同平台的二进制执行文件
# ==============================
set -euo pipefail

if ! command -v npm >/dev/null 2>&1; then
    echo "错误：未找到 npm，请先安装 Node.js（含 npm）后再执行构建。" >&2
    exit 1
fi

echo "构建前端产物（cd web && npm ci && npm run build）..."
(cd web && npm ci && npm run build)

mkdir -p .build

echo "编译 go-admin-server（linux/amd64）..."
CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -o ./.build/go-admin_linux-amd64 -v ./main.go

echo "编译 go-admin-server（linux/arm64）..."
CGO_ENABLED=0 GOOS=linux GOARCH=arm64 go build -o ./.build/go-admin_linux-arm64 -v ./main.go

echo "构建完成，产物位于 .build/ 目录。"
