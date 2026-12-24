# syntax=docker/dockerfile:1

# 阶段一：构建前端产物（vite 输出到 app/web/dist）
FROM node:24-alpine AS web-builder
WORKDIR /src/web
COPY web/package*.json ./
RUN npm ci
COPY web/ ./
RUN npm run build

# 阶段二：编译 Go 服务端（go:embed 已包含前端 dist）
FROM golang:1.25-alpine AS server-builder
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY . .
COPY --from=web-builder /src/app/web/dist ./app/web/dist
RUN CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -o /out/go-admin-server_linux-amd64 -v ./main.go

# 阶段三：运行镜像
FROM alpine:3.19.0
RUN apk update --no-cache
RUN apk add bash
WORKDIR /opt/go-admin-server
COPY --from=server-builder /out/go-admin-server_linux-amd64 ./go-admin-server_linux-amd64
COPY nacos-config-example.json ./config/nacos-config.json
VOLUME ["./config"]
EXPOSE 8080
ENTRYPOINT ["./go-admin-server_linux-amd64", "server"]
CMD ["-C", "./config/nacos-config.json"]
