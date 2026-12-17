package main

import (
	"context"
	"crypto/tls"
	"crypto/x509"
	"encoding/json"
	"io"
	"net"
	"net/http"
	"net/url"
	"regexp"
	"strings"
	"sync"
	"time"

	"github.com/metacubex/mihomo/component/dialer"
	"github.com/metacubex/mihomo/component/resolver"
	"github.com/metacubex/mihomo/log"
)

// MeowX：po0 客户端 IP 加白上报。
//
// po0 只把「发出请求的来源 IP」加进白名单，所以这个 POST 必须直连、绝不能经代理——
// 在 Dart 侧发会被 Bettbox 全局 HttpOverrides 指到本地混合端口（Windows），Android 上 App 自己的流量也在 VPN 里。
// 这里走 mihomo 的直连 dialer（与 DIRECT 出站同一条路：Android 由 DefaultSocketHook protect 出 VPN，
// Windows TUN 下由 sing-tun 的 DefaultInterfaceFinder 绑到物理网卡；系统代理模式 Go 的 socket 本来就不认系统代理），
// 并用 DirectHostResolver 解析（url 里一般直接是 IP）。po0 证书多半自签，跳过校验。
//
// po0 的接口有两版，版本写在上报地址里、按形状认（meowPo0IsV2，规格 MeowX 仓库 Design/po0-v2-clients.md §1）：
// v1 是上面的 POST；v2（`…/firewall.php?action=add&serviceId=<n>&token=<token>`，Cloudflare 后面）是 GET、证书照常校验、
// 只按 IPv4 连、不跟跳转。只打地址写的那一版，失败不换另一版。

type Po0ReportParams struct {
	Urls []string `json:"urls"`
	// 缺省 = po0；"ggy" = GGY 加白（GET、校验证书，见 meow_ggy.go）
	Kind string `json:"kind,omitempty"`
}

type Po0ReportResult struct {
	Url    string `json:"url"`
	Status int    `json:"status"`
	Body   string `json:"body,omitempty"`
	Error  string `json:"error,omitempty"`
}

const (
	meowPo0Timeout     = 10 * time.Second
	meowPo0MaxBodySize = 4096
)

func meowPo0Client() *http.Client {
	return &http.Client{
		Timeout: meowPo0Timeout,
		Transport: &http.Transport{
			Proxy: nil, // 不读环境变量里的代理
			DialContext: func(ctx context.Context, network, addr string) (net.Conn, error) {
				opts := []dialer.Option{}
				if resolver.DirectHostResolver != nil {
					opts = append(opts, dialer.WithResolver(resolver.DirectHostResolver))
				}
				return dialer.DialContext(ctx, network, addr, opts...)
			},
			TLSClientConfig:   &tls.Config{InsecureSkipVerify: true},
			DisableKeepAlives: true,
		},
	}
}

// meowReportHTTPClient：mihomo 直连 dialer（同 po0 / GGY），network = "tcp4" 时只按 IPv4 连。
func meowReportHTTPClient(roots *x509.CertPool, network string, timeout time.Duration) *http.Client {
	return &http.Client{
		Timeout: timeout,
		Transport: &http.Transport{
			Proxy: nil, // 不读环境变量里的代理
			DialContext: func(ctx context.Context, _, addr string) (net.Conn, error) {
				directResolver := resolver.DirectHostResolver
				if directResolver == nil {
					directResolver = resolver.SystemResolver
				}
				return dialer.DialContext(ctx, network, addr, dialer.WithResolver(directResolver))
			},
			TLSClientConfig:   &tls.Config{RootCAs: roots},
			DisableKeepAlives: true,
		},
	}
}

// meowPo0IsV2 按形状认上报地址的版本：路径以 `/firewall.php` 结尾、查询串里有 serviceId 与 token = v2，其余 = v1（同 Dart 端 po0IsV2Url）。
func meowPo0IsV2(address string) bool {
	u, err := url.Parse(address)
	if err != nil || !strings.HasSuffix(u.Path, "/firewall.php") {
		return false
	}
	q := u.Query()
	return q.Has("serviceId") && q.Has("token")
}

func meowPo0V2Client() *http.Client {
	client := meowReportHTTPClient(meowGgyRoots(), "tcp4", meowPo0Timeout)
	// 地址里带着 token：不跟跳转，免得整条地址经 Referer 交给别的主机
	client.CheckRedirect = func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }
	return client
}

func meowPo0ReportOne(client *http.Client, url string) Po0ReportResult {
	res := Po0ReportResult{Url: url}
	method, header := http.MethodPost, "Content-Type"
	if meowPo0IsV2(url) {
		method, header = http.MethodGet, "Accept"
	}
	req, err := http.NewRequest(method, url, nil)
	if err != nil {
		res.Error = err.Error()
		return res
	}
	req.Header.Set(header, "application/json")
	req.Header.Set("User-Agent", "MeowX")
	resp, err := client.Do(req)
	if err != nil {
		res.Error = err.Error()
		return res
	}
	defer resp.Body.Close()
	res.Status = resp.StatusCode
	body, _ := io.ReadAll(io.LimitReader(resp.Body, meowPo0MaxBodySize))
	res.Body = string(body)
	return res
}

// 上报地址里的 token（v1 在 `/api/firewall/<token>` 那段、v2 在查询串 `token=`），以及散落在别处的 `pgnfw_…`
var (
	meowPo0TokenSegment = regexp.MustCompile(`(/api/firewall/|[?&]token=)([^/?#&"\s]+)`)
	meowPo0BareToken    = regexp.MustCompile(`pgnfw_[A-Za-z0-9_-]+`)
)

// meowPo0Redact 把文字里的 po0 token 换成脱敏写法（同 Dart 端 redactPo0），写日志前过一遍。
func meowPo0Redact(s string) string {
	s = meowPo0TokenSegment.ReplaceAllStringFunc(s, func(m string) string {
		p := meowPo0TokenSegment.FindStringSubmatch(m)
		return p[1] + meowPo0Mask(p[2])
	})
	return meowPo0BareToken.ReplaceAllStringFunc(s, meowPo0Mask)
}

// meowPo0Mask：`pgnfw_••••` + 最后 4 个字符（密钥部分少于 8 个字符时只留 `pgnfw_••••`）；不是 pgnfw_ 开头的一律 `••••`
// （同 Dart 端 maskPo0Token）。
func meowPo0Mask(token string) string {
	key, ok := strings.CutPrefix(token, "pgnfw_")
	if !ok {
		return "••••"
	}
	if len(key) < 8 {
		return "pgnfw_••••"
	}
	return "pgnfw_••••" + key[len(key)-4:]
}

// handleMeowPo0Report 并发向每个 url 发一次空 body 的 POST（v2 的地址与 kind=ggy 时是 GET），逐个返回状态码与响应体 / 错误。
func handleMeowPo0Report(paramsString string, fn func(string)) {
	go func() {
		var params Po0ReportParams
		if err := json.Unmarshal([]byte(paramsString), &params); err != nil {
			fn("[]")
			return
		}
		results := make([]Po0ReportResult, len(params.Urls))
		label, client, reportOne, redact := "po0", meowPo0Client(), meowPo0ReportOne, meowPo0Redact
		if params.Kind == meowReportKindGgy {
			label, client, reportOne, redact = "ggy", meowGgyClient(meowGgyRoots()), meowGgyReportOne, meowGgyRedact
		}
		v2Client := meowPo0V2Client()
		var wg sync.WaitGroup
		for i, u := range params.Urls {
			wg.Add(1)
			go func(i int, u string) {
				defer wg.Done()
				c := client
				if params.Kind != meowReportKindGgy && meowPo0IsV2(u) {
					c = v2Client
				}
				results[i] = reportOne(c, u)
				if results[i].Error != "" {
					// url 与错误（url.Error 带着整个 url）里都有 token，进日志前脱敏
					log.Warnln("[MeowX] %s report %s: %s", label, redact(u), redact(results[i].Error))
				}
			}(i, u)
		}
		wg.Wait()
		data, err := json.Marshal(results)
		if err != nil {
			fn("[]")
			return
		}
		fn(string(data))
	}()
}

// The report URL contains a credential. Return only status codes and never
// follow redirects. Each address family reports its own physical exit address.
func meowPanelFirewallReport(address string) [2]int {
	var statuses [2]int
	var wg sync.WaitGroup
	for i, network := range []string{"tcp4", "tcp6"} {
		wg.Add(1)
		go func(i int, network string) {
			defer wg.Done()
			client := meowReportHTTPClient(nil, network, meowPo0Timeout)
			client.CheckRedirect = func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }
			statuses[i] = meowPo0ReportOne(client, address).Status
		}(i, network)
	}
	wg.Wait()
	return statuses
}
