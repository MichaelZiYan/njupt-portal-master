# njupt-portal-master
高校多拨、多级路由聚合以及校园网 Portal 认证管理
# OpenWrt Multi-Router Campus Network Portal Master
> 南京邮电大学 (NJUPT) 多路由器 / 多 WAN 校园网聚合统一认证与连通性监测系统

一个专为复杂校园网拓扑（多级级联路由、多 WAN 叠加、mwan3 策略分流）打造的轻量级 Portal 认证管理工具。通过 Master-Agent 架构，只需一个网页入口，即可统一管理和认证局域网内所有物理路由器的校园网线路。

## ✨ 核心特性

- **零外部依赖**：纯原生 Lua + nixio 编写，无需安装 uhttpd、nginx 或任何第三方庞大依赖，仅占用几十 KB 内存。
- **分布式 Master-Agent 架构**：彻底解决跨路由 NAT 导致的 `认证操作非本机终端` 报错，各路由器本地直接绑定真实网卡与 IP 进行直连认证。
- **mwan3 策略路由穿透**：底层采用 `--interface <IP>` 与 `--resolve` 机制，避免未认证接口在多线策略路由下发包被误劫持。
- **动态有效接口探测**：自动识别 `10.x.x.x` 校园网原生网段，自动剔除未插线、未分配 IP 或私网网段。
- **实时连通性探测 (Ping 部件)**：集成指定物理出口 ping baidu.com 探针，直观展示各网口的在线状态与平均延迟。
- **开机自启与进程保活**：基于 OpenWrt 原生 `procd` 守护，支持异常崩溃自动重启。

---

## 🛠️ 部署指南

### 1. 从属节点配置 (Agent)
在所有被纳管的一级路由、三号路由等设备上部署：

```bash
mkdir -p /root/portal
# 将 agent/portal_agent.lua 放置在 /root/portal/server.lua
# 配置 procd 服务并启动
/etc/init.d/portal_auth enable
/etc/init.d/portal_auth start
