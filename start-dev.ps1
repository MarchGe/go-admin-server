<#
.SYNOPSIS
    go-admin 本地开发一键启动脚本（Windows PowerShell 5.1+ / PowerShell 7+）。

.DESCRIPTION
    用途：一键完成启动前检查，并同时启动 go-admin 后端与前端；日志按 [backend] / [frontend]
    前缀分区输出，按 Ctrl+C 可同时停止两个进程。

    启动对象（均以当前仓库实际配置为准）：
      - 后端：脚本所在目录即 go-admin-server 仓库根目录（后端工作目录），执行
        go run . server -c ../config-dev.yaml（或 ../config-dev.json，yaml 优先），默认监听 :14040，
        API 前缀 /admin；配置加载机制为 cobra 参数 -c 传给 viper.SetConfigFile，支持 json/yaml；
      - 前端：<脚本目录>\web（原 go-admin-web 已并入该目录，工作区根目录 go-admin-web/ 为旧快照），
        执行 npm run dev（Vite），监听 8081，代理 /admin 与 /admin/terminal/ws 到 127.0.0.1:14040。

    路径约定：所有路径都以脚本自身所在目录为基准动态推导，脚本内不写死任何绝对路径：
      - 脚本目录：$PSScriptRoot = go-admin-server 仓库根目录（start-dev.bat 使用 %~dp0 调用同目录脚本）；
      - 上级目录：脚本目录的上一级 = 工作区根目录（本身不是 git 仓库，开发配置不入库）；
      - 后端目录：脚本目录本身；前端目录：<脚本目录>\web；
      - 配置文件：<上级目录>\config-dev.yaml、<上级目录>\config-dev.json。

    后端配置文件查找规则（先查上级工作区目录的开发配置，缺失时回退复制脚本目录内的示例配置）：
      1. 优先使用 <上级目录>\config-dev.yaml；
      2. 否则使用 <上级目录>\config-dev.json；
      3. 两者都不存在时，自动从 <脚本目录>\config-example.json（优先）或
         <脚本目录>\config-example.yaml 复制到上级目录：json 示例复制为 config-dev.json，
         yaml 示例复制为 config-dev.yaml，然后使用复制出的文件继续后续流程（含 -CheckOnly 模式）；
         复制时会打印中文提示，示例配置中的 MySQL/Redis 等连接信息通常需要按本机环境修改；
      4. 连示例配置都找不到时给出清晰的中文错误并退出；config-dev.yaml 与 config-dev.json
         同时存在时使用 config-dev.yaml。
      后端以脚本目录（go-admin-server）为工作目录启动，脚本通过 -c 传入相对路径 ../config-dev.yaml 或
      ../config-dev.json，正好指向脚本上级工作区目录下的配置文件；后端 viper.SetConfigFile 直接读取该相对路径。

    启动前检查：
      1. Go >= 1.23（go.mod 要求）、Node.js >= 18 与 npm 是否可用（均通过 PATH 查找）；
      2. 后端配置文件是否存在且可解析（查找上级工作区目录的 config-dev.yaml / config-dev.json，
         两者都缺失时自动从脚本目录内的示例配置复制，见上方查找规则）；
      3. 前端依赖 go-admin-server/web/node_modules 是否存在，缺失时自动执行 npm ci；
      4. 8081、后端监听端口（及已启用的 gRPC/pprof 端口）是否空闲；
      5. MySQL TCP 是否可达；配置中 redis.enable=true 时检查 Redis TCP 是否可达。

    项目现状说明：
      - 仓库没有 .air.toml，未配置 air 热重载，后端代码改动后需重启本脚本；
      - go-admin-server/docker-compose.yml 是空文件，无法一键拉起 MySQL/Redis，中间件需自行准备。

.PARAMETER CheckOnly
    只执行环境、配置、端口与中间件连通性检查（含配置缺失时从示例配置自动复制），不安装依赖、不启动进程。

.EXAMPLE
    .\start-dev.ps1
    按上级工作区目录 config-dev.yaml > config-dev.json 的优先级选择配置并启动前后端。

.EXAMPLE
    .\start-dev.ps1 -CheckOnly
    按默认查找规则做启动前检查，不启动任何进程。

.NOTES
    前置依赖：Go >= 1.23、Node.js >= 18（含 npm）、可访问的 MySQL 8.x（账号/库需与配置一致）。
    配置文件：在上级工作区目录（脚本所在目录的上一级，开发配置不入库）准备 config-dev.yaml（优先）
    或 config-dev.json；两者都缺失时脚本会自动从脚本目录内的 config-example.json（或
    config-example.yaml）复制一份（连接信息需按本机环境修改）；字段参考
    config-example.json 或 config/config.go。
    首次建表：将配置中 mysql.autoMigrate 设为 true 启动一次，并按 README 导入 ml_admin.sql；
    首次启动会自动创建 root 账号 root@example.com / 123456。
    通过 start-dev.bat 在 CMD 中运行时，Ctrl+C 同样会停止前后端进程；CMD 可能提示
    “终止批处理操作吗(Y/N)?”（由 CMD 自身弹出，输入 Y 即可关闭批处理窗口）。
    若 PowerShell 禁止运行脚本，请改用 start-dev.bat，或执行：
      powershell -ExecutionPolicy Bypass -File .\start-dev.ps1
#>

[CmdletBinding()]
param(
    [switch]$CheckOnly
)

$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)

$SCRIPT_DIR = $PSScriptRoot
$WORKSPACE_DIR = Split-Path -Parent $SCRIPT_DIR
$SERVER_DIR = $SCRIPT_DIR
$FRONTEND_DIR = Join-Path $SERVER_DIR 'web'
$FRONTEND_PACKAGE_JSON = Join-Path $FRONTEND_DIR 'package.json'
$FRONTEND_VITE_BIN = Join-Path $FRONTEND_DIR 'node_modules\.bin\vite.cmd'
$DEV_CONFIG_YAML_NAME = 'config-dev.yaml'
$DEV_CONFIG_JSON_NAME = 'config-dev.json'
$EXAMPLE_CONFIG_JSON_NAME = 'config-example.json'
$EXAMPLE_CONFIG_YAML_NAME = 'config-example.yaml'
$BACKEND_LOG_PREFIX = '[backend] '
$FRONTEND_LOG_PREFIX = '[frontend] '
$FRONTEND_PORT = 8081
$FRONTEND_ACCESS_HOST = 'localhost'
$VITE_PROXY_PORT = 14040
$EXPECTED_CONTEXT_PATH = '/admin'
$LOCAL_HOST = '127.0.0.1'
$WILDCARD_HOSTS = @('', '0.0.0.0', '::')
$VALID_ENVIRONMENTS = @('dev', 'test', 'prod')
$MIN_GO_VERSION = [version]'1.23'
$MIN_NODE_MAJOR = 18
$MIN_PORT = 1
$MAX_PORT = 65535
$MS_PER_SECOND = 1000
$BACKEND_START_TIMEOUT_SEC = 120
$FRONTEND_START_TIMEOUT_SEC = 60
$PROCESS_POLL_INTERVAL_MS = 500
$PORT_PROBE_TIMEOUT_MS = 500
$DEPENDENCY_PROBE_TIMEOUT_MS = 2000
$PROCESS_STOP_TIMEOUT_SEC = 3

function writeStep([string]$message) {
    Write-Host "`n==> $message" -ForegroundColor Magenta
}

function writeInfo([string]$message) {
    Write-Host "[信息] $message" -ForegroundColor Cyan
}

function writeOk([string]$message) {
    Write-Host "[完成] $message" -ForegroundColor Green
}

function writeWarn([string]$message) {
    Write-Host "[警告] $message" -ForegroundColor Yellow
}

function writeErrorText([string]$message) {
    Write-Host "[错误] $message" -ForegroundColor Red
}

function fail([string]$message) {
    throw [System.InvalidOperationException]::new($message)
}

function quotePsLiteral([string]$value) {
    return "'" + $value.Replace("'", "''") + "'"
}

function convertToPort([object]$value, [string]$label) {
    $port = 0
    if ($null -eq $value -or -not [int]::TryParse([string]$value, [ref]$port)) {
        fail "${label} 端口非法：$value"
    }

    if ($port -lt $MIN_PORT -or $port -gt $MAX_PORT) {
        fail "${label} 端口超出范围（$MIN_PORT-$MAX_PORT）：$value"
    }

    return $port
}

function splitHostPort([string]$text, [string]$label) {
    if ([string]::IsNullOrWhiteSpace($text)) {
        fail "${label} 不能为空。"
    }

    $separatorIndex = $text.LastIndexOf(':')
    if ($separatorIndex -lt 0) {
        fail "${label} 格式非法：$text（应为 host:port 或 :port）"
    }

    $hostPart = $text.Substring(0, $separatorIndex).Trim().Trim('[', ']')
    $portText = $text.Substring($separatorIndex + 1).Trim()
    $port = convertToPort $portText $label
    return [pscustomobject]@{ Host = $hostPart; Port = $port }
}

function formatUrlHost([string]$hostName) {
    if ($hostName.Contains(':') -and -not $hostName.StartsWith('[')) {
        return "[$hostName]"
    }

    return $hostName
}

function testTcpPort([string]$targetHost, [int]$port, [int]$timeoutMs) {
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $asyncResult = $client.BeginConnect($targetHost, $port, $null, $null)
        if (-not $asyncResult.AsyncWaitHandle.WaitOne($timeoutMs, $false)) {
            return $false
        }

        $client.EndConnect($asyncResult)
        return $true
    } catch {
        return $false
    } finally {
        $client.Close()
    }
}

function getListeningProcessId([int]$port) {
    $connection = Get-NetTCPConnection -State Listen -LocalPort $port -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($null -eq $connection) {
        return $null
    }

    return [int]$connection.OwningProcess
}

function assertPortFree([int]$port, [string]$label) {
    $ownerPid = getListeningProcessId $port
    if ($null -eq $ownerPid) {
        return
    }

    $ownerName = '未知进程'
    $ownerProcess = Get-Process -Id $ownerPid -ErrorAction SilentlyContinue
    if ($null -ne $ownerProcess) {
        $ownerName = $ownerProcess.ProcessName
    }

    $message = ("端口 {0} 已被进程 {1}（{2}，PID {3}）占用，{4}无法启动。`n" -f `
        $port, $ownerName, $label, $ownerPid, $label) +
        "请先停止占用进程（taskkill /PID $ownerPid /T /F）或调整端口配置后重试。"
    fail $message
}

function assertRepositoryLayout {
    if (-not (Test-Path -LiteralPath (Join-Path $SERVER_DIR 'go.mod') -PathType Leaf)) {
        fail "未找到 go.mod，请确认脚本位于 go-admin-server 仓库根目录：$SCRIPT_DIR"
    }

    if (-not (Test-Path -LiteralPath $FRONTEND_PACKAGE_JSON -PathType Leaf)) {
        fail '未找到 web\package.json；当前开发前端位于脚本目录下的 web。'
    }
}

function copyExampleConfigToRoot([string]$examplePath, [string]$targetPath) {
    try {
        Copy-Item -LiteralPath $examplePath -Destination $targetPath -ErrorAction Stop
    } catch {
        fail "复制示例配置失败：$($_.Exception.Message)`n源文件：$examplePath`n目标文件：$targetPath"
    }

    writeWarn ("上级工作区目录未找到 config-dev.yaml / config-dev.json，已自动从脚本目录内的示例配置复制一份开发配置：`n" +
        "  源文件：$examplePath`n" +
        "  目标文件：$targetPath`n" +
        '示例配置中的 MySQL、Redis 等连接信息通常需要按本机环境修改，否则后续连通性检查可能失败。')

    return $targetPath
}

function resolveConfigFilePath {
    $yamlPath = Join-Path $WORKSPACE_DIR $DEV_CONFIG_YAML_NAME
    $jsonPath = Join-Path $WORKSPACE_DIR $DEV_CONFIG_JSON_NAME
    $yamlExists = Test-Path -LiteralPath $yamlPath -PathType Leaf
    $jsonExists = Test-Path -LiteralPath $jsonPath -PathType Leaf
    if ($yamlExists -and $jsonExists) {
        writeInfo "同时检测到 config-dev.yaml 与 config-dev.json，按优先级使用 $yamlPath。"
    }

    if ($yamlExists) {
        return $yamlPath
    }

    if ($jsonExists) {
        return $jsonPath
    }

    $exampleJsonPath = Join-Path $SCRIPT_DIR $EXAMPLE_CONFIG_JSON_NAME
    $exampleYamlPath = Join-Path $SCRIPT_DIR $EXAMPLE_CONFIG_YAML_NAME
    $exampleJsonExists = Test-Path -LiteralPath $exampleJsonPath -PathType Leaf
    $exampleYamlExists = Test-Path -LiteralPath $exampleYamlPath -PathType Leaf
    if ($exampleJsonExists) {
        return (copyExampleConfigToRoot $exampleJsonPath $jsonPath)
    }

    if ($exampleYamlExists) {
        return (copyExampleConfigToRoot $exampleYamlPath $yamlPath)
    }

    $message = "未找到后端配置文件，也没有可复制的示例配置。`n" +
        "期望的开发配置路径（工作区根目录 ${WORKSPACE_DIR}）：`n" +
        "  - $yamlPath（优先）`n" +
        "  - $jsonPath`n" +
        "期望的示例配置路径（go-admin-server 仓库目录，即脚本目录）：`n" +
        "  - $exampleJsonPath（优先）`n" +
        "  - $exampleYamlPath`n" +
        '支持 JSON 与 YAML 两种格式，请至少创建其中一个开发配置（字段可参考示例配置或脚本目录内的 config/config.go）。'
    fail $message
}

function removeYamlComment([string]$line) {
    $inSingleQuote = $false
    $inDoubleQuote = $false
    for ($index = 0; $index -lt $line.Length; $index++) {
        $char = $line[$index]
        if ($inDoubleQuote) {
            if ($char -eq '\' -and $index + 1 -lt $line.Length) {
                $index++
                continue
            }

            if ($char -eq '"') {
                $inDoubleQuote = $false
            }

            continue
        }

        if ($inSingleQuote) {
            if ($char -eq "'") {
                if ($index + 1 -lt $line.Length -and $line[$index + 1] -eq "'") {
                    $index++
                    continue
                }

                $inSingleQuote = $false
            }

            continue
        }

        if ($char -eq '"') {
            $inDoubleQuote = $true
            continue
        }

        if ($char -eq "'") {
            $inSingleQuote = $true
            continue
        }

        $hasLeadingSpace = $index -eq 0 -or [char]::IsWhiteSpace($line[$index - 1])
        if ($char -eq '#' -and $hasLeadingSpace) {
            return $line.Substring(0, $index)
        }
    }

    return $line
}

function splitYamlKeyValue([string]$content) {
    $inSingleQuote = $false
    $inDoubleQuote = $false
    for ($index = 0; $index -lt $content.Length; $index++) {
        $char = $content[$index]
        if ($inDoubleQuote) {
            if ($char -eq '\' -and $index + 1 -lt $content.Length) {
                $index++
                continue
            }

            if ($char -eq '"') {
                $inDoubleQuote = $false
            }

            continue
        }

        if ($inSingleQuote) {
            if ($char -eq "'") {
                if ($index + 1 -lt $content.Length -and $content[$index + 1] -eq "'") {
                    $index++
                    continue
                }

                $inSingleQuote = $false
            }

            continue
        }

        if ($char -eq '"') {
            $inDoubleQuote = $true
            continue
        }

        if ($char -eq "'") {
            $inSingleQuote = $true
            continue
        }

        $nextIsBoundary = $index + 1 -eq $content.Length -or [char]::IsWhiteSpace($content[$index + 1])
        if ($char -eq ':' -and $nextIsBoundary) {
            return [pscustomobject]@{
                Key = $content.Substring(0, $index).Trim()
                Value = $content.Substring($index + 1).Trim()
            }
        }
    }

    return $null
}

function convertFromYamlScalar([string]$text, [int]$lineNumber, [string]$configPath) {
    $isDoubleQuoted = $text.Length -ge 2 -and $text.StartsWith('"') -and $text.EndsWith('"')
    if ($isDoubleQuoted) {
        try {
            return (ConvertFrom-Json -InputObject $text)
        } catch {
            fail "YAML 配置解析失败（$configPath 第 $lineNumber 行）：双引号字符串格式非法。"
        }
    }

    $isSingleQuoted = $text.Length -ge 2 -and $text.StartsWith("'") -and $text.EndsWith("'")
    if ($isSingleQuoted) {
        return $text.Substring(1, $text.Length - 2).Replace("''", "'")
    }

    if ($text -eq 'null' -or $text -eq '~') {
        return $null
    }

    if (@('true', 'True', 'TRUE') -contains $text) {
        return $true
    }

    if (@('false', 'False', 'FALSE') -contains $text) {
        return $false
    }

    [long]$integerValue = 0
    if ([long]::TryParse($text, [ref]$integerValue)) {
        return $integerValue
    }

    return $text
}

function convertFromYamlText([string]$text, [string]$configPath) {
    $cleanText = $text.TrimStart([char]0xFEFF)
    $trimmedStart = $cleanText.TrimStart()
    if ($trimmedStart.StartsWith('{')) {
        try {
            return ($cleanText | ConvertFrom-Json)
        } catch {
            # 花括号开头但不是合法 JSON，继续按 YAML 块映射解析。
        }
    }

    $root = @{}
    $contextStack = New-Object 'System.Collections.Generic.List[object]'
    $contextStack.Add([pscustomobject]@{ Indent = -1; Map = $root })
    $lines = $cleanText -split "`r?`n"
    for ($index = 0; $index -lt $lines.Count; $index++) {
        $lineNumber = $index + 1
        $rawLine = $lines[$index]
        $leadingWhitespace = $rawLine -replace '^([ \t]*).*$', '$1'
        if ($leadingWhitespace.Contains("`t")) {
            fail "YAML 配置解析失败（$configPath 第 $lineNumber 行）：不支持 Tab 缩进，请改用空格。"
        }

        $withoutComment = (removeYamlComment $rawLine).TrimEnd()
        $trimmedLine = $withoutComment.Trim()
        if ($trimmedLine.Length -eq 0 -or $trimmedLine -eq '---' -or $trimmedLine -eq '...') {
            continue
        }

        if ($trimmedLine.StartsWith('- ')) {
            fail "YAML 配置解析失败（$configPath 第 $lineNumber 行）：仅支持键值映射，不支持列表。"
        }

        $indent = $withoutComment.Length - $withoutComment.TrimStart(' ').Length
        $content = $withoutComment.Substring($indent)
        $pair = splitYamlKeyValue $content
        if ($null -eq $pair -or [string]::IsNullOrWhiteSpace($pair.Key)) {
            fail "YAML 配置解析失败（$configPath 第 $lineNumber 行）：无法解析 '$content'。"
        }

        while ($contextStack.Count -gt 1 -and $indent -le $contextStack[$contextStack.Count - 1].Indent) {
            $contextStack.RemoveAt($contextStack.Count - 1)
        }

        $parentContext = $contextStack[$contextStack.Count - 1]
        if ($indent -le $parentContext.Indent) {
            fail "YAML 配置解析失败（$configPath 第 $lineNumber 行）：缩进层级不正确。"
        }

        if ($pair.Value.Length -eq 0) {
            $childMap = @{}
            $parentContext.Map[$pair.Key] = $childMap
            $contextStack.Add([pscustomobject]@{ Indent = $indent; Map = $childMap })
            continue
        }

        if ($pair.Value -eq '|' -or $pair.Value -eq '>') {
            fail "YAML 配置解析失败（$configPath 第 $lineNumber 行）：不支持多行块标量（| 或 >）。"
        }

        $parentContext.Map[$pair.Key] = convertFromYamlScalar $pair.Value $lineNumber $configPath
    }

    return $root
}

function readBackendConfig([string]$configPath) {
    $rawText = $null
    try {
        $rawText = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8
    } catch {
        fail "读取后端配置文件失败：$configPath`n$($_.Exception.Message)"
    }

    if ($null -eq $rawText -or $rawText.Trim().Length -eq 0) {
        fail "后端配置文件内容为空：$configPath"
    }

    $extension = [System.IO.Path]::GetExtension($configPath).ToLowerInvariant()
    if ($extension -eq '.json') {
        try {
            $config = $rawText | ConvertFrom-Json
        } catch {
            fail "后端 JSON 配置文件解析失败：$configPath`n$($_.Exception.Message)"
        }
    } else {
        $config = convertFromYamlText $rawText $configPath
    }

    if ($null -eq $config) {
        fail "后端配置文件内容为空：$configPath"
    }

    return $config
}

function parseMysqlSettings($raw) {
    $mysql = $raw.mysql
    $missingMysql = $null -eq $mysql -or
        [string]::IsNullOrWhiteSpace([string]$mysql.host) -or
        [string]::IsNullOrWhiteSpace([string]$mysql.username) -or
        [string]::IsNullOrWhiteSpace([string]$mysql.database)
    if ($missingMysql) {
        fail '配置缺少 MySQL 连接信息（需要 mysql.host、mysql.port、mysql.username、mysql.database）。'
    }

    $mysqlPort = convertToPort $mysql.port 'mysql'
    return [pscustomobject]@{ Host = [string]$mysql.host; Port = $mysqlPort }
}

function parseRedisSettings($redis) {
    if ($null -eq $redis -or -not [bool]$redis.enable) {
        return [pscustomobject]@{ Enabled = $false; Host = ''; Port = 0 }
    }

    $target = splitHostPort ([string]$redis.addr) 'Redis redis.addr'
    return [pscustomobject]@{ Enabled = $true; Host = $target.Host; Port = $target.Port }
}

function parseGrpcSettings($grpc) {
    if ($null -eq $grpc -or -not [bool]$grpc.enable) {
        return [pscustomobject]@{ Enabled = $false; Host = ''; Port = 0; AccessHost = '' }
    }

    $target = splitHostPort ([string]$grpc.addr) 'gRPC grpc.addr'
    $probeHost = $LOCAL_HOST
    if ($WILDCARD_HOSTS -notcontains $target.Host) {
        $probeHost = $target.Host
    }

    return [pscustomobject]@{
        Enabled = $true
        Host = $probeHost
        Port = $target.Port
        AccessHost = formatUrlHost $probeHost
    }
}

function parsePprofSettings($pprof) {
    if ($null -eq $pprof -or -not [bool]$pprof.enable) {
        return [pscustomobject]@{ Enabled = $false; Port = 0 }
    }

    $pprofPort = convertToPort $pprof.port 'pprof'
    return [pscustomobject]@{ Enabled = $true; Port = $pprofPort }
}

function parseBackendSettings([string]$configPath) {
    $raw = readBackendConfig $configPath
    $environment = [string]$raw.environment
    if ($VALID_ENVIRONMENTS -notcontains $environment) {
        fail "配置文件 environment 非法：$environment（可选值：dev、test、prod）。"
    }

    $listen = splitHostPort ([string]$raw.listen) '后端 listen'
    $rawContextPath = ([string]$raw.contextPath).Trim()
    if ([string]::IsNullOrWhiteSpace($rawContextPath)) {
        fail '配置缺少 contextPath（README 约定为 /admin，需与前端 serverContextPath 一致）。'
    }

    $normalizedContextPath = '/' + $rawContextPath.Trim('/')
    $probeHost = $LOCAL_HOST
    if ($WILDCARD_HOSTS -notcontains $listen.Host) {
        $probeHost = $listen.Host
    }

    $mysql = parseMysqlSettings $raw
    $redis = parseRedisSettings $raw.redis
    $grpc = parseGrpcSettings $raw.grpc
    $pprof = parsePprofSettings $raw.pprof
    $configFileName = Split-Path -Leaf $configPath
    return [pscustomobject]@{
        ConfigPath = $configPath
        ConfigFileName = $configFileName
        ConfigRelativePath = '../' + $configFileName
        Environment = $environment
        BackendPort = $listen.Port
        ProbeHost = $probeHost
        AccessHost = formatUrlHost $probeHost
        ContextPath = $normalizedContextPath
        MysqlHost = $mysql.Host
        MysqlPort = $mysql.Port
        RedisEnabled = $redis.Enabled
        RedisHost = $redis.Host
        RedisPort = $redis.Port
        GrpcEnabled = $grpc.Enabled
        GrpcPort = $grpc.Port
        GrpcAccessHost = $grpc.AccessHost
        PprofEnabled = $pprof.Enabled
        PprofPort = $pprof.Port
    }
}

function getRequiredCommand([string]$name, [string]$friendlyName) {
    $command = Get-Command $name -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -eq $command) {
        fail "未找到 ${friendlyName}（命令：$name）。请先安装并确保已加入 PATH。"
    }

    return $command.Source
}

function resolveNpmCommand {
    $command = Get-Command 'npm.cmd' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -eq $command) {
        $command = Get-Command 'npm' -ErrorAction SilentlyContinue | Select-Object -First 1
    }

    if ($null -eq $command) {
        fail '未找到 npm。请安装 Node.js（通常自带 npm）并确保已加入 PATH。'
    }

    return $command.Source
}

function resolveToolchain {
    $goPath = getRequiredCommand 'go' 'Go 工具链'
    $nodePath = getRequiredCommand 'node' 'Node.js'
    $npmPath = resolveNpmCommand

    $goRaw = (& $goPath version 2>&1 | Out-String).Trim()
    if ($LASTEXITCODE -ne 0) {
        fail "Go 不可用：$goRaw"
    }

    $goMatch = [regex]::Match($goRaw, 'go(?<version>\d+\.\d+(?:\.\d+)?)')
    if (-not $goMatch.Success) {
        fail "无法识别 Go 版本：$goRaw"
    }

    $goVersion = [version]$goMatch.Groups['version'].Value
    if ($goVersion -lt $MIN_GO_VERSION) {
        fail "Go 版本过低：当前 $goVersion，需要 >= $MIN_GO_VERSION（go.mod 要求）。"
    }

    $nodeRaw = (& $nodePath --version 2>&1 | Out-String).Trim()
    if ($LASTEXITCODE -ne 0) {
        fail "Node.js 不可用：$nodeRaw"
    }

    $nodeMatch = [regex]::Match($nodeRaw, '^v?(?<major>\d+)')
    if (-not $nodeMatch.Success) {
        fail "无法识别 Node.js 版本：$nodeRaw"
    }

    $nodeMajor = [int]$nodeMatch.Groups['major'].Value
    if ($nodeMajor -lt $MIN_NODE_MAJOR) {
        fail "Node.js 版本过低：当前 $nodeRaw，需要 >= v$MIN_NODE_MAJOR。"
    }

    $npmRaw = (& $npmPath --version 2>&1 | Out-String).Trim()
    if ($LASTEXITCODE -ne 0) {
        fail "npm 不可用：$npmRaw"
    }

    $nodeVersion = $nodeRaw.TrimStart('v')
    writeInfo "工具链检查通过：Go $goVersion，Node $nodeVersion，npm $npmRaw"
    return [pscustomobject]@{ GoPath = $goPath; NodePath = $nodePath; NpmPath = $npmPath }
}

function warnOnFrontendMismatch($settings) {
    if ($settings.BackendPort -ne $VITE_PROXY_PORT) {
        $message = ("后端 listen 端口为 {0}，但前端 Vite 代理固定指向 127.0.0.1:{1}（web/vite.config.js）；" +
            '前端接口请求可能无法到达后端，请同步调整。') -f $settings.BackendPort, $VITE_PROXY_PORT
        writeWarn $message
    }

    if ($settings.ContextPath -ne $EXPECTED_CONTEXT_PATH) {
        $message = ("后端 contextPath 为 {0}，但前端 serverContextPath 与 Vite 代理固定为 {1}" +
            '（web/src/config.js）；接口请求可能 404，请同步调整。') -f $settings.ContextPath, $EXPECTED_CONTEXT_PATH
        writeWarn $message
    }
}

function assertPortsAvailable($settings) {
    if ($settings.BackendPort -eq $FRONTEND_PORT) {
        fail "后端 listen 端口与前端 Vite 端口冲突（均为 $FRONTEND_PORT），请修改配置或 vite.config.js。"
    }

    assertPortFree $FRONTEND_PORT '前端 Vite（vite.config.js）'
    assertPortFree $settings.BackendPort '后端 HTTP 服务（listen）'
    if ($settings.GrpcEnabled) {
        assertPortFree $settings.GrpcPort '后端 gRPC 服务（grpc.addr）'
    }

    if ($settings.PprofEnabled) {
        assertPortFree $settings.PprofPort '后端 pprof 服务（pprof.port）'
    }

    writeInfo '端口检查通过：后端、前端及已启用服务端口均空闲。'
}

function assertDependencies($settings) {
    $mysqlLabel = "$($settings.MysqlHost):$($settings.MysqlPort)"
    if (-not (testTcpPort -targetHost $settings.MysqlHost -port $settings.MysqlPort `
                -timeoutMs $DEPENDENCY_PROBE_TIMEOUT_MS)) {
        $message = "无法连接 MySQL（$mysqlLabel）。`n" +
            "请确认：`n" +
            "  1. 已启动 MySQL 8.x，且地址、端口、账号、密码、库名与配置文件一致；`n" +
            "  2. 数据库已创建（示例库名 ml_admin）；首次建表请把 mysql.autoMigrate 设为 true 启动一次；`n" +
            '  3. 仓库内 go-admin-server/docker-compose.yml 为空文件，脚本无法自动拉起 MySQL。'
        fail $message
    }

    writeInfo "MySQL 可连接：$mysqlLabel"

    if (-not $settings.RedisEnabled) {
        return
    }

    $redisLabel = "$($settings.RedisHost):$($settings.RedisPort)"
    if (-not (testTcpPort -targetHost $settings.RedisHost -port $settings.RedisPort `
                -timeoutMs $DEPENDENCY_PROBE_TIMEOUT_MS)) {
        $message = "Redis 已启用（redis.enable=true），但无法连接 $redisLabel。`n" +
            '请启动 Redis，或将配置中的 redis.enable 设为 false（核心功能不依赖 Redis）。'
        fail $message
    }

    writeInfo "Redis 可连接：$redisLabel"
}

function ensureFrontendDependencies([string]$npmPath, [bool]$installIfMissing) {
    if (Test-Path -LiteralPath $FRONTEND_VITE_BIN -PathType Leaf) {
        writeInfo '前端依赖已就绪（go-admin-server\web\node_modules 已存在）。'
        return $true
    }

    if (-not $installIfMissing) {
        writeWarn '前端依赖未安装；正常启动时会自动在 go-admin-server\web 执行 npm ci。'
        return $false
    }

    writeInfo '前端依赖未安装，正在 go-admin-server\web 执行 npm ci（首次可能需要几分钟）...'
    Push-Location -LiteralPath $FRONTEND_DIR
    try {
        & $npmPath ci --no-audit --no-fund
        $installExitCode = $LASTEXITCODE
    } finally {
        Pop-Location
    }

    if ($installExitCode -ne 0) {
        fail "前端依赖安装失败（npm ci 退出码 $installExitCode）。请检查网络后，在 web 目录手动执行 npm ci。"
    }

    writeOk '前端依赖安装完成。'
    return $true
}

function invokePreflight([bool]$installDeps) {
    writeStep '启动前检查'
    assertRepositoryLayout
    $configPath = resolveConfigFilePath
    $settings = parseBackendSettings $configPath
    writeInfo "后端配置文件：$configPath（传给后端的 -c 参数：$($settings.ConfigRelativePath)）"
    $listenInfo = "后端监听：端口 $($settings.BackendPort)，contextPath $($settings.ContextPath)" +
        "，environment $($settings.Environment)"
    writeInfo $listenInfo
    $toolchain = resolveToolchain
    warnOnFrontendMismatch $settings
    assertPortsAvailable $settings
    assertDependencies $settings
    $frontendDepsReady = ensureFrontendDependencies $toolchain.NpmPath $installDeps
    writeOk '启动前检查通过。'
    return [pscustomobject]@{
        Settings = $settings
        Toolchain = $toolchain
        FrontendDepsReady = $frontendDepsReady
    }
}

function buildBackendWrapperScript($context) {
    $template = @'
$ErrorActionPreference = 'Continue'
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
$ansiPattern = "$([char]27)\[[0-9;]*m"
Set-Location -LiteralPath {SERVER_DIR}
& {GO_EXE} run . server -c {CONFIG_RELATIVE_PATH} 2>&1 | ForEach-Object {
    $line = "$_" -replace $ansiPattern, ''
    [Console]::Out.WriteLine({PREFIX} + $line)
}
exit $LASTEXITCODE
'@
    $scriptText = $template.Replace('{SERVER_DIR}', (quotePsLiteral $SERVER_DIR))
    $scriptText = $scriptText.Replace('{GO_EXE}', (quotePsLiteral $context.Toolchain.GoPath))
    $relativeConfig = quotePsLiteral $context.Settings.ConfigRelativePath
    $scriptText = $scriptText.Replace('{CONFIG_RELATIVE_PATH}', $relativeConfig)
    return $scriptText.Replace('{PREFIX}', (quotePsLiteral $BACKEND_LOG_PREFIX))
}

function buildFrontendWrapperScript($context) {
    $template = @'
$ErrorActionPreference = 'Continue'
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
$env:NO_COLOR = '1'
$ansiPattern = "$([char]27)\[[0-9;]*m"
Set-Location -LiteralPath {FRONTEND_DIR}
& {NPM_PATH} run dev 2>&1 | ForEach-Object {
    $line = "$_" -replace $ansiPattern, ''
    [Console]::Out.WriteLine({PREFIX} + $line)
}
exit $LASTEXITCODE
'@
    $scriptText = $template.Replace('{FRONTEND_DIR}', (quotePsLiteral $FRONTEND_DIR))
    $scriptText = $scriptText.Replace('{NPM_PATH}', (quotePsLiteral $context.Toolchain.NpmPath))
    return $scriptText.Replace('{PREFIX}', (quotePsLiteral $FRONTEND_LOG_PREFIX))
}

function startLoggedProcess([string]$wrapperScript, [string]$name) {
    $powershellExe = Join-Path $PSHOME 'powershell.exe'
    if (-not (Test-Path -LiteralPath $powershellExe -PathType Leaf)) {
        $powershellExe = Join-Path $PSHOME 'pwsh.exe'
    }

    if (-not (Test-Path -LiteralPath $powershellExe -PathType Leaf)) {
        fail "未找到 PowerShell 可执行文件，无法启动${name}。"
    }

    $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($wrapperScript))
    $arguments = @('-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', $encoded)
    try {
        $process = Start-Process -FilePath $powershellExe -ArgumentList $arguments -PassThru -NoNewWindow
        $null = $process.Handle
        return $process
    } catch {
        fail "${name}进程启动失败：$($_.Exception.Message)"
    }
}

function waitForService([object]$process, [int]$port, [string]$probeHost, [int]$timeoutSec) {
    $deadline = (Get-Date).AddSeconds($timeoutSec)
    while ((Get-Date) -lt $deadline) {
        $process.Refresh()
        if ($process.HasExited) {
            return 'exited'
        }

        if (testTcpPort -targetHost $probeHost -port $port -timeoutMs $PORT_PROBE_TIMEOUT_MS) {
            return 'ready'
        }

        Start-Sleep -Milliseconds $PROCESS_POLL_INTERVAL_MS
    }

    return 'timeout'
}

function getBackendStartError([string]$state, $process, $settings) {
    if ($state -eq 'exited') {
        $message = ("后端启动失败：进程提前退出（退出码 {0}）。`n" -f $process.ExitCode) +
            '请查看上方 [backend] 日志；常见原因是 MySQL 账号/密码/库名不匹配，或尚未建表' +
            '（首次使用请将 mysql.autoMigrate 设为 true 并导入 ml_admin.sql）。'
        return $message
    }

    $message = "后端在 $BACKEND_START_TIMEOUT_SEC 秒内未监听端口 $($settings.BackendPort)" +
        '（首次 go run 需编译依赖）。请查看上方 [backend] 日志后重试。'
    return $message
}

function getFrontendStartError([string]$state, $process) {
    if ($state -eq 'exited') {
        $message = ("前端启动失败：进程提前退出（退出码 {0}）。`n" -f $process.ExitCode) +
            '请查看上方 [frontend] 日志（常见原因：Vite 依赖缺失或 Node.js 版本不兼容）。'
        return $message
    }

    $message = "前端在 $FRONTEND_START_TIMEOUT_SEC 秒内未监听端口 $FRONTEND_PORT，请查看上方 [frontend] 日志后重试。"
    return $message
}

function watchDevProcesses($backendProcess, $frontendProcess) {
    while ($true) {
        $backendProcess.Refresh()
        $frontendProcess.Refresh()
        if ($backendProcess.HasExited) {
            writeWarn "后端进程已退出（退出码 $($backendProcess.ExitCode)），正在停止前端..."
            return $backendProcess.ExitCode
        }

        if ($frontendProcess.HasExited) {
            writeWarn "前端进程已退出（退出码 $($frontendProcess.ExitCode)），正在停止后端..."
            return $frontendProcess.ExitCode
        }

        Start-Sleep -Milliseconds $PROCESS_POLL_INTERVAL_MS
    }

    return 0
}

function stopProcessTree($process, [string]$name) {
    if ($null -eq $process) {
        return
    }

    try {
        $process.Refresh()
        if ($process.HasExited) {
            return
        }

        writeInfo "正在停止${name}（PID $($process.Id)），最多等待 $PROCESS_STOP_TIMEOUT_SEC 秒..."
        $stopWaitMs = $PROCESS_STOP_TIMEOUT_SEC * $MS_PER_SECOND
        if ($process.WaitForExit($stopWaitMs)) {
            return
        }

        writeWarn "${name}未在限定时间内退出，正在结束进程树（taskkill /T /F）。"
        & taskkill.exe /PID $process.Id /T /F 2>&1 | Out-Null
    } catch {
        writeWarn "停止${name}时出现异常，已忽略：$($_.Exception.Message)"
    }
}

function showAccessInfo($settings, [string]$title) {
    $backendBaseUrl = "http://$($settings.AccessHost):$($settings.BackendPort)"
    $frontendUrl = "http://${FRONTEND_ACCESS_HOST}:$FRONTEND_PORT/"
    Write-Host ''
    Write-Host "================ $title ================" -ForegroundColor Green
    Write-Host "  前端开发地址（Vite）: $frontendUrl"
    Write-Host "  后端 API 地址        : $backendBaseUrl$($settings.ContextPath)"
    Write-Host "  Swagger 接口文档     : $backendBaseUrl$($settings.ContextPath)/swagger/index.html"
    if ($settings.GrpcEnabled) {
        Write-Host "  gRPC 地址            : $($settings.GrpcAccessHost):$($settings.GrpcPort)"
    }

    if ($settings.PprofEnabled) {
        Write-Host "  pprof 地址           : http://${LOCAL_HOST}:$($settings.PprofPort)/debug/pprof/"
    }

    Write-Host '  初始账号             : root@example.com / 123456（首次启动自动创建）'
    Write-Host '============================================================' -ForegroundColor Green
}

function startAndWatch($context) {
    $settings = $context.Settings
    $backendProcess = $null
    $frontendProcess = $null
    $exitCode = 0
    try {
        writeStep "启动后端（go run . server -c $($settings.ConfigRelativePath)）"
        $backendScript = buildBackendWrapperScript $context
        $backendProcess = startLoggedProcess $backendScript '后端'
        $backendWaitArgs = @{
            process = $backendProcess
            port = $settings.BackendPort
            probeHost = $settings.ProbeHost
            timeoutSec = $BACKEND_START_TIMEOUT_SEC
        }
        $backendState = waitForService @backendWaitArgs
        if ($backendState -ne 'ready') {
            fail (getBackendStartError $backendState $backendProcess $settings)
        }

        $backendApiUrl = "http://$($settings.AccessHost):$($settings.BackendPort)$($settings.ContextPath)"
        writeOk "后端已就绪：$backendApiUrl"

        writeStep '启动前端（npm run dev）'
        $frontendScript = buildFrontendWrapperScript $context
        $frontendProcess = startLoggedProcess $frontendScript '前端'
        $frontendWaitArgs = @{
            process = $frontendProcess
            port = $FRONTEND_PORT
            probeHost = $LOCAL_HOST
            timeoutSec = $FRONTEND_START_TIMEOUT_SEC
        }
        $frontendState = waitForService @frontendWaitArgs
        if ($frontendState -ne 'ready') {
            fail (getFrontendStartError $frontendState $frontendProcess)
        }

        writeOk "前端已就绪：http://${FRONTEND_ACCESS_HOST}:$FRONTEND_PORT/"
        showAccessInfo $settings '启动成功，访问地址如下'
        Write-Host '按 Ctrl+C 可同时停止前后端进程。' -ForegroundColor Yellow
        $exitCode = watchDevProcesses $backendProcess $frontendProcess
    } finally {
        stopProcessTree $frontendProcess '前端'
        stopProcessTree $backendProcess '后端'
    }

    return $exitCode
}

function invokeMain {
    writeStep 'go-admin 本地开发一键启动'
    writeInfo "后端仓库目录（脚本目录）：$SCRIPT_DIR"
    writeInfo "工作区目录（配置查找位置）：$WORKSPACE_DIR"
    writeInfo '前端目录：脚本目录下的 web（工作区根目录 go-admin-web 为合并前旧快照，不参与启动）'
    $installDeps = -not [bool]$CheckOnly
    $context = invokePreflight -installDeps $installDeps
    if ($CheckOnly) {
        showAccessInfo $context.Settings '启动后可访问地址'
        writeInfo '当前为 -CheckOnly 模式：未安装依赖，也未启动任何进程。'
        return 0
    }

    return startAndWatch $context
}

$exitCode = 1
try {
    $exitCode = invokeMain
} catch {
    if ($_.Exception -is [System.Management.Automation.PipelineStoppedException]) {
        $exitCode = 130
    } else {
        writeErrorText $_.Exception.Message
        $exitCode = 1
    }
}

exit $exitCode
