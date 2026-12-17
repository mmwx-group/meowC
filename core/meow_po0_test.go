package main

import (
	"crypto/x509"
	"encoding/json"
	"fmt"
	"net"
	"net/http"
	"net/http/httptest"
	"slices"
	"strings"
	"sync"
	"testing"

	"github.com/metacubex/mihomo/component/resolver"
)

func TestMeowPanelFirewallReport(t *testing.T) {
	// The app enables IPv6 in the applied configuration by default.
	prior := resolver.DisableIPv6
	resolver.DisableIPv6 = false
	t.Cleanup(func() { resolver.DisableIPv6 = prior })

	for _, tc := range []struct {
		name, address string
		want          [2]int
	}{
		{"IPv4", "127.0.0.1:0", [2]int{http.StatusTemporaryRedirect, 0}},
		{"IPv6", "[::1]:0", [2]int{0, http.StatusTemporaryRedirect}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			listener, err := net.Listen("tcp", tc.address)
			if err != nil {
				if tc.name == "IPv6" {
					t.Skipf("IPv6 not available: %v", err)
				}
				t.Fatal(err)
			}
			const route = "/api/fw/fixture/add"
			server := httptest.NewUnstartedServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				if r.Method != http.MethodPost || r.URL.Path != route || r.ContentLength != 0 {
					t.Errorf("unexpected request: %s %s (%d bytes)", r.Method, r.URL.Path, r.ContentLength)
					w.WriteHeader(http.StatusBadRequest)
					return
				}
				w.Header().Set("Location", "/elsewhere")
				w.WriteHeader(http.StatusTemporaryRedirect)
			}))
			if err := server.Listener.Close(); err != nil {
				t.Fatal(err)
			}
			server.Listener = listener
			server.Start()
			defer server.Close()

			if got := meowPanelFirewallReport(server.URL + route); got != tc.want {
				t.Errorf("status codes = %v, want %v", got, tc.want)
			}
		})
	}
}

func TestMeowPanelFirewallReportChecksCertificate(t *testing.T) {
	server := httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		t.Error("unexpected POST through an untrusted certificate")
	}))
	defer server.Close()
	if got := meowPanelFirewallReport(server.URL + "/api/fw/fixture/add"); got != ([2]int{}) {
		t.Errorf("status codes = %v, want both connections rejected", got)
	}
}

// 日志里的上报地址 / url.Error 只留脱敏 token（与 Dart 端 maskPo0Token 同一写法）。
func TestMeowPo0Redact(t *testing.T) {
	cases := map[string]string{
		`Post "https://1.2.3.4/api/firewall/pgnfw_abcd1234wxyz/add?slot=2": dial tcp 1.2.3.4:443: i/o timeout`: `Post "https://1.2.3.4/api/firewall/pgnfw_••••wxyz/add?slot=2": dial tcp 1.2.3.4:443: i/o timeout`,
		"https://fw.example.com:8443/api/firewall/pgnfw_abcd123/add":                                           "https://fw.example.com:8443/api/firewall/pgnfw_••••/add",
		"https://[::1]/api/firewall/secret/add":                                                                "https://[::1]/api/firewall/••••/add",
		// v2 链接的 token 在查询串里
		`Get "https://console.example/x/api/firewall.php?action=add&serviceId=4321&token=pgnfw_abcd1234wxyz&slot=0": EOF`: `Get "https://console.example/x/api/firewall.php?action=add&serviceId=4321&token=pgnfw_••••wxyz&slot=0": EOF`,
		"https://console.example/x/api/firewall.php?token=secret&serviceId=1":                                             "https://console.example/x/api/firewall.php?token=••••&serviceId=1",
		// 散落在文字里的
		`{"message":"pgnfw_abcd1234wxyz not found"}`: `{"message":"pgnfw_••••wxyz not found"}`,
		"pgnfw_abcd-1234_wxyz@2":                     "pgnfw_••••wxyz@2",
		"no token here":                              "no token here",
	}
	for in, want := range cases {
		if got := meowPo0Redact(in); got != want {
			t.Errorf("meowPo0Redact(%q) = %q, want %q", in, got, want)
		}
	}
}

// 只用假 token。
const (
	meowPo0TestToken = "pgnfw_TESTtoken00001234"
	meowPo0V2Path    = "/modules/servers/penguin/api/firewall.php"
)

func TestMeowPo0IsV2(t *testing.T) {
	cases := map[string]bool{
		"https://console.example" + meowPo0V2Path + "?action=add&serviceId=4321&token=" + meowPo0TestToken:             true,
		"https://console.example" + meowPo0V2Path + "?slot=0&token=" + meowPo0TestToken + "&serviceId=4321&action=add": true,
		"http://127.0.0.1:8080/firewall.php?serviceId=1&token=x":                                                       true,
		"https://console.example" + meowPo0V2Path + "?action=add&token=" + meowPo0TestToken:                            false,
		"https://console.example" + meowPo0V2Path + "?action=add&serviceId=4321":                                       false,
		"https://1.2.3.4/api/firewall/" + meowPo0TestToken + "/add":                                                    false,
		"https://1.2.3.4/api/firewall/" + meowPo0TestToken + "/add?slot=2":                                             false,
		"https://1.2.3.4/api/firewall/" + meowPo0TestToken + "/add?serviceId=4321&token=x":                             false,
		"https://1.2.3.4/api/firewall/serviceId/add":                                                                   false,
		"not a url": false,
	}
	for address, want := range cases {
		if got := meowPo0IsV2(address); got != want {
			t.Errorf("meowPo0IsV2(%q) = %v, want %v", address, got, want)
		}
	}
}

// meowPo0Server 记下每个请求的「方法 路径?查询串 正文长度」。
func meowPo0Server(t *testing.T, https bool, handler http.HandlerFunc) (*httptest.Server, func() []string) {
	var mu sync.Mutex
	var seen []string
	h := http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		mu.Lock()
		seen = append(seen, fmt.Sprintf("%s %s %d", r.Method, r.URL.RequestURI(), r.ContentLength))
		mu.Unlock()
		handler(w, r)
	})
	start := httptest.NewServer
	if https {
		start = httptest.NewTLSServer
	}
	srv := start(h)
	t.Cleanup(srv.Close)
	return srv, func() []string {
		mu.Lock()
		defer mu.Unlock()
		out := slices.Clone(seen)
		slices.Sort(out)
		return out
	}
}

func meowPo0Invoke(t *testing.T, urls ...string) []Po0ReportResult {
	t.Helper()
	data, err := json.Marshal(Po0ReportParams{Urls: urls})
	if err != nil {
		t.Fatal(err)
	}
	return meowGgyInvoke(t, string(data))
}

// v2 是没有正文的 GET，每台只来一次（含 400 / 500 / 跳转），同主机不同 serviceId 各来一次；v1 仍是 POST，v2 失败时 v1 那边多收不到请求。
func TestMeowPo0ReportByVersion(t *testing.T) {
	v2, seenV2 := meowPo0Server(t, false, func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Query().Get("serviceId") {
		case "1":
			w.WriteHeader(http.StatusBadRequest)
			_, _ = w.Write([]byte(`{"code":400,"message":"serviceId is required"}`))
		case "2":
			w.WriteHeader(http.StatusInternalServerError)
		case "3":
			http.Redirect(w, r, "/elsewhere", http.StatusFound)
		default:
			if r.Header.Get("Accept") != "application/json" || r.Header.Get("Content-Type") != "" {
				t.Errorf("headers = %v", r.Header)
			}
			_, _ = w.Write([]byte(`{"enabled":true}`))
		}
	})
	v1, seenV1 := meowPo0Server(t, false, func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Content-Type") != "application/json" {
			t.Errorf("headers = %v", r.Header)
		}
		_, _ = w.Write([]byte(`{}`))
	})
	query := func(id int) string {
		return fmt.Sprintf("%s?action=add&serviceId=%d&token=%s&slot=0", meowPo0V2Path, id, meowPo0TestToken)
	}

	var statuses []int
	for _, r := range meowPo0Invoke(t, v2.URL+query(1), v2.URL+query(2), v2.URL+query(3), v2.URL+query(4)) {
		statuses = append(statuses, r.Status)
	}
	if want := []int{400, 500, 302, 200}; !slices.Equal(statuses, want) {
		t.Errorf("v2 statuses = %v, want %v", statuses, want)
	}
	if want := []string{"GET " + query(1) + " 0", "GET " + query(2) + " 0", "GET " + query(3) + " 0", "GET " + query(4) + " 0"}; !slices.Equal(seenV2(), want) {
		t.Errorf("v2 requests = %q, want %q", seenV2(), want)
	}
	if got := seenV1(); len(got) != 0 {
		t.Errorf("v1 requests = %q, want none", got)
	}

	route := "/api/firewall/" + meowPo0TestToken + "/add?slot=2"
	if r := meowPo0Invoke(t, v1.URL+route); r[0].Status != 200 || r[0].Body != "{}" {
		t.Errorf("v1 result = %+v", r)
	}
	if got := seenV1(); !slices.Equal(got, []string{"POST " + route + " 0"}) {
		t.Errorf("v1 requests = %q", got)
	}
}

// 证书不受信任：v2 失败（错误脱敏后没有 token），v1 照旧成功；证书受信任时 v2 成功。
func TestMeowPo0ReportCertificate(t *testing.T) {
	srv, seen := meowPo0Server(t, true, func(w http.ResponseWriter, r *http.Request) { _, _ = w.Write([]byte(`{}`)) })
	v1 := "/api/firewall/" + meowPo0TestToken + "/add"
	v2 := meowPo0V2Path + "?action=add&serviceId=4321&token=" + meowPo0TestToken
	results := meowPo0Invoke(t, srv.URL+v1, srv.URL+v2)
	if results[0].Status != 200 || results[0].Error != "" {
		t.Errorf("v1 result = %+v", results[0])
	}
	if results[1].Status != 0 || !strings.Contains(results[1].Error, "certificate") {
		t.Errorf("v2 result = %+v", results[1])
	}
	if got := meowPo0Redact(results[1].Error); strings.Contains(got, "TESTtoken") || !strings.Contains(got, "token=pgnfw_••••1234") {
		t.Errorf("redacted error = %q", got)
	}
	if got := seen(); !slices.Equal(got, []string{"POST " + v1 + " 0"}) {
		t.Errorf("requests = %q", got)
	}

	roots := x509.NewCertPool()
	roots.AddCert(srv.Certificate())
	if r := meowPo0ReportOne(meowReportHTTPClient(roots, "tcp4", meowPo0Timeout), srv.URL+v2); r.Status != 200 {
		t.Errorf("v2 with trusted certificate = %+v", r)
	}
}

// v2 只按 IPv4 连。
func TestMeowPo0V2IPv4Only(t *testing.T) {
	listener, err := net.Listen("tcp6", "[::1]:0")
	if err != nil {
		t.Skipf("IPv6 not available: %v", err)
	}
	srv := httptest.NewUnstartedServer(http.HandlerFunc(func(http.ResponseWriter, *http.Request) {
		t.Error("unexpected request over IPv6")
	}))
	_ = srv.Listener.Close()
	srv.Listener = listener
	srv.Start()
	defer srv.Close()
	if r := meowPo0Invoke(t, srv.URL+meowPo0V2Path+"?serviceId=1&token="+meowPo0TestToken); r[0].Status != 0 || r[0].Error == "" {
		t.Errorf("result = %+v", r[0])
	}
}
