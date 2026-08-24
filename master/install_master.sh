#!/bin/sh
# OpenWrt NJUPT Portal Cluster - Master 一键安装脚本

set -e

INSTALL_DIR="/root/portal_auth"
INIT_FILE="/etc/init.d/portal_master"

echo "=== 开始安装 Portal Master 主控中心 ==="

# 1. 创建主控运行目录
mkdir -p "$INSTALL_DIR"

# 2. 复制/同步脚本文件
if [ -f "./portal_master.lua" ]; then
    cp ./portal_master.lua "$INSTALL_DIR/portal_master.lua"
elif [ -f "$INSTALL_DIR/portal_master.lua" ]; then
    echo "使用已存在的 $INSTALL_DIR/portal_master.lua"
else
    echo "错误：未找到 portal_master.lua，请确保文件在当前目录或 $INSTALL_DIR 目录！"
    exit 1
fi
chmod +x "$INSTALL_DIR/portal_master.lua"

# 3. 安装 procd 服务脚本
if [ -f "./portal_master.init" ]; then
    cp ./portal_master.init "$INIT_FILE"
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
ARGS="/root/portal_auth/portal_master.lua"

start_service() {
    procd_open_instance portal_master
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
sed -i '/portal_master.lua/d' /etc/rc.local 2>/dev/null || true
sed -i '/server.lua/d' /etc/rc.local 2>/dev/null || true
killall -9 lua 2>/dev/null || true

# 5. 启用并启动服务
echo "正在启用开机自启并启动服务..."
$INIT_FILE enable
$INIT_FILE restart

echo "=== Master 主控中心安装完成！Web UI 访问端口: 8082 ==="