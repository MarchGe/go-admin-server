package web

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/MarchGe/go-admin-server/app/common/R"
	"github.com/gin-gonic/gin"
)

const testContextPath = "/admin"

func newTestEngine(contextPath string) *gin.Engine {
	gin.SetMode(gin.TestMode)
	engine := gin.New()
	RegisterWebUI(engine, contextPath)
	return engine
}

func performRequest(engine *gin.Engine, method string, target string) *httptest.ResponseRecorder {
	recorder := httptest.NewRecorder()
	request := httptest.NewRequest(method, target, nil)
	engine.ServeHTTP(recorder, request)
	return recorder
}

func TestRootReturnsIndexWithNoCache(t *testing.T) {
	recorder := performRequest(newTestEngine(testContextPath), http.MethodGet, "/")
	if recorder.Code != http.StatusOK {
		t.Fatalf("status = %d, want 200", recorder.Code)
	}

	if contentType := recorder.Header().Get("Content-Type"); !strings.HasPrefix(contentType, "text/html") {
		t.Fatalf("content-type = %q, want text/html", contentType)
	}

	if cacheControl := recorder.Header().Get("Cache-Control"); cacheControl != noCacheValue {
		t.Fatalf("cache-control = %q, want %q", cacheControl, noCacheValue)
	}

	if body := recorder.Body.String(); !strings.Contains(body, "<html") {
		t.Fatalf("body is not html: %q", body)
	}
}

func TestFrontendRouteFallsBackToIndex(t *testing.T) {
	recorder := performRequest(newTestEngine(testContextPath), http.MethodGet, "/login")
	if recorder.Code != http.StatusOK {
		t.Fatalf("status = %d, want 200", recorder.Code)
	}

	if contentType := recorder.Header().Get("Content-Type"); !strings.HasPrefix(contentType, "text/html") {
		t.Fatalf("content-type = %q, want text/html", contentType)
	}

	if cacheControl := recorder.Header().Get("Cache-Control"); cacheControl != noCacheValue {
		t.Fatalf("cache-control = %q, want %q", cacheControl, noCacheValue)
	}

	if body := recorder.Body.String(); !strings.Contains(body, "<html") {
		t.Fatalf("body is not html: %q", body)
	}
}

func TestApiUnknownPathReturnsJson404(t *testing.T) {
	recorder := performRequest(newTestEngine(testContextPath), http.MethodGet, "/admin/nonexistent")
	if recorder.Code != http.StatusNotFound {
		t.Fatalf("status = %d, want 404", recorder.Code)
	}

	if contentType := recorder.Header().Get("Content-Type"); !strings.HasPrefix(contentType, "application/json") {
		t.Fatalf("content-type = %q, want application/json", contentType)
	}

	var result R.Result
	if err := json.Unmarshal(recorder.Body.Bytes(), &result); err != nil {
		t.Fatalf("unmarshal result: %v", err)
	}

	if result.Code != http.StatusNotFound {
		t.Fatalf("result.code = %d, want 404", result.Code)
	}

	if strings.Contains(recorder.Body.String(), "<html") {
		t.Fatalf("api 404 body must not be html: %q", recorder.Body.String())
	}
}

func TestPrefixMatchingRespectsPathBoundary(t *testing.T) {
	recorder := performRequest(newTestEngine(testContextPath), http.MethodGet, "/administrator")
	if recorder.Code != http.StatusOK {
		t.Fatalf("status = %d, want 200", recorder.Code)
	}

	if contentType := recorder.Header().Get("Content-Type"); !strings.HasPrefix(contentType, "text/html") {
		t.Fatalf("content-type = %q, want text/html", contentType)
	}
}

func TestNormalizeContextPath(t *testing.T) {
	cases := map[string]string{
		"/admin":   "/admin",
		"/admin/":  "/admin",
		"admin":    "/admin",
		"/":        "",
		"":         "",
		" /admin ": "/admin",
	}
	for raw, want := range cases {
		if got := normalizeContextPath(raw); got != want {
			t.Fatalf("normalizeContextPath(%q) = %q, want %q", raw, got, want)
		}
	}
}

func TestResolveStaticPath(t *testing.T) {
	cases := map[string]string{
		"/":                       "dist/index.html",
		"/index.html":             "dist/index.html",
		"/assets/index-abc123.js": "dist/assets/index-abc123.js",
		"/favicon.ico":            "dist/favicon.ico",
		"/login":                  "dist/login",
	}
	for requestPath, want := range cases {
		got, valid := resolveStaticPath(requestPath)
		if !valid || got != want {
			t.Fatalf("resolveStaticPath(%q) = (%q, %v), want (%q, true)", requestPath, got, valid, want)
		}
	}
}

func TestCacheControlValue(t *testing.T) {
	if got := cacheControlValue("dist/assets/index-abc123.js"); got != immutableCacheValue {
		t.Fatalf("assets cache-control = %q, want %q", got, immutableCacheValue)
	}

	if got := cacheControlValue("dist/index.html"); got != noCacheValue {
		t.Fatalf("index cache-control = %q, want %q", got, noCacheValue)
	}

	if got := cacheControlValue("dist/favicon.ico"); got != noCacheValue {
		t.Fatalf("favicon cache-control = %q, want %q", got, noCacheValue)
	}
}
