package middleware

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/MarchGe/go-admin-server/app/common/R"
	"github.com/MarchGe/go-admin-server/app/web"
	"github.com/MarchGe/go-admin-server/config"
	"github.com/gin-gonic/gin"
)

const (
	testAuthKey   = "12345678901234567890123456789012"
	testSecretKey = "1234567890123456"
	testApiPrefix = "/admin"
)

func setupTestEngine() *gin.Engine {
	gin.SetMode(gin.TestMode)
	config.Setup(&config.Config{
		Environment: config.TEST,
		ContextPath: testApiPrefix,
		Cookie: config.CookieConfig{
			AuthenticationKey: testAuthKey,
			SecretKey:         testSecretKey,
			Path:              "/",
			MaxAge:            3600,
		},
	})
	Initialize(testApiPrefix)

	engine := gin.New()
	engine.Use(GlobalErrHandler())
	engine.Use(SetRequestId())
	engine.Use(SetSession(&config.GetConfig().Cookie))
	engine.Use(AuthenticationHandler())

	api := engine.Group(testApiPrefix)
	api.GET("/user/list", func(c *gin.Context) {
		R.Success(c, "ok")
	})
	api.POST("/auth/login", func(c *gin.Context) {
		R.Success(c, "login")
	})
	api.GET("/terminal/ws", func(c *gin.Context) {
		R.Success(c, "ws")
	})
	api.GET("/swagger/*any", func(c *gin.Context) {
		R.Success(c, "swagger")
	})

	web.RegisterWebUI(engine, testApiPrefix)
	return engine
}

func requestEngine(engine *gin.Engine, method string, target string) *httptest.ResponseRecorder {
	recorder := httptest.NewRecorder()
	request := httptest.NewRequest(method, target, nil)
	engine.ServeHTTP(recorder, request)
	return recorder
}

func decodeResult(t *testing.T, recorder *httptest.ResponseRecorder) R.Result {
	t.Helper()
	var result R.Result
	if err := json.Unmarshal(recorder.Body.Bytes(), &result); err != nil {
		t.Fatalf("unmarshal result: %v, body=%q", err, recorder.Body.String())
	}

	return result
}

func TestPageWithoutSessionIsNotUnauthorized(t *testing.T) {
	engine := setupTestEngine()
	recorder := requestEngine(engine, http.MethodGet, "/")
	if recorder.Code != http.StatusOK {
		t.Fatalf("status = %d, want 200", recorder.Code)
	}

	if !strings.Contains(recorder.Body.String(), "<html") {
		t.Fatalf("root body is not html: %q", recorder.Body.String())
	}
}

func TestProtectedApiWithoutSessionReturns401Result(t *testing.T) {
	engine := setupTestEngine()
	recorder := requestEngine(engine, http.MethodGet, "/admin/user/list")
	result := decodeResult(t, recorder)
	if result.Code != http.StatusUnauthorized {
		t.Fatalf("result.code = %d, want 401", result.Code)
	}
}

func TestUnknownApiPathReturnsJson404WithoutSession(t *testing.T) {
	engine := setupTestEngine()
	recorder := requestEngine(engine, http.MethodGet, "/admin/nonexistent")
	if recorder.Code != http.StatusNotFound {
		t.Fatalf("status = %d, want 404", recorder.Code)
	}

	result := decodeResult(t, recorder)
	if result.Code != http.StatusNotFound {
		t.Fatalf("result.code = %d, want 404", result.Code)
	}

	if strings.Contains(recorder.Body.String(), "<html") {
		t.Fatalf("body must not be html: %q", recorder.Body.String())
	}
}

func TestLoginPathIsIgnoredByAuthentication(t *testing.T) {
	engine := setupTestEngine()
	recorder := requestEngine(engine, http.MethodPost, "/admin/auth/login")
	result := decodeResult(t, recorder)
	if result.Code != http.StatusOK {
		t.Fatalf("result.code = %d, want 200", result.Code)
	}
}

func TestSwaggerPathIsIgnoredByAuthentication(t *testing.T) {
	engine := setupTestEngine()
	recorder := requestEngine(engine, http.MethodGet, "/admin/swagger/index.html")
	result := decodeResult(t, recorder)
	if result.Code != http.StatusOK {
		t.Fatalf("result.code = %d, want 200", result.Code)
	}
}

func TestWebsocketWithoutSessionReturnsHttp401(t *testing.T) {
	engine := setupTestEngine()
	recorder := requestEngine(engine, http.MethodGet, "/admin/terminal/ws")
	if recorder.Code != http.StatusUnauthorized {
		t.Fatalf("status = %d, want 401", recorder.Code)
	}

	if header := recorder.Header().Get("Content-Type"); strings.Contains(header, "application/json") {
		t.Fatalf("ws unauthorized must not be json result, content-type=%q", header)
	}
}

func TestApiPrefixBoundary(t *testing.T) {
	setupTestEngine()
	if !isApiRequest("/admin") || !isApiRequest("/admin/user/list") {
		t.Fatalf("paths under contextPath must be api requests")
	}

	if isApiRequest("/administrator") || isApiRequest("/login") {
		t.Fatalf("paths outside contextPath must not be api requests")
	}
}
