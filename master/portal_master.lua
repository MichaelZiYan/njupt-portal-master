
#!/usr/bin/env lua
-- Master 节点：统一 Web UI 控制台、多节点集群聚合调度
local nixio = require "nixio"

local LISTEN_PORT = 8082
local AUTH_HOST_IP = "10.10.244.11"

-- 集群节点配置表
local REMOTE_ROUTERS = {
    { tag = "r1", label = "一级路由Maybe_AP", host = "192.168.18.1", port = "8083" },
    { tag = "r3", label = "三号路由Maybe_Router", host = "192.168.100.2", port = "8083" },
}

local HTML_PAGE = [[<!DOCTYPE html>
<html lang="zh-CN">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>校园网多路由统一认证</title>
    <style>
        * { box-sizing: border-box; }
        body { font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; display: flex; justify-content: center; align-items: center; min-height: 100vh; margin: 0; background: #f0f2f5; }
        .card { background: #fff; padding: 28px; border-radius: 12px; box-shadow: 0 4px 16px rgba(0,0,0,0.08); width: 92%; max-width: 380px; }
        h2 { margin: 0 0 18px 0; font-size: 20px; text-align: center; color: #1a1a1a; }
        .form-item { margin-bottom: 14px; }
        label { display: block; font-size: 13px; color: #555; margin-bottom: 6px; font-weight: 500; }
        input, select { width: 100%; padding: 10px 12px; border: 1px solid #d9d9d9; border-radius: 6px; font-size: 14px; outline: none; }
        .ping-box { display: flex; align-items: center; justify-content: space-between; background: #fafafa; border: 1px solid #eee; padding: 10px 12px; border-radius: 6px; font-size: 13px; margin-top: 6px; }
        .ping-status { display: flex; align-items: center; gap: 6px; }
        .dot { width: 8px; height: 8px; border-radius: 50%; display: inline-block; background: #d9d9d9; }
        .dot.online { background: #52c41a; box-shadow: 0 0 6px #52c41a; }
        .dot.offline { background: #ff4d4f; }
        .ping-btn { border: none; background: #e6f4ff; color: #1677ff; padding: 4px 10px; border-radius: 4px; font-size: 12px; cursor: pointer; }
        button#submitBtn { width: 100%; padding: 12px; background: #1677ff; color: #fff; border: none; border-radius: 6px; font-size: 15px; font-weight: 500; cursor: pointer; margin-top: 10px; }
        button:disabled { opacity: 0.6; cursor: not-allowed; }
        #status { margin-top: 14px; padding: 10px; border-radius: 6px; font-size: 13px; display: none; line-height: 1.5; word-break: break-all; }
        .success { background: #f6ffed; border: 1px solid #b7eb8f; color: #389e0d; }
        .error { background: #fff2f0; border: 1px solid #ffccc7; color: #cf1322; }
    </style>
</head>
<body>
    <div class="card">
        <h2>校园网多路由统一认证</h2>
        <div class="form-item">
            <label>目标网口 (实时 10.x 接口)</label>
            <select id="targetSelect" onchange="checkPing()"><option value="">正在检测有效接口...</option></select>
            <div class="ping-box">
                <div class="ping-status">
                    <span id="pingDot" class="dot"></span>
                    <span id="pingText" style="color:#888;">就绪检测</span>
                </div>
                <button class="ping-btn" id="pingBtn" onclick="checkPing()">测试连通性</button>
            </div>
        </div>
        <div class="form-item">
            <label>学号 / 工号</label>
            <input type="text" id="username" placeholder="请输入学号/工号">
        </div>
        <div class="form-item">
            <label>认证密码</label>
            <input type="password" id="password" placeholder="请输入密码">
        </div>
        <div class="form-item">
            <label>运营商类型</label>
            <select id="isp">
                <option value="@cmcc">中国移动 (@cmcc)</option>
                <option value="@telecom">中国电信 (@telecom)</option>
                <option value="@unicom">中国联通 (@unicom)</option>
                <option value="">校园网默认 (无后缀)</option>
            </select>
        </div>
        <button id="submitBtn" onclick="handleLogin()">立即认证</button>
        <div id="status"></div>
    </div>
    <script>
        async function checkPing() {
            const targetId = document.getElementById("targetSelect").value;
            const dot = document.getElementById("pingDot");
            const text = document.getElementById("pingText");
            const btn = document.getElementById("pingBtn");
            if (!targetId) return;

            dot.className = "dot";
            text.style.color = "#888";
            text.innerText = "正在 Ping baidu.com...";
            btn.disabled = true;

            try {
                const res = await fetch("/api/ping?target=" + encodeURIComponent(targetId));
                const data = await res.json();
                if (data.online) {
                    dot.className = "dot online";
                    text.style.color = "#389e0d";
                    text.innerText = "在线 (延迟: " + data.rtt + ")";
                } else {
                    dot.className = "dot offline";
                    text.style.color = "#cf1322";
                    text.innerText = "未认证 / 离线 (" + (data.msg || "无响应") + ")";
                }
            } catch(e) {
                dot.className = "dot offline";
                text.innerText = "探测异常";
            } finally {
                btn.disabled = false;
            }
        }

        async function loadInterfaces() {
            const select = document.getElementById("targetSelect");
            try {
                const res = await fetch("/api/interfaces");
                const data = await res.json();
                select.innerHTML = "";
                if (!data.interfaces || data.interfaces.length === 0) {
                    select.innerHTML = "<option value=\"\">未发现 10.x 接口</option>";
                    return;
                }
                data.interfaces.forEach(item => {
                    const opt = document.createElement("option");
                    opt.value = item.id;
                    opt.innerText = item.label + " [" + item.ip + "]";
                    select.appendChild(opt);
                });
                checkPing();
            } catch(e) {
                select.innerHTML = "<option value=\"\">加载失败</option>";
            }
        }

        async function handleLogin() {
            const targetId = document.getElementById("targetSelect").value;
            const u = document.getElementById("username").value.trim();
            const p = document.getElementById("password").value.trim();
            const isp = document.getElementById("isp").value;
            const status = document.getElementById("status");
            const btn = document.getElementById("submitBtn");

            if (!targetId || !u || !p) { alert("请选择接口并完整填写账号密码"); return; }
            btn.disabled = true;
            btn.innerText = "正在认证...";
            status.style.display = "block";
            status.className = "";
            status.innerHTML = "正在向网关提交请求...";

            try {
                const body = "target=" + encodeURIComponent(targetId) + "&username=" + encodeURIComponent(u) + "&password=" + encodeURIComponent(p) + "&isp=" + encodeURIComponent(isp);
                const res = await fetch("/api/login", {
                    method: "POST",
                    headers: { "Content-Type": "application/x-www-form-urlencoded" },
                    body: body
                });
                const data = await res.json();
                if (data.raw && data.raw.result === 1) {
                    status.className = "success";
                    status.innerHTML = "<b>认证成功！</b><br>设备: " + (data.label || "") + "<br>IP: " + (data.ip || "") + "<br>" + (data.raw.msg || "已就绪");
                } else {
                    status.className = "error";
                    status.innerHTML = "<b>认证失败：</b><br>" + (data.raw ? data.raw.msg : (data.msg || "未知错误"));
                }
            } catch (err) {
                status.className = "error";
                status.innerHTML = "<b>请求异常：</b><br>" + err.message;
            } finally {
                btn.disabled = false;
                btn.innerText = "立即认证";
                checkPing();
            }
        }
        window.onload = loadInterfaces;
    </script>
</body>
</html>]]

local function url_decode(str)
    str = string.gsub(str, "+", " ")
    return string.gsub(str, "%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)
end

local function url_encode(str)
    if str then
        str = string.gsub(str, "\n", "\r\n")
        str = string.gsub(str, "([^%w %-%_%.%~])", function(c) return string.format("%%%02X", string.byte(c)) end)
        str = string.gsub(str, " ", "+")
    end
    return str
end

local function get_local_ip(iface)
    local p = io.popen(string.format("ifstatus %s 2>/dev/null | jsonfilter -e '@[\"ipv4-address\"][0].address'", iface))
    local ip = (p:read("*a") or ""):gsub("%s+", "")
    p:close()
    return ip
end

local function get_local_10_wans()
    local p = io.popen("ubus call network.interface dump 2>/dev/null")
    local raw = p:read("*a") or ""
    p:close()

    local active = {}
    for ifname in string.gmatch(raw, '"interface"%s*:%s*"([^"]+)"') do
        if not ifname:match("^lan") and ifname ~= "loopback" and not ifname:match("^docker") then
            local ip = get_local_ip(ifname)
            if ip:match("^10%.") then
                table.insert(active, {name = ifname, ip = ip})
            end
        end
    end
    return active
end

local server = nixio.socket("inet", "stream")
server:setopt("socket", "reuseaddr", 1)
server:bind("0.0.0.0", LISTEN_PORT)
server:listen(32)

while true do
    local client = server:accept()
    if client then
        local req = ""
        while true do
            local chunk = client:recv(1024)
            if not chunk or #chunk == 0 then break end
            req = req .. chunk
            if string.find(req, "\r\n\r\n") or string.find(req, "\n\n") then break end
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

        if method == "GET" and (path == "/" or path == "/index.html") then
            local header = "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: " .. #HTML_PAGE .. "\r\nConnection: close\r\n\r\n"
            client:send(header .. HTML_PAGE)

        elseif method == "GET" and path == "/api/interfaces" then
            local list = {}
            for _, r in ipairs(REMOTE_ROUTERS) do
                local p = io.popen(string.format("curl -s --connect-timeout 2 http://%s:%s/interfaces 2>/dev/null", r.host, r.port))
                local r_json = p:read("*a") or ""
                p:close()
                for ifname, ip in string.gmatch(r_json, '{"name"%s*:%s*"([^"]+)"%s*,%s*"ip"%s*:%s*"([^"]+)"}') do
                    if ip:match("^10%.") then
                        table.insert(list, string.format('{"id":"%s:%s","label":"%s (%s)","ip":"%s"}', r.tag, ifname, r.label, ifname:upper(), ip))
                    end
                end
            end

            local local_wans = get_local_10_wans()
            for _, item in ipairs(local_wans) do
                table.insert(list, string.format('{"id":"local:%s","label":"二级路由 (%s)","ip":"%s"}', item.name, item.name:upper(), item.ip))
            end

            local json = '{"interfaces":[' .. table.concat(list, ",") .. ']}'
            client:send("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: " .. #json .. "\r\nConnection: close\r\n\r\n" .. json)

        elseif method == "GET" and path:match("^/api/ping") then
            local target = path:match("target=([^&]+)") or ""
            target = url_decode(target)
            local router_tag, iface_name = target:match("^(%w+):([%w_]+)")
            local resp_json = '{"online":false}'

            local matched_router = nil
            for _, r in ipairs(REMOTE_ROUTERS) do
                if r.tag == router_tag then matched_router = r; break end
            end

            if matched_router then
                local p = io.popen(string.format("curl -s --connect-timeout 3 'http://%s:%s/ping?iface=%s'", matched_router.host, matched_router.port, iface_name))
                resp_json = p:read("*a") or '{"online":false,"msg":"节点通信超时"}'
                p:close()
            else
                local ip = get_local_ip(iface_name or "wwan")
                if ip ~= "" then
                    local p = io.popen(string.format("ping -c 2 -W 2 -I %s baidu.com 2>/dev/null", ip))
                    local out = p:read("*a") or ""
                    p:close()
                    local rtt = out:match("avg[^=]*=%s*[%d%.]+/([%d%.]+)") or out:match("time=([%d%.]+)%s*ms")
                    if rtt then
                        resp_json = string.format('{"online":true,"rtt":"%s ms"}', rtt)
                    else
                        resp_json = '{"online":false,"msg":"未连通外网"}'
                    end
                end
            end
            client:send("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: " .. #resp_json .. "\r\nConnection: close\r\n\r\n" .. resp_json)

        elseif method == "POST" and path == "/api/login" then
            local params = {}
            for k, v in string.gmatch(body, "([^&=]+)=([^&=]*)") do params[k] = url_decode(v) end

            local target = params.target or ""
            local u, p, isp = params.username or "", params.password or "", params.isp or ""
            local router_tag, iface_name = target:match("^(%w+):([%w_]+)")
            local json_res = ""

            local matched_router = nil
            for _, r in ipairs(REMOTE_ROUTERS) do
                if r.tag == router_tag then matched_router = r; break end
            end

            if matched_router then
                local payload = string.format("iface=%s&username=%s&password=%s&isp=%s", url_encode(iface_name), url_encode(u), url_encode(p), url_encode(isp))
                local pipe = io.popen(string.format("curl -s -X POST -d '%s' http://%s:%s/login", payload, matched_router.host, matched_router.port))
                local r_resp = pipe:read("*a") or ""
                pipe:close()

                if r_resp ~= "" then
                    json_res = string.gsub(r_resp, '^{', string.format('{"label":"%s [%s]",', matched_router.label, iface_name:upper()), 1)
                else
                    json_res = string.format('{"result":0,"msg":"连接 %s 超时"}', matched_router.label)
                end
            else
                local iface = iface_name or "wwan"
                local ip = get_local_ip(iface)
                if not ip:match("^10%.") then
                    json_res = string.format('{"result":0,"msg":"二级路由 %s 未获取到 10.x 校园网 IP"}', iface)
                else
                    local acc_enc = "%2C0%2C" .. url_encode(u) .. url_encode(isp)
                    local pass_enc = url_encode(p)

                    local logout_url = string.format("https://p.njupt.edu.cn:804/eportal/portal/logout?callback=dr1003&login_method=1&user_account=drcom&user_password=123&ac_logout=1&register_mode=1&wlan_user_ip=%s&wlan_user_ipv6=&wlan_vlan_id=0&wlan_user_mac=000000000000&wlan_ac_ip=&wlan_ac_name=&jsVersion=4.5&operate=portal_logout", ip)
                    os.execute(string.format("curl -k -s --resolve p.njupt.edu.cn:804:%s --interface %s '%s' >/dev/null 2>&1", AUTH_HOST_IP, ip, logout_url))
                    nixio.nanosleep(1, 0)

                    local login_url = string.format("https://p.njupt.edu.cn:804/eportal/portal/login?callback=dr1003&login_method=1&is_base64encode=0&user_account=%s&user_password=%s&wlan_user_ip=%s&wlan_user_ipv6=&wlan_user_mac=000000000000&wlan_vlan_id=0&wlan_ac_ip=&wlan_ac_name=&jsVersion=4.5&terminal_type=1&lang=zh-cn&enable_r3=0&mac_type=0&operate=portal_login&business_type=1", acc_enc, pass_enc, ip)
                    local pipe = io.popen(string.format("curl -k -s --resolve p.njupt.edu.cn:804:%s --interface %s '%s'", AUTH_HOST_IP, ip, login_url))
                    local raw = pipe:read("*a") or ""
                    pipe:close()

                    local payload = raw:match("^dr1003%((.+)%)")
                    if payload then
                        json_res = string.format('{"result":1,"label":"二级路由 [%s]","ip":"%s","raw":%s}', iface:upper(), ip, payload)
                    else
                        json_res = string.format('{"result":0,"label":"二级路由 [%s]","ip":"%s","msg":"未收到网关返回"}', iface:upper(), ip)
                    end
                end
            end
            client:send("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: " .. #json_res .. "\r\nConnection: close\r\n\r\n" .. json_res)
        else
            client:send("HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
        end
        client:close()
    end
end