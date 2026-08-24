#!/usr/bin/env lua
-- Agent 节点：负责本地接口扫描、源 IP 绑定认证及连通性探测
local nixio = require "nixio"

local LISTEN_PORT = 8083
local AUTH_HOST_IP = "10.10.244.11" -- 认证服务器真实网关 IP (防 mwan3 走错)

local function url_decode(s)
    s = s:gsub("+", " ")
    return s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)
end

local function url_encode(s)
    return s:gsub("([^%w %-%_%.%~])", function(c) return string.format("%%%02X", string.byte(c)) end):gsub(" ", "+")
end

local function get_target_ip(ifname)
    local p = io.popen(string.format("ifstatus %s 2>/dev/null | jsonfilter -e '@[\"ipv4-address\"][0].address'", ifname))
    local ip = (p:read("*a") or ""):gsub("%s+", "")
    p:close()
    if ip:match("^10%.") then return ip end

    local p2 = io.popen(string.format("ip -4 -o addr show %s 2>/dev/null | awk '{print $4}' | cut -d/ -f1", ifname))
    local ip2 = (p2:read("*a") or ""):gsub("%s+", "")
    p2:close()
    if ip2:match("^10%.") then return ip2 end
    return ""
end

local function get_active_10_interfaces()
    local list = {}
    local p = io.popen("ubus call network.interface dump 2>/dev/null")
    local raw = p:read("*a") or ""
    p:close()

    for ifname in string.gmatch(raw, '"interface"%s*:%s*"([^"]+)"') do
        if not ifname:match("^lan") and ifname ~= "loopback" and not ifname:match("^docker") then
            local ip = get_target_ip(ifname)
            if ip:match("^10%.") then
                table.insert(list, string.format('{"name":"%s","ip":"%s"}', ifname, ip))
            end
        end
    end

    if #list == 0 then
        local p2 = io.popen("ip -4 -o addr show 2>/dev/null")
        local raw2 = p2:read("*a") or ""
        p2:close()
        for dev, ip in string.gmatch(raw2, "%d+:%s+([%w%-%.]+)%s+inet%s+(10%.%d+%.%d+%.%d+)") do
            if not dev:match("^br%-lan") and dev ~= "lo" and not dev:match("^docker") then
                table.insert(list, string.format('{"name":"%s","ip":"%s"}', dev, ip))
            end
        end
    end
    return list
end

local server = nixio.socket("inet", "stream")
server:setopt("socket", "reuseaddr", 1)
server:bind("0.0.0.0", LISTEN_PORT)
server:listen(16)

while true do
    local client = server:accept()
    if client then
        local req = ""
        while true do
            local chunk = client:recv(1024)
            if not chunk or #chunk == 0 then break end
            req = req .. chunk
            if req:find("\r\n\r\n") or req:find("\n\n") then break end
        end

        local method, path = req:match("^(%u+)%s+(%S+)")
        local clen = tonumber(req:match("[Cc]ontent%-[Ll]ength:%s*(%d+)") or 0)
        local body = ""
        if clen > 0 then
            local header_end = req:find("\r\n\r\n") or req:find("\n\n")
            if header_end then body = req:sub(header_end + 4) end
            while #body < clen do
                local chunk = client:recv(clen - #body)
                if not chunk or #chunk == 0 then break end
                body = body .. chunk
            end
        end

        if method == "GET" and (path == "/interfaces" or path == "/ip") then
            local list = get_active_10_interfaces()
            local resp = '{"interfaces":[' .. table.concat(list, ",") .. ']}'
            client:send("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: " .. #resp .. "\r\nConnection: close\r\n\r\n" .. resp)

        elseif method == "GET" and path:match("^/ping") then
            local iface = path:match("iface=([^&]+)") or ""
            local ip = get_target_ip(iface)
            local resp = '{"online":false,"msg":"接口未就绪"}'
            if ip ~= "" then
                local pipe = io.popen(string.format("ping -c 2 -W 2 -I %s baidu.com 2>/dev/null", ip))
                local out = pipe:read("*a") or ""
                pipe:close()
                local rtt = out:match("avg[^=]*=%s*[%d%.]+/([%d%.]+)") or out:match("time=([%d%.]+)%s*ms")
                if rtt then
                    resp = string.format('{"online":true,"rtt":"%s ms"}', rtt)
                else
                    resp = '{"online":false,"msg":"未连通外网"}'
                end
            end
            client:send("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: " .. #resp .. "\r\nConnection: close\r\n\r\n" .. resp)

        elseif method == "POST" and path == "/login" then
            local params = {}
            for k, v in string.gmatch(body, "([^&=]+)=([^&=]*)") do params[k] = url_decode(v) end
            local target_iface = params.iface or ""
            local u, p, isp = params.username or "", params.password or "", params.isp or ""
            local ip = get_target_ip(target_iface)

            local resp = ""
            if not ip:match("^10%.") then
                resp = string.format('{"result":0,"msg":"接口 %s 当前未分配 10.x 校园网 IP"}', target_iface)
            else
                local acc_enc = "%2C0%2C" .. url_encode(u) .. url_encode(isp)
                local pass_enc = url_encode(p)

                -- 1. 注销
                local logout_url = string.format("https://p.njupt.edu.cn:804/eportal/portal/logout?callback=dr1003&login_method=1&user_account=drcom&user_password=123&ac_logout=1&register_mode=1&wlan_user_ip=%s&wlan_user_ipv6=&wlan_vlan_id=0&wlan_user_mac=000000000000&wlan_ac_ip=&wlan_ac_name=&jsVersion=4.5&operate=portal_logout", ip)
                os.execute(string.format("curl -k -s --resolve p.njupt.edu.cn:804:%s --interface %s '%s' >/dev/null 2>&1", AUTH_HOST_IP, ip, logout_url))
                nixio.nanosleep(1, 0)

                -- 2. 登录
                local login_url = string.format("https://p.njupt.edu.cn:804/eportal/portal/login?callback=dr1003&login_method=1&is_base64encode=0&user_account=%s&user_password=%s&wlan_user_ip=%s&wlan_user_ipv6=&wlan_user_mac=000000000000&wlan_vlan_id=0&wlan_ac_ip=&wlan_ac_name=&jsVersion=4.5&terminal_type=1&lang=zh-cn&enable_r3=0&mac_type=0&operate=portal_login&business_type=1", acc_enc, pass_enc, ip)
                local pipe = io.popen(string.format("curl -k -s --resolve p.njupt.edu.cn:804:%s --interface %s '%s'", AUTH_HOST_IP, ip, login_url))
                local raw = pipe:read("*a") or ""
                pipe:close()

                local payload = raw:match("^dr1003%((.+)%)") or '{"result":0,"msg":"无响应"}'
                resp = string.format('{"result":1,"ip":"%s","raw":%s}', ip, payload)
            end
            client:send("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: " .. #resp .. "\r\nConnection: close\r\n\r\n" .. resp)
        else
            client:send("HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
        end
        client:close()
    end
end