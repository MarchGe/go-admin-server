package middleware

import (
	"fmt"
	"github.com/MarchGe/go-admin-server/app/common/R"
	"github.com/MarchGe/go-admin-server/app/common/constant"
	"github.com/MarchGe/go-admin-server/app/common/utils"
	"github.com/MarchGe/go-admin-server/config"
	"github.com/gin-contrib/sessions"
	"github.com/gin-gonic/gin"
	"github.com/gobwas/glob"
	"net/http"
	"path"
	"strconv"
	"strings"
	"time"
)

const (
	websocketTokenValidMillis = 15 * 1000
	unauthorizedMessage       = "授权无效，请重新登录！"
)

var ignorePatterns []string
var websocketPatterns []string
var apiContextPath string

func Initialize(contextPath string) {
	apiContextPath = normalizeContextPath(contextPath)
	ignorePatterns = []string{
		contextPath + "/auth/login",
		contextPath + "/swagger/**",
	}

	websocketPatterns = []string{
		contextPath + "/terminal/ws",
		contextPath + "/terminal/ws/ssh/*",
	}

	initDebugPatterns(contextPath)
}

func normalizeContextPath(contextPath string) string {
	trimmed := strings.Trim(strings.TrimSpace(contextPath), "/")
	if trimmed == "" {
		return ""
	}

	return "/" + trimmed
}

// isApiRequest 判断请求是否位于 API 前缀（contextPath）之下；前缀之外的页面与静态资源不纳入认证。
func isApiRequest(requestPath string) bool {
	if apiContextPath == "" {
		return true
	}

	return requestPath == apiContextPath || strings.HasPrefix(requestPath, apiContextPath+"/")
}

func AuthenticationHandler() gin.HandlerFunc {
	return func(c *gin.Context) {
		requestPath := c.Request.URL.Path
		// FullPath 为空说明未命中任何注册路由，交由 NoRoute 处理（API 前缀下返回 JSON 404，不经过认证）
		if !isApiRequest(requestPath) || c.FullPath() == "" || ignored(requestPath) {
			c.Next()
			return
		}

		isWs := isWebsocket(requestPath)
		if isWs {
			applyWebsocketToken(c)
		}

		session := sessions.DefaultMany(c, constant.LoginSession)
		userId := session.Get(constant.SessionUserId)
		if userId == nil {
			abortUnauthorized(c, isWs)
			return
		}

		c.Set(constant.SessionUserId, userId)
		c.Set(constant.IsRootUser, session.Get(constant.IsRootUser))
		c.Next()
	}
}

func applyWebsocketToken(c *gin.Context) {
	token := c.Query("token")
	decryptToken, err := utils.DecryptString(config.GetConfig().Cookie.SecretKey, token, "")
	if err != nil {
		return
	}

	index := strings.LastIndex(decryptToken, "$")
	if index == -1 {
		return
	}

	loginToken, timestampStr := decryptToken[:index], decryptToken[index+1:]
	timestamp, _ := strconv.Atoi(timestampStr)
	if time.Now().UnixMilli()-int64(timestamp) < websocketTokenValidMillis {
		c.Request.AddCookie(&http.Cookie{
			Name:  constant.LoginSession,
			Value: loginToken,
		})
	}
}

func abortUnauthorized(c *gin.Context, isWs bool) {
	if isWs {
		c.AbortWithStatus(http.StatusUnauthorized)
		return
	}

	R.Fail(c, unauthorizedMessage, http.StatusUnauthorized)
}

func ignored(requestPath string) bool {
	for _, pattern := range ignorePatterns {
		g, err := glob.Compile(pattern, '/')
		if err != nil {
			panic(fmt.Errorf("pattern '%s' compile error: %w", pattern, err))
		}

		if g.Match(path.Clean(requestPath)) {
			return true
		}
	}
	return false
}

func isWebsocket(requestPath string) bool {
	for _, pattern := range websocketPatterns {
		g, err := glob.Compile(pattern, '/')
		if err != nil {
			panic(fmt.Errorf("pattern '%s' compile error: %w", pattern, err))
		}
		if g.Match(path.Clean(requestPath)) {
			return true
		}
	}

	return false
}
