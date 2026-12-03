package main

import (
	"github.com/metacubex/mihomo/adapter/outboundgroup"
	C "github.com/metacubex/mihomo/constant"
)

// MeowX：App 保存的选择 selected 是不是组 group 现有的成员，patchSelectGroup 只把是成员的交给 ForceSet。
//
// 订阅更新后节点改了名（主控开了「节点名称追加流量与有效期」，用量一变名字就变），App 保存的还是旧名。
// ForceSet 一个组里没有的名字：fallback 组的 findAliveProxy 永远找不到它，又因为 selected 非空而不按可用性挑，
// 一直返回第一个成员、不再故障转移；url-test 也一直挂着一个固定不了的名字（面板上的 fixed）。
// 空串是「取消固定」，照旧放行；不是代理组的（理论上不会有）也照旧放行。
func meowSelectable(group C.ProxyAdapter, selected string) bool {
	if selected == "" {
		return true
	}
	g, ok := group.(outboundgroup.ProxyGroup)
	if !ok {
		return true
	}
	for _, proxy := range g.Proxies() {
		if proxy.Name() == selected {
			return true
		}
	}
	return false
}
