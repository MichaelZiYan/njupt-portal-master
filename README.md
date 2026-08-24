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
以下是与当前脚本文件名及安装路径完全对齐的全新 `README.md` **部署指南**章节：

---

## 🛠️ 部署指南

整个系统由 **从属节点 (Agent)** 与 **主控节点 (Master)** 组成。请先部署所有 Agent 节点，最后部署 Master 节点。

---

### 1. 从属节点部署 (Agent Node)

适用于所有需要被纳管的一级路由、三号路由等具备 OpenWrt / ImmortalWrt 系统的设备。

1. **上传文件**：将项目中的 `agent` 文件夹上传到路由器（例如 `/tmp/agent` 或 `/root/agent`）。
2. **执行一键安装**：
```bash
cd agent
chmod +x install_agent.sh
sh install_agent.sh

```


> 安装脚本会自动将 `portal_agent.lua` 部署至 `/root/portal/portal_agent.lua`，并注册 `/etc/init.d/portal_agent` 为系统开机自启服务，监听本地 `8083` 端口。


3. **常用管理命令**：
```bash
/etc/init.d/portal_agent status   # 查看服务状态
/etc/init.d/portal_agent restart  # 重启服务
/etc/init.d/portal_agent stop     # 停止服务

```



---

### 2. 主控中心部署 (Master Node)

适用于作为统一管理入口的二级路由（如 iStoreOS / OpenWrt 主路由）。

1. **配置集群节点**：
打开 `master/portal_master.lua`，修改顶部的 `REMOTE_ROUTERS` 列表，填入已安装 Agent 节点的内网 IP 和端口（默认 `8083`）：
```lua
local REMOTE_ROUTERS = {
    { tag = "r1", label = "一级路由", host = "192.168.18.1", port = "8083" },
    { tag = "r3", label = "三号路由", host = "192.168.100.2", port = "8083" },
}

```


2. **执行一键安装**：
将 `master` 文件夹上传至主控路由后执行：
```bash
cd master
chmod +x install_master.sh
sh install_master.sh

```


> 安装脚本会自动将 `portal_master.lua` 部署至 `/root/portal_auth/portal_master.lua`，并注册 `/etc/init.d/portal_master` 开机自启服务，监听本地 `8082` 端口。


3. **局域网验证**：
浏览器访问 `[http://{填写路由ip}:8082](http://{填写路由ip}:8082)` 即可打开控制台。

---

### 3. 外网 HTTPS 远程访问配置 (可选)

通过 **Nginx 反向代理** 结合 **FRP 内网穿透** 实现远程安全访问。

#### 步骤 A：Master 路由器本地配置 Nginx (443 端口反代 8082)

编辑主控路由上的 `/etc/nginx/conf.d/portal.conf`（配置示例见 `nginx_frp_example.conf`）：

```nginx
server {
    listen 443 ssl;
    listen [::]:443 ssl;
    server_name {填写自定义域名};

    # SSL 证书与私钥路径
    ssl_certificate /etc/acme/{填写自定义域名}_ecc/fullchain.cer;
    ssl_certificate_key /etc/acme/{填写自定义域名}_ecc/{填写自定义域名}.key;

    location / {
        proxy_pass http://127.0.0.1:8082;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}

```

重载 Nginx 配置：

```bash
nginx -t && nginx -s reload

```

#### 步骤 B：配置 FRP 客户端 (`frpc.ini`)

使用 TCP 模式直接将公网端口透传至本地 Nginx 443 端口：

```ini
[njuptlogin]
type = tcp
local_ip = 127.0.0.1
local_port = 443
remote_port = 6883
use_encryption = true
use_compression = false

```

#### 步骤 C：外网访问

确保云服务器安全组已放行 `TCP 6883` 端口，外网直接访问：
`[https://{填写自定义域名}:6883](https://{填写自定义域名}:6883)`

📄 开源协议
本项目采用 MIT License 协议开源。


项目结构：
openwrt-drcom-cluster/
├── README.md                      # 项目说明文档与快速使用指南
├── LICENSE                        # 开源协议 (如 MIT / Apache 2.0)
├── master/                        # 主控节点 (Master Router / 二级路由)
│   ├── portal_master.lua          # 主控 Lua 服务 (聚合管理 + Web UI)
│   ├── portal_master.init         # procd 系统自启动守护脚本
│   └── install_master.sh          # 一键安装/部署脚本
├── agent/                         # 从属节点 (Agent Node / 一级、三号路由)
│   ├── portal_agent.lua           # 边缘轻量 RPC 认证与 Ping 探针服务
│   ├── portal_agent.init          # procd 系统自启动守护脚本
│   └── install_agent.sh           # 一键安装/部署脚本
└── docs/                          # 架构图、Nginx 反代与 FRP 配置示例
    └── nginx_frp_example.conf