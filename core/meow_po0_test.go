package main

import (
	"net"
	"net/http"
	"net/http/httptest"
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
