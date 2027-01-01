//go:build android && cgo

package main

import "C"
import (
	"github.com/metacubex/mihomo/component/iface"
	"github.com/metacubex/mihomo/component/netreset"
	"github.com/metacubex/mihomo/component/resolver"
	"github.com/metacubex/mihomo/dns"
	"github.com/metacubex/mihomo/log"
)

// MeowX：Android 的默认物理网络换了（Wi-Fi ↔ 移动数据、换了一个 Wi-Fi）。由 VPN 服务里跟踪
// 「最佳非 VPN 网络」的回调去抖后调（BettboxVpnService / UnderlyingNetworkTracker），不经 Flutter。
// Android 的 TUN 不开 mihomo 的网卡监听（AutoDetectInterface 关着），以前换网时内核什么都不知道：
// 刷新解析器和协议连接池，让下一条请求走新路径。旧网卡仍可用时保留在途业务。
// 主动断开全部连接由 handleCloseConnections(false) 处理。
func handleNetworkChanged() {
	if tunHandler.Load() == nil {
		return
	}
	log.Infoln("[APP] underlying network changed, refreshing connection pools")
	iface.FlushCache()
	resolver.ResetConnection()
	dns.FlushCacheWithDefaultResolver()
	netreset.Run()
	scheduleGroupRecheck()
}

//export networkChanged
func networkChanged() {
	go handleNetworkChanged()
}
