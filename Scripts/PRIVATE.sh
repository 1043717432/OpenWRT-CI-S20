#!/bin/bash
# S20 私有扩展：由 Scripts/Packages.sh 末尾 source，工作目录为 ./wrt/。
# 只放上游 feeds 里没有的插件和 S20 专属修正，避免与上游 Packages.sh 冲突。

# Lucky（仓库内含 luci-app-lucky/ 与 lucky/ 两个包目录）。
# 不能用 "pkg" 模式：仓库会被克隆到 ./package/luci-app-lucky，其中同名子目录 luci-app-lucky
# 复制到 ./package/ 时正好落在克隆目录自身，随后整目录被删除，导致 luci-app-lucky 丢失。
UPDATE_PACKAGE "lucky" "gdy666/luci-app-lucky" "main"
# eMMC 健康检测（仓库根目录即包）
UPDATE_PACKAGE "emmc-health" "adminchenyu/eMMC-Health" "main"
# AdGuard Home（含核心二进制选项）、IPTV 组播、NPS 客户端：沿用 small-package
UPDATE_PACKAGE "adguardhome" "kenzok8/small-package" "main" "pkg"
UPDATE_PACKAGE "iptvhelper" "kenzok8/small-package" "main" "pkg"
UPDATE_PACKAGE "nps" "kenzok8/small-package" "main" "pkg"
UPDATE_PACKAGE "luci-app-npc" "kenzok8/small-package" "main" "pkg"

# eMMC-Health 依赖的 luci-js-deps 在本源码树中不存在（与 ZqinKing/wrt_release 处理一致：移除该依赖）。
EMMC_MK="./package/eMMC-Health/Makefile"
if [ -f "$EMMC_MK" ]; then
	sed -i '/^[[:space:]]*DEPENDS:=/ s/[[:space:]]*+luci-js-deps//g' "$EMMC_MK"
fi

# MTK 硬件加速默认值：首次启动开启软/硬件流量卸载（HNAT/PPE）和 Wi-Fi WED 卸载。
mkdir -p ./files/etc/uci-defaults
cat > ./files/etc/uci-defaults/99-s20-offload <<'OFFLOAD'
#!/bin/sh
uci -q set firewall.@defaults[0].flow_offloading='1'
uci -q set firewall.@defaults[0].flow_offloading_hw='1'
uci -q commit firewall
grep -q 'wed_enable' /etc/modules.conf 2>/dev/null || echo 'options mt7915e wed_enable=Y' >> /etc/modules.conf
exit 0
OFFLOAD
chmod 0755 ./files/etc/uci-defaults/99-s20-offload
