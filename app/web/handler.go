package web

import (
	"io/fs"
	"mime"
	"net/http"
	"path"
	"strings"

	"github.com/MarchGe/go-admin-server/app/common/R"
	"github.com/MarchGe/go-admin-server/app/common/constant"
	"github.com/gin-gonic/gin"
)

const (
	distRootDir         = "dist"
	indexFileName       = "index.html"
	assetsPathPrefix    = distRootDir + "/assets/"
	htmlContentType     = "text/html; charset=utf-8"
	noCacheValue        = "no-cache"
	immutableCacheValue = "public, max-age=31536000, immutable"
	apiNotFoundMessage  = "接口不存在"
	indexMissingMessage = "前端资源缺失，请先执行 cd web && npm ci && npm run build"
)

var extraContentTypes = map[string]string{
	".ico":   "image/x-icon",
	".woff":  "font/woff",
	".woff2": "font/woff2",
	".ttf":   "font/ttf",
	".map":   "application/json",
}

// RegisterWebUI 挂载嵌入式前端资源：非 API 前缀返回静态文件或 SPA 入口，API 前缀下未知路径返回 JSON 404。
func RegisterWebUI(engine *gin.Engine, contextPath string) {
	apiPrefix := normalizeContextPath(contextPath)
	engine.NoRoute(func(c *gin.Context) {
		requestPath := c.Request.URL.Path
		if isApiPath(requestPath, apiPrefix) {
			writeApiNotFound(c)
			return
		}

		serveWebResource(c, requestPath)
	})
}

func normalizeContextPath(contextPath string) string {
	trimmed := strings.Trim(strings.TrimSpace(contextPath), "/")
	if trimmed == "" {
		return ""
	}

	return "/" + trimmed
}

func isApiPath(requestPath string, apiPrefix string) bool {
	if apiPrefix == "" {
		return true
	}

	return requestPath == apiPrefix || strings.HasPrefix(requestPath, apiPrefix+"/")
}

func writeApiNotFound(c *gin.Context) {
	c.AbortWithStatusJSON(http.StatusNotFound, R.Result{
		RequestId: c.GetString(constant.RequestId),
		Code:      http.StatusNotFound,
		Message:   apiNotFoundMessage,
	})
}

func serveWebResource(c *gin.Context, requestPath string) {
	filePath, valid := resolveStaticPath(requestPath)
	if valid {
		data, err := distFS.ReadFile(filePath)
		if err == nil {
			writeStaticFile(c, filePath, data)
			return
		}
	}

	writeIndexFile(c)
}

func resolveStaticPath(requestPath string) (string, bool) {
	cleaned := path.Clean("/" + requestPath)
	if cleaned == "/" {
		return path.Join(distRootDir, indexFileName), true
	}

	relativePath := strings.TrimPrefix(cleaned, "/")
	if !fs.ValidPath(relativePath) {
		return "", false
	}

	return path.Join(distRootDir, relativePath), true
}

func writeStaticFile(c *gin.Context, filePath string, data []byte) {
	c.Header("Cache-Control", cacheControlValue(filePath))
	c.Data(http.StatusOK, contentTypeOf(filePath, data), data)
}

func cacheControlValue(filePath string) string {
	if strings.HasPrefix(filePath, assetsPathPrefix) {
		return immutableCacheValue
	}

	return noCacheValue
}

func contentTypeOf(filePath string, data []byte) string {
	ext := path.Ext(filePath)
	if contentType := lookupContentType(ext); contentType != "" {
		return contentType
	}

	return http.DetectContentType(data)
}

func lookupContentType(ext string) string {
	if ext == "" {
		return ""
	}

	if contentType := mime.TypeByExtension(ext); contentType != "" {
		return contentType
	}

	return extraContentTypes[ext]
}

func writeIndexFile(c *gin.Context) {
	data, err := distFS.ReadFile(path.Join(distRootDir, indexFileName))
	if err != nil {
		c.AbortWithStatusJSON(http.StatusInternalServerError, R.Result{
			RequestId: c.GetString(constant.RequestId),
			Code:      http.StatusInternalServerError,
			Message:   indexMissingMessage,
		})
		return
	}

	c.Header("Cache-Control", noCacheValue)
	c.Data(http.StatusOK, htmlContentType, data)
}
