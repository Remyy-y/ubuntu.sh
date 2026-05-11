#!/bin/bash

# ==========================================
# Ubuntu 实用工具箱脚本
# ==========================================

if [ "$EUID" -ne 0 ]; then
  echo "请使用 sudo 或 root 权限运行此脚本"
  exit 1
fi

# ==========================================
# 功能 1: 安装 Sing-box (Beta)
# ==========================================
function install_singbox() {
    echo "====================================="
    echo "正在安装 Sing-box (Beta)..."
    echo "====================================="
    
    sudo apt update -y
    sudo curl -fsSL https://sing-box.app/gpg.key -o /etc/apt/keyrings/sagernet.asc
    sudo chmod a+r /etc/apt/keyrings/sagernet.asc
    
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/sagernet.asc] https://deb.sagernet.org/ * *" | \
      sudo tee /etc/apt/sources.list.d/sagernet.list > /dev/null
      
    sudo apt update
    sudo apt install sing-box-beta -y
    sudo systemctl enable sing-box
    
    echo "-------------------------------------"
    echo "✅ Sing-box 安装并设置开机自启完成！"
    echo "-------------------------------------"
    read -p "按回车键返回主菜单..."
}

# ==========================================
# 功能 2: 互动式端口转发 (nftables)
# ==========================================
function setup_port_forwarding() {
    echo "====================================="
    echo "       配置互动式端口转发 (DNAT)       "
    echo "====================================="

    # 1. 互动式获取用户输入
    read -p "1. 请输入【本机监听端口】 (例如 8080): " local_port
    read -p "2. 请输入【目标 IP 地址】 (例如 8.8.8.8): " dest_ip
    read -p "3. 请输入【目标端口】 (例如 53): " dest_port
    read -p "4. 请选择协议 [1: TCP, 2: UDP, 3: TCP+UDP] (默认 3): " proto_choice

    # 基础输入校验
    if [[ -z "$local_port" || -z "$dest_ip" || -z "$dest_port" ]]; then
        echo "❌ 输入不完整，配置已取消。"
        sleep 2
        return
    fi

    echo ">> 正在安装并启动 nftables..."
    sudo apt install nftables -y >/dev/null 2>&1
    sudo systemctl enable nftables >/dev/null 2>&1
    sudo systemctl start nftables

    echo ">> 正在开启内核 IPv4 转发..."
    sudo sysctl -w net.ipv4.ip_forward=1 >/dev/null
    sudo sed -i 's/#net.ipv4.ip_forward=1/net.ipv4.ip_forward=1/g' /etc/sysctl.conf

    echo ">> 正在配置 nftables 规则..."
    
    # 创建必要的表和链 (忽略已存在的报错)
    sudo nft add table ip nat 2>/dev/null || true
    sudo nft add chain ip nat prerouting { type nat hook prerouting priority dstnat \; } 2>/dev/null || true
    sudo nft add chain ip nat postrouting { type nat hook postrouting priority srcnat \; } 2>/dev/null || true

    # 根据选择添加 DNAT (端口转发) 规则
    if [[ "$proto_choice" == "1" || "$proto_choice" == "3" || -z "$proto_choice" ]]; then
        sudo nft add rule ip nat prerouting tcp dport "$local_port" dnat to "$dest_ip:$dest_port"
    fi
    if [[ "$proto_choice" == "2" || "$proto_choice" == "3" || -z "$proto_choice" ]]; then
        sudo nft add rule ip nat prerouting udp dport "$local_port" dnat to "$dest_ip:$dest_port"
    fi

    # 添加 SNAT (伪装) 规则，确保流量能原路返回
    DEFAULT_IFACE=$(ip route show default | awk '/default/ {print $5}')
    if [ -n "$DEFAULT_IFACE" ]; then
        # 避免重复添加伪装规则
        sudo nft add rule ip nat postrouting oifname "$DEFAULT_IFACE" masquerade 2>/dev/null || true
    fi

    # 保存规则使其持久化
    sudo nft list ruleset > /etc/nftables.conf

    echo "-------------------------------------"
    echo "✅ 端口转发配置成功！"
    echo "📡 规则: 本机端口 $local_port  ===>  $dest_ip:$dest_port"
    echo "-------------------------------------"
    read -p "按回车键返回主菜单..."
}

# ==========================================
# 主菜单逻辑
# ==========================================
function show_menu() {
    while true; do
        clear
        echo "==============================================="
        echo "           Ubuntu 环境配置辅助工具箱           "
        echo "==============================================="
        echo "  1. 安装 Sing-box (Beta版)                    "
        echo "  2. 添加端口转发 (互动式输入 IP 和端口)       "
        echo "  0. 退出脚本                                  "
        echo "==============================================="
        read -p "请输入对应数字并按回车 [0-2]: " choice

        case $choice in
            1)
                install_singbox
                ;;
            2)
                setup_port_forwarding
                ;;
            0)
                echo "退出脚本。祝您使用愉快！"
                exit 0
                ;;
            *)
                echo "❌ 无效的选项，请重新输入！"
                sleep 2
                ;;
        esac
    done
}

# 运行主菜单
show_menu
