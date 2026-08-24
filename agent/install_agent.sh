#!/bin/sh
# OpenWrt NJUPT Portal Cluster - Agent 一键安装脚本

set -e

INSTALL_DIR="/root/portal"
INIT_FILE="/etc/init.d/portal_agent"

echo "=== 开始安装 Portal Agent 节点 ==="

# 1. 创建运行目录
mkdir -p "$INSTALL_DIR"

# 2. 复制/同步脚本文件
if [ -f "./portal_agent.lua" ]; then
    cp ./portal_agent.lua "$INSTALL_DIR/portal_agent.lua"
elif [ -f "$INSTALL_DIR/portal_agent.lua" ]; then
    echo "使用已存在的 $INSTALL_DIR/portal_agent.lua"
else
    echo "错误：未找到 portal_agent.lua，请确保文件在当前目录或 $INSTALL_DIR 目录！"
    exit 1
fi
chmod +x "$INSTALL_DIR/portal_agent.lua"

# 3. 安装 procd 服务脚本
if [ -f "./portal_agent.init" ]; then
    cp ./portal_agent.init "$INIT_FILE"
elif [ -f "$INIT_FILE" ]; then
    echo "使用已存在的 $INIT_FILE"
else
    echo "写入默认 init 守护脚本到 $INIT_FILE ..."
    cat << 'EOF' > "$INIT_FILE"
#!/bin/sh /etc/rc.common

USE_PROCD=1
START=99
STOP=10

PROG="/usr/bin/lua"
ARGS="/root/portal/portal_agent.lua"

start_service() {
    procd_open_instance portal_agent
    procd_set_param command $PROG $ARGS
    procd_set_param respawn 3600 2 0
    procd_set_param stdout 1
    procd_set_param stderr 1
    procd_close_instance
}

stop_service() {
    killall -9 lua 2>/dev/null
}

restart() {
    stop
    start
}
EOF
fi
chmod +x "$INIT_FILE"

# 4. 清理旧的残留自启与进程
sed -i '/portal_agent.lua/d' /etc/rc.local 2>/dev/null || true
sed -i '/server.lua/d' /etc/rc.local 2>/dev/null || true
killall -9 lua 2>/dev/null || true

# 5. 启用并启动服务
echo "正在启用开机自启并启动服务..."
$INIT_FILE enable
$INIT_FILE restart

echo "=== Agent 节点安装完成！监听端口: 8083 ==="