package main

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/netip"
	"regexp"
	"strings"
	"time"
)

const meowMkcloudMethod Method = "meowMkcloud"

type mkcloudResult struct {
	ID      string `json:"hosting_id"`
	IP      string `json:"ip,omitempty"`
	Removed string `json:"removed_ip,omitempty"`
	Error   string `json:"error,omitempty"`
}

var mkcloudID = regexp.MustCompile(`^[1-9][0-9]{0,17}$`)
var mkcloudKey = regexp.MustCompile(`^pwl_[A-Za-z0-9_-]{8,256}$`)

func mkcloudClient() *http.Client {
	client := meowReportHTTPClient(nil, "tcp4", 12*time.Second)
	client.CheckRedirect = func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }
	return client
}

func mkcloudExit(client *http.Client, endpoints []string) string {
	ctx, cancel := context.WithTimeout(context.Background(), 6*time.Second)
	defer cancel()
	ch := make(chan string, len(endpoints))
	for _, ep := range endpoints {
		go func(ep string) {
			ip := ""
			defer func() { ch <- ip }()
			req, err := http.NewRequestWithContext(ctx, http.MethodGet, ep, nil)
			if err != nil {
				return
			}
			resp, err := client.Do(req)
			if err != nil {
				return
			}
			defer resp.Body.Close()
			if resp.StatusCode != http.StatusOK {
				return
			}
			body, err := io.ReadAll(io.LimitReader(resp.Body, 128))
			if err != nil {
				return
			}
			addr, err := netip.ParseAddr(strings.TrimSpace(string(body)))
			if _, ok := meowAkilePublicIPv4(addr.String()); err != nil || !addr.Is4() || !ok {
				return
			}
			for _, cidr := range []string{"192.0.0.0/24", "192.0.2.0/24", "192.88.99.0/24", "198.51.100.0/24", "203.0.113.0/24"} {
				if netip.MustParsePrefix(cidr).Contains(addr) {
					return
				}
			}
			ip = addr.String()
		}(ep)
	}
	for range endpoints {
		if ip := <-ch; ip != "" {
			return ip
		}
	}
	return ""
}

func mkcloudAdd(ctx context.Context, client *http.Client, endpoint, id, key, ip string) mkcloudResult {
	result := mkcloudResult{ID: id}
	if !mkcloudID.MatchString(id) || !mkcloudKey.MatchString(key) {
		result.Error = "产品编号或 API Key 无效"
		return result
	}
	if ip == "" {
		result.Error = "无法获取直连公网 IPv4"
		return result
	}
	payload, _ := json.Marshal(map[string]any{"api": 1, "api_action": "add_whitelist", "ip": ip})
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint+"?m=provincewhitelist&hosting_id="+id, bytes.NewReader(payload))
	if err != nil {
		result.Error = "Mkcloud 地址无效"
		return result
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("X-API-Key", key)
	resp, err := client.Do(req)
	if err != nil {
		result.Error = "无法直连 Mkcloud"
		return result
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		result.Error = fmt.Sprintf("Mkcloud HTTP %d，请检查 API 配置", resp.StatusCode)
		return result
	}
	var doc struct {
		Code    json.Number `json:"code"`
		Removed string      `json:"removed_ip"`
		Data    struct {
			Removed string `json:"removed_ip"`
		} `json:"data"`
	}
	body, err := io.ReadAll(io.LimitReader(resp.Body, 65536))
	if err != nil || json.Unmarshal(body, &doc) != nil || doc.Code != "0" {
		result.Error = "添加失败，请检查产品编号、API 开关和密钥"
		return result
	}
	result.IP = ip
	old := doc.Removed
	if old == "" {
		old = doc.Data.Removed
	}
	if _, _, err := net.ParseCIDR(old); err == nil || net.ParseIP(old) != nil {
		result.Removed = old
	}
	return result
}

func handleMeowMkcloud(input string, done func(string)) {
	go func() {
		var params struct {
			ID   string `json:"hosting_id"`
			Key  string `json:"key"`
			Skip string `json:"skip_ip"`
		}
		if json.Unmarshal([]byte(input), &params) != nil || !mkcloudID.MatchString(params.ID) || !mkcloudKey.MatchString(params.Key) {
			done(`{"ok":false,"error":"产品编号或 API Key 无效"}`)
			return
		}
		client := mkcloudClient()
		ip := mkcloudExit(client, []string{"https://api4.ipify.org/", "https://ipv4.icanhazip.com/"})
		out := map[string]any{"ip": ip}
		if ip != "" && ip == params.Skip {
			out["ok"], out["skipped"] = true, true
		} else {
			r := mkcloudAdd(context.Background(), client, "https://www.mkcloud.net/index.php", params.ID, params.Key, ip)
			out["ok"] = r.Error == ""
			if r.Error != "" {
				out["error"] = r.Error
			}
			if r.Removed != "" {
				out["removed_ip"] = r.Removed
			}
		}
		data, _ := json.Marshal(out)
		done(string(data))
	}()
}
