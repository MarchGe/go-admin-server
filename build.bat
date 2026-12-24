@echo off
setlocal

where npm >nul 2>nul
if errorlevel 1 (
    echo [ERROR] npm not found. Please install Node.js ^(with npm^) before building.
    exit /b 1
)

echo [INFO] Building frontend: cd web ^&^& npm ci ^&^& npm run build ...
pushd web
call npm ci
if errorlevel 1 (
    echo [ERROR] npm ci failed.
    popd
    exit /b 1
)
call npm run build
if errorlevel 1 (
    echo [ERROR] npm run build failed.
    popd
    exit /b 1
)
popd

if not exist .build mkdir .build

echo [INFO] Building go-admin-server for linux/amd64 ...
set CGO_ENABLED=0
set GOOS=linux
set GOARCH=amd64
go build -o ./.build/go-admin-server_linux-amd64 -v ./main.go
if errorlevel 1 (
    echo [ERROR] go build failed for linux/amd64.
    exit /b 1
)

echo [INFO] Building go-admin-server for linux/arm64 ...
set CGO_ENABLED=0
set GOOS=linux
set GOARCH=arm64
go build -o ./.build/go-admin-server_linux-arm64 -v ./main.go
if errorlevel 1 (
    echo [ERROR] go build failed for linux/arm64.
    exit /b 1
)

echo [INFO] Build finished. Binaries are in .build\
endlocal
