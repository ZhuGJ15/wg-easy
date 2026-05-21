#!/bin/bash

set -e

echo "=========================================="
echo "wg-easy 流量转发测试环境配置"
echo "=========================================="
echo ""

# 检查Docker和Docker Compose是否安装
check_dependencies() {
    echo "[1/6] 检查依赖..."
    if ! command -v docker &> /dev/null; then
        echo "错误: Docker 未安装"
        exit 1
    fi
    if ! command -v docker-compose &> /dev/null && ! docker compose version &> /dev/null; then
        echo "错误: Docker Compose 未安装"
        exit 1
    fi
    echo "✓ 依赖检查通过"
    echo ""
}

# 构建并启动测试环境
start_test_environment() {
    echo "[2/6] 启动测试环境..."
    
    # 使用Docker Compose v2语法
    if docker compose version &> /dev/null; then
        docker compose -f docker-compose.test.yml up -d --build
    else
        docker-compose -f docker-compose.test.yml up -d --build
    fi
    
    echo "✓ 测试环境启动中..."
    echo ""
}

# 等待服务就绪
wait_for_service() {
    echo "[3/6] 等待wg-easy服务就绪..."
    local max_attempts=30
    local attempt=1
    
    while [ $attempt -le $max_attempts ]; do
        if docker logs wg-easy-test 2>&1 | grep -q "Listening"; then
            echo "✓ wg-easy服务已就绪"
            echo ""
            return 0
        fi
        echo "  等待中... ($attempt/$max_attempts)"
        sleep 3
        attempt=$((attempt + 1))
    done
    
    echo "错误: 服务启动超时"
    docker logs wg-easy-test
    exit 1
}

# 运行单元测试
run_unit_tests() {
    echo "[4/6] 运行单元测试..."
    if [ -d "src" ]; then
        cd src && pnpm install && pnpm test:unit && cd ..
    else
        echo "跳过: 源码目录不存在"
    fi
    echo ""
}

# 验证网络配置
verify_network() {
    echo "[5/6] 验证网络配置..."
    
    echo ""
    echo "检查WireGuard接口状态:"
    docker exec wg-easy-test wg show || echo "wg命令执行失败，可能WireGuard还未启动"
    
    echo ""
    echo "检查iptables NAT规则:"
    docker exec wg-easy-test iptables -t nat -L -n -v 2>/dev/null || echo "iptables检查失败"
    
    echo ""
    echo "检查FORWARD链规则:"
    docker exec wg-easy-test iptables -L FORWARD -n -v 2>/dev/null || echo "FORWARD链检查失败"
    
    echo ""
    echo "✓ 网络配置验证完成"
    echo ""
}

# 显示访问信息
show_access_info() {
    echo "[6/6] 测试环境准备完成！"
    echo ""
    echo "=========================================="
    echo "访问信息:"
    echo "=========================================="
    echo "Web UI:     http://localhost:51823"
    echo "用户名:     test"
    echo "密码:       test1234"
    echo "WireGuard:  UDP 51822"
    echo ""
    echo "管理命令:"
    echo "  查看日志:  docker compose -f docker-compose.test.yml logs -f"
    echo "  进入容器:  docker exec -it wg-easy-test sh"
    echo "  停止环境:  docker compose -f docker-compose.test.yml down"
    echo "  清理数据:  docker compose -f docker-compose.test.yml down -v"
    echo ""
    echo "下一步:"
    echo "  1. 打开 http://localhost:51823 访问Web UI"
    echo "  2. 创建一个测试客户端"
    echo "  3. 使用 test-scripts/test-traffic.sh 验证流量转发"
    echo "=========================================="
    echo ""
}

# 主函数
main() {
    check_dependencies
    start_test_environment
    wait_for_service
    run_unit_tests
    verify_network
    show_access_info
}

main "$@"
