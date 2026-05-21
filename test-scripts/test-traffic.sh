#!/bin/bash

set -e

echo "=========================================="
echo "wg-easy 流量转发验证测试"
echo "=========================================="
echo ""

WG_EASY_CONTAINER="wg-easy-test"
TEST_CLIENT_CONTAINER="wg-test-client"

# 颜色输出
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

print_success() {
    echo -e "${GREEN}✓ $1${NC}"
}

print_error() {
    echo -e "${RED}✗ $1${NC}"
}

print_info() {
    echo -e "${YELLOW}$1${NC}"
}

# 检查容器状态
check_containers() {
    echo "[1/8] 检查容器状态..."
    
    if ! docker ps --format '{{.Names}}' | grep -q "^${WG_EASY_CONTAINER}\$"; then
        print_error "容器 ${WG_EASY_CONTAINER} 未运行"
        echo "请先运行: ./setup.sh"
        exit 1
    fi
    
    if ! docker ps --format '{{.Names}}' | grep -q "^${TEST_CLIENT_CONTAINER}\$"; then
        print_error "容器 ${TEST_CLIENT_CONTAINER} 未运行"
        exit 1
    fi
    
    print_success "容器状态正常"
    echo ""
}

# 获取客户端配置
get_client_config() {
    echo "[2/8] 获取WireGuard客户端配置..."
    
    # 使用API创建测试客户端（简化版，实际需要通过Web UI或API）
    echo "请先通过Web UI创建一个测试客户端，然后将配置保存到 test-scripts/client.conf"
    echo "Web UI: http://localhost:51823"
    echo ""
    
    if [ ! -f "test-scripts/client.conf" ]; then
        print_info "未找到客户端配置文件，跳过WireGuard连接测试"
        echo "创建客户端后重新运行此脚本"
        CLIENT_CONFIG_EXISTS=false
    else
        print_success "找到客户端配置文件"
        CLIENT_CONFIG_EXISTS=true
    fi
    echo ""
}

# 验证服务器端配置
verify_server_config() {
    echo "[3/8] 验证服务器端WireGuard配置..."
    
    # 检查WireGuard接口
    if docker exec $WG_EASY_CONTAINER wg show &> /dev/null; then
        print_success "WireGuard接口正常运行"
        echo ""
        echo "WireGuard状态:"
        docker exec $WG_EASY_CONTAINER wg show
        echo ""
    else
        print_error "WireGuard接口未运行"
    fi
    
    # 检查iptables规则
    echo "检查iptables NAT规则:"
    if docker exec $WG_EASY_CONTAINER iptables -t nat -L POSTROUTING -n -v 2>/dev/null | grep -q "MASQUERADE"; then
        print_success "NAT MASQUERADE规则已配置"
    else
        print_error "未找到NAT MASQUERADE规则"
    fi
    
    echo ""
    echo "检查FORWARD链规则:"
    if docker exec $WG_EASY_CONTAINER iptables -L FORWARD -n -v 2>/dev/null | grep -q "wg0"; then
        print_success "FORWARD链规则已配置"
    else
        print_error "未找到FORWARD链规则"
    fi
    
    echo ""
}

# 验证IP转发
verify_ip_forward() {
    echo "[4/8] 验证IP转发功能..."
    
    # 检查IPv4转发
    IPV4_FORWARD=$(docker exec $WG_EASY_CONTAINER sysctl -n net.ipv4.ip_forward 2>/dev/null || echo "0")
    if [ "$IPV4_FORWARD" = "1" ]; then
        print_success "IPv4转发已启用"
    else
        print_error "IPv4转发未启用 (当前值: $IPV4_FORWARD)"
    fi
    
    # 检查IPv6转发
    IPV6_FORWARD=$(docker exec $WG_EASY_CONTAINER sysctl -n net.ipv6.conf.all.forwarding 2>/dev/null || echo "0")
    if [ "$IPV6_FORWARD" = "1" ]; then
        print_success "IPv6转发已启用"
    else
        print_error "IPv6转发未启用 (当前值: $IPV6_FORWARD)"
    fi
    
    echo ""
}

# 网络连通性测试
test_connectivity() {
    echo "[5/8] 网络连通性测试..."
    
    # 从wg-easy容器测试外部连接
    echo "从wg-easy测试外部网络连接..."
    if docker exec $WG_EASY_CONTAINER ping -c 2 -W 2 8.8.8.8 &> /dev/null; then
        print_success "wg-easy容器可访问外部网络 (8.8.8.8)"
    else
        print_error "wg-easy容器无法访问外部网络"
    fi
    
    if docker exec $WG_EASY_CONTAINER wget -q --spider --timeout=2 https://1.1.1.1 2>/dev/null; then
        print_success "wg-easy容器可访问HTTPS (1.1.1.1)"
    else
        print_error "wg-easy容器无法访问HTTPS"
    fi
    
    echo ""
}

# 检查网络接口
check_interfaces() {
    echo "[6/8] 检查网络接口..."
    
    echo "wg-easy容器网络接口:"
    docker exec $WG_EASY_CONTAINER ip addr show 2>/dev/null | grep -E "^[0-9]+: |inet " || echo "无法获取接口信息"
    
    echo ""
    if docker exec $WG_EASY_CONTAINER ip link show wg0 &> /dev/null; then
        print_success "wg0接口存在"
    else
        print_error "wg0接口不存在"
    fi
    
    echo ""
}

# 测试容器间通信
test_container_comms() {
    echo "[7/8] 测试容器间通信..."
    
    # 获取wg-easy的IP地址
    WG_EASY_IP=$(docker inspect -f '{{range.NetworkSettings.Networks}}{{.IPAddress}}{{end}}' $WG_EASY_CONTAINER 2>/dev/null || echo "")
    
    if [ -n "$WG_EASY_IP" ]; then
        echo "wg-easy容器IP: $WG_EASY_IP"
        
        if docker exec $TEST_CLIENT_CONTAINER ping -c 2 -W 2 "$WG_EASY_IP" &> /dev/null; then
            print_success "测试客户端可访问wg-easy"
        else
            print_error "测试客户端无法访问wg-easy"
        fi
    fi
    
    echo ""
}

# 生成测试报告
generate_report() {
    echo "[8/8] 生成测试报告..."
    echo ""
    echo "=========================================="
    echo "测试结果摘要"
    echo "=========================================="
    
    echo ""
    print_info "关键配置检查点:"
    echo "  1. WireGuard接口: $(docker exec $WG_EASY_CONTAINER wg show &>/dev/null && echo "运行中" || echo "未运行")"
    echo "  2. IP转发: $(docker exec $WG_EASY_CONTAINER sysctl -n net.ipv4.ip_forward 2>/dev/null)"
    echo "  3. NAT规则: $(docker exec $WG_EASY_CONTAINER iptables -t nat -L POSTROUTING -n 2>/dev/null | grep -c "MASQUERADE" || echo "0") 条"
    echo "  4. FORWARD规则: $(docker exec $WG_EASY_CONTAINER iptables -L FORWARD -n 2>/dev/null | grep -c "wg0" || echo "0") 条"
    
    echo ""
    echo "=========================================="
    echo "下一步操作:"
    echo "=========================================="
    echo "1. 通过Web UI创建客户端: http://localhost:51823"
    echo "2. 下载客户端配置到 test-scripts/client.conf"
    echo "3. 运行 ./test-scripts/test-vpn-connection.sh 进行完整VPN测试"
    echo ""
}

# 主函数
main() {
    check_containers
    get_client_config
    verify_server_config
    verify_ip_forward
    test_connectivity
    check_interfaces
    test_container_comms
    generate_report
    
    echo ""
    print_success "基础测试完成！"
    echo ""
}

main "$@"
