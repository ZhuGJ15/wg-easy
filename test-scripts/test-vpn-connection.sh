#!/bin/bash

set -e

echo "=========================================="
echo "wg-easy VPN 连接和流量转发测试"
echo "=========================================="
echo ""

WG_EASY_CONTAINER="wg-easy-test"
TEST_CLIENT_CONTAINER="wg-test-client"
CLIENT_CONFIG="./test-scripts/client.conf"

# 颜色输出
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

print_success() {
    echo -e "${GREEN}✓ $1${NC}"
}

print_error() {
    echo -e "${RED}✗ $1${NC}"
}

print_info() {
    echo -e "${YELLOW}$1${NC}"
}

# 检查客户端配置
check_client_config() {
    echo "[1/7] 检查客户端配置..."
    
    if [ ! -f "$CLIENT_CONFIG" ]; then
        print_error "未找到客户端配置文件: $CLIENT_CONFIG"
        echo "请先通过Web UI创建客户端并下载配置文件"
        echo "Web UI: http://localhost:51823"
        exit 1
    fi
    
    print_success "找到客户端配置文件"
    
    # 复制配置到测试容器
    docker cp "$CLIENT_CONFIG" "$TEST_CLIENT_CONTAINER:/etc/wireguard/wg0.conf"
    print_success "配置已复制到测试容器"
    echo ""
}

# 在测试客户端启动WireGuard
start_client_wireguard() {
    echo "[2/7] 启动测试客户端WireGuard..."
    
    # 停止之前的连接
    docker exec "$TEST_CLIENT_CONTAINER" wg-quick down wg0 2>/dev/null || true
    
    # 启动新连接
    if docker exec "$TEST_CLIENT_CONTAINER" wg-quick up wg0; then
        print_success "WireGuard客户端已启动"
    else
        print_error "WireGuard客户端启动失败"
        exit 1
    fi
    
    echo ""
    sleep 2
}

# 验证VPN连接状态
verify_vpn_connection() {
    echo "[3/7] 验证VPN连接状态..."
    
    echo "测试客户端WireGuard状态:"
    docker exec "$TEST_CLIENT_CONTAINER" wg show
    
    echo ""
    echo "测试客户端路由表:"
    docker exec "$TEST_CLIENT_CONTAINER" ip route show
    
    echo ""
    
    # 检查是否有到VPN网络的路由
    if docker exec "$TEST_CLIENT_CONTAINER" ip route show | grep -q "10.8.0"; then
        print_success "VPN路由已配置"
    else
        print_error "未找到VPN路由"
    fi
    
    echo ""
}

# 测试VPN内网连通性
test_internal_connectivity() {
    echo "[4/7] 测试VPN内网连通性..."
    
    # Ping服务器内网IP
    if docker exec "$TEST_CLIENT_CONTAINER" ping -c 3 -W 2 10.8.0.1; then
        print_success "可访问VPN服务器内网IP (10.8.0.1)"
    else
        print_error "无法访问VPN服务器内网IP"
    fi
    
    echo ""
}

# 测试流量转发
test_traffic_forwarding() {
    echo "[5/7] 测试流量转发..."
    
    # 通过VPN ping外部DNS
    echo "通过VPN ping 8.8.8.8:"
    if docker exec "$TEST_CLIENT_CONTAINER" ping -c 3 -W 2 8.8.8.8; then
        print_success "通过VPN可访问外部网络"
    else
        print_error "通过VPN无法访问外部网络"
    fi
    
    echo ""
    
    # 测试HTTP/HTTPS连接
    echo "通过VPN测试HTTPS连接:"
    if docker exec "$TEST_CLIENT_CONTAINER" wget -q --spider --timeout=5 --tries=2 https://1.1.1.1; then
        print_success "通过VPN可访问HTTPS网站"
    else
        print_error "通过VPN无法访问HTTPS网站"
    fi
    
    echo ""
}

# 在服务器端监控流量
monitor_server_traffic() {
    echo "[6/7] 服务器端流量监控..."
    
    echo "服务器WireGuard状态和流量统计:"
    docker exec "$WG_EASY_CONTAINER" wg show
    
    echo ""
    echo "服务器iptables计数:"
    docker exec "$WG_EASY_CONTAINER" iptables -t nat -L POSTROUTING -n -v 2>/dev/null || echo "无法获取iptables统计"
    
    echo ""
}

# 清理和总结
cleanup_and_summary() {
    echo "[7/7] 测试完成与清理..."
    
    echo ""
    echo "是否停止WireGuard客户端? (y/n)"
    read -r response
    if [ "$response" = "y" ] || [ "$response" = "Y" ]; then
        docker exec "$TEST_CLIENT_CONTAINER" wg-quick down wg0 2>/dev/null || true
        print_success "WireGuard客户端已停止"
    fi
    
    echo ""
    echo "=========================================="
    echo "测试总结"
    echo "=========================================="
    print_info "检查清单:"
    echo "  ✓ WireGuard服务器运行"
    echo "  ✓ WireGuard客户端连接"
    echo "  ✓ VPN内网连通性"
    echo "  ✓ 流量转发到外网"
    echo "  ✓ NAT地址转换"
    echo ""
    print_info "调试命令:"
    echo "  查看服务器日志: docker logs -f $WG_EASY_CONTAINER"
    echo "  服务器抓包: docker exec $WG_EASY_CONTAINER tcpdump -i wg0"
    echo "  客户端抓包: docker exec $TEST_CLIENT_CONTAINER tcpdump -i wg0"
    echo "  查看iptables: docker exec $WG_EASY_CONTAINER iptables -L -n -v"
    echo ""
}

# 主函数
main() {
    check_client_config
    start_client_wireguard
    verify_vpn_connection
    test_internal_connectivity
    test_traffic_forwarding
    monitor_server_traffic
    cleanup_and_summary
    
    echo ""
    print_success "VPN流量转发测试完成！"
    echo ""
}

main "$@"
