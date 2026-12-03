package main

import (
	"encoding/json"
	"testing"

	"github.com/metacubex/mihomo/adapter"
	"github.com/metacubex/mihomo/adapter/outboundgroup"
	"github.com/metacubex/mihomo/config"
	"github.com/metacubex/mihomo/tunnel"
)

// 保存的选择已不在组里（订阅更新后节点改了名）时 patchSelectGroup 不设：fallback / url-test 不挂着一个
// 固定不了的名字（fallback 因此卡在第一个成员上、不再故障转移）；是成员的、空串（取消固定）照旧设。
func TestMeowPatchSelectGroupSkipsVanishedMembers(t *testing.T) {
	cfg, err := config.Parse([]byte(`
proxies:
  - {name: "香港 75.8GB📊 11天⏳", type: socks5, server: 127.0.0.1, port: 1}
  - {name: 东京, type: socks5, server: 127.0.0.1, port: 2}
proxy-groups:
  - {name: 手选, type: select, proxies: ["香港 75.8GB📊 11天⏳", 东京]}
  - {name: 故障转移, type: fallback, url: "http://127.0.0.1:9/", interval: 300, lazy: true, proxies: ["香港 75.8GB📊 11天⏳", 东京]}
  - {name: 自动, type: url-test, url: "http://127.0.0.1:9/", interval: 300, lazy: true, proxies: ["香港 75.8GB📊 11天⏳", 东京]}
rules:
  - MATCH,手选
`))
	if err != nil {
		t.Fatal(err)
	}
	oldProxies, oldProviders := tunnel.Proxies(), tunnel.Providers()
	tunnel.UpdateProxies(cfg.Proxies, cfg.Providers)
	defer tunnel.UpdateProxies(oldProxies, oldProviders)

	group := func(name string) *adapter.Proxy { return cfg.Proxies[name].(*adapter.Proxy) }
	now := func(name string) string { return group(name).ProxyAdapter.(outboundgroup.ProxyGroup).Now() }
	fixed := func(name string) string {
		data, err := group(name).ProxyAdapter.MarshalJSON()
		if err != nil {
			t.Fatal(err)
		}
		var v struct {
			Fixed string `json:"fixed"`
		}
		if err := json.Unmarshal(data, &v); err != nil {
			t.Fatal(err)
		}
		return v.Fixed
	}
	all := func(node string) map[string]string {
		return map[string]string{"手选": node, "故障转移": node, "自动": node}
	}

	// 旧名：不设
	patchSelectGroup(all("香港 75.9GB📊 12天⏳"))
	if got := now("手选"); got != "香港 75.8GB📊 11天⏳" {
		t.Errorf("手选 now = %q", got)
	}
	for _, name := range []string{"故障转移", "自动"} {
		if got := fixed(name); got != "" {
			t.Errorf("%s fixed = %q，期望不固定", name, got)
		}
	}

	// 是成员：照旧设上
	patchSelectGroup(all("东京"))
	for _, name := range []string{"手选", "故障转移", "自动"} {
		if got := now(name); got != "东京" {
			t.Errorf("%s now = %q，期望 东京", name, got)
		}
	}
	if got := fixed("故障转移"); got != "东京" {
		t.Errorf("故障转移 fixed = %q", got)
	}

	// 旧名不会把已经设好的选择冲掉；空串照旧是取消固定
	patchSelectGroup(all("香港 75.9GB📊 12天⏳"))
	if got := fixed("故障转移"); got != "东京" {
		t.Errorf("旧名冲掉了已有的选择：fixed = %q", got)
	}
	patchSelectGroup(map[string]string{"故障转移": "", "自动": ""})
	for _, name := range []string{"故障转移", "自动"} {
		if got := fixed(name); got != "" {
			t.Errorf("%s fixed = %q，期望空串取消固定", name, got)
		}
	}
}
