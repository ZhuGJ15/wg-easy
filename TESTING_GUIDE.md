# wg-easy 流量转发测试指南

本指南介绍如何在本地Docker环境中设置和验证wg-easy的流量转发功能。

## 快速开始

### 1. 启动测试环境

```bash
# 给脚本添加执行权限
chmod +x test-scripts/*.sh

# 启动测试环境
./test-scripts/setup.sh
```

### 2. 访问Web UI

打开浏览器访问: http://localhost:51823

- 用户名: `test`
- 密码: `test1234`

### 3. 创建测试客户端

1. 登录Web UI
2. 点击 "New" 创建新客户端
3. 输入客户端名称（如: `test-client`）
4. 点击 "Create"
5. 下载配置文件，保存为 `test-scripts/client.conf`

### 4. 运行流量转发测试

```bash
# 基础测试（验证服务器配置）
./test-scripts/test-traffic.sh

# 完整VPN连接测试（需要先创建客户端）
./test-scripts/test-vpn-connection.sh
```

## 测试环境架构

```
┌─────────────────────────────────────────────────────────────┐
│                      Docker Network                          │
│                    (10.42.43.0/24)                          │
│                                                              │
│  ┌─────────────────────┐         ┌─────────────────────┐    │
│  │  wg-easy-test       │         │  wg-test-client     │    │
│  │  (VPN Server)       │◄───────►│  (VPN Client)      │    │
│  │  10.42.43.42        │  Wire-  │  10.42.43.100      │    │
│  │                     │  Guard  │                     │    │
│  │  Ports:             │  Tunnel │                     │    │
│  │  - 51822 (UDP)      │         │                     │    │
│  │  - 51823 (TCP/UI)  │         │                     │    │
│  └─────────────────────┘         └─────────────────────┘    │
│           │                                              │
│           │ NAT/Forwarding                              │
│           ▼                                              │
│  ┌─────────────────────────────────────────────────┐    │
│                  Host Network / Internet               │
└─────────────────────────────────────────────────────────┘
```

## 测试脚本说明

### 1. setup.sh

设置完整的测试环境，包括：
- 构建并启动Docker容器
- 初始化wg-easy配置
- 运行单元测试
- 验证网络配置

### 2. test-traffic.sh

基础网络配置验证：
- 检查容器状态
- 验证WireGuard配置
- 检查iptables规则
- 测试网络连通性

### 3. test-vpn-connection.sh

完整的VPN流量转发测试：
- 配置WireGuard客户端
- 建立VPN连接
- 测试内网连通性
- 验证流量转发到外网
- 监控流量统计

## 手动调试命令

### 查看服务器日志

```bash
docker logs -f wg-easy-test
```

### 检查WireGuard状态

```bash
# 服务器端
docker exec wg-easy-test wg show

# 客户端
docker exec wg-test-client wg show
```

### 检查iptables规则

```bash
# 查看NAT规则
docker exec wg-easy-test iptables -t nat -L -n -v

# 查看FORWARD链
docker exec wg-easy-test iptables -L FORWARD -n -v

# 查看防火墙链
docker exec wg-easy-test iptables -L WG_CLIENTS -n -v
```

### 网络抓包

```bash
# 在服务器端抓VPN接口包
docker exec wg-easy-test tcpdump -i wg0

# 在服务器端抓物理接口包
docker exec wg-easy-test tcpdump -i eth0

# 抓特定端口
docker exec wg-easy-test tcpdump -i any port 51820
```

### 检查路由表

```bash
docker exec wg-easy-test ip route show
docker exec wg-test-client ip route show
```

## 流量转发验证关键点

### 1. WireGuard接口

```bash
# 应该看到wg0接口
docker exec wg-easy-test ip link show wg0
```

### 2. IP转发启用

```bash
# 应该返回1
docker exec wg-easy-test sysctl -n net.ipv4.ip_forward
docker exec wg-easy-test sysctl -n net.ipv6.conf.all.forwarding
```

### 3. iptables NAT规则

```bash
# 应该看到MASQUERADE规则
docker exec wg-easy-test iptables -t nat -L POSTROUTING
```

预期输出类似：
```
Chain POSTROUTING (policy ACCEPT)
target     prot opt source               destination         
MASQUERADE  all  --  10.8.0.0/24          0.0.0.0/0           
```

### 4. FORWARD链规则

```bash
# 应该看到允许wg0转发的规则
docker exec wg-easy-test iptables -L FORWARD
```

## 常见问题排查

### 问题1: WireGuard无法启动

**症状**: `wg show` 没有输出

**解决**:
```bash
# 查看详细日志
docker logs wg-easy-test

# 检查内核模块
lsmod | grep wireguard
```

### 问题2: 客户端无法连接

**症状**: 握手超时

**检查**:
```bash
# 检查UDP端口是否监听
docker exec wg-easy-test netstat -ulnp

# 检查防火墙
docker exec wg-easy-test iptables -L INPUT -n -v
```

### 问题3: 无法访问外网

**症状**: VPN已连接但无法ping通8.8.8.8

**检查**:
```bash
# 检查IP转发
docker exec wg-easy-test sysctl net.ipv4.ip_forward

# 检查NAT规则
docker exec wg-easy-test iptables -t nat -L -n -v

# 检查FORWARD链
docker exec wg-easy-test iptables -L FORWARD -n -v
```

## 清理环境

```bash
# 停止容器并保留数据
docker compose -f docker-compose.test.yml down

# 完全清理（删除数据卷）
docker compose -f docker-compose.test.yml down -v

# 清理所有
docker compose -f docker-compose.test.yml down -v --rmi all
```

## 单元测试

运行项目的单元测试：

```bash
cd src
pnpm install
pnpm test:unit
```

当前单元测试覆盖：
- 密码哈希验证
- 防火墙规则解析
- IP地址验证

## 开发模式

使用开发配置运行：

```bash
# 使用项目根目录的dev配置
docker compose -f docker-compose.dev.yml up --build
```
