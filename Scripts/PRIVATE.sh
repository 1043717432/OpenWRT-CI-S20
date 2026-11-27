#!/bin/bash
# S20 私有扩展：由 Scripts/Packages.sh 末尾 source，工作目录为 ./wrt/。
# 只放上游 feeds 里没有的插件和 S20 专属修正，避免与上游 Packages.sh 冲突。

# Lucky（仓库内含 luci-app-lucky/ 与 lucky/ 两个包目录）。
# 不能用 "pkg" 模式：仓库会被克隆到 ./package/luci-app-lucky，其中同名子目录 luci-app-lucky
# 复制到 ./package/ 时正好落在克隆目录自身，随后整目录被删除，导致 luci-app-lucky 丢失。
UPDATE_PACKAGE "lucky" "gdy666/luci-app-lucky" "main"
# eMMC 健康检测（仓库根目录即包）
UPDATE_PACKAGE "emmc-health" "adminchenyu/eMMC-Health" "main"
# OpenClaw AI 网关 LuCI 插件（仓库根目录即包）
UPDATE_PACKAGE "openclaw" "10000ge10000/luci-app-openclaw" "main"
# AdGuard Home（含核心二进制选项）、IPTV 组播、NPS 客户端：沿用 small-package
UPDATE_PACKAGE "adguardhome" "kenzok8/small-package" "main" "pkg"
UPDATE_PACKAGE "iptvhelper" "kenzok8/small-package" "main" "pkg"
UPDATE_PACKAGE "nps" "kenzok8/small-package" "main" "pkg"
UPDATE_PACKAGE "luci-app-npc" "kenzok8/small-package" "main" "pkg"

# luci-app-openclaw 是纯脚本包，但其 Makefile 没有定义 Build/Compile，
# 完整固件编译时会回落到默认规则执行 make 并报 "no makefile found"。
OPENCLAW_MK="./package/luci-app-openclaw/Makefile"
if [ -f "$OPENCLAW_MK" ] && ! grep -q '^define Build/Compile' "$OPENCLAW_MK"; then
	awk '/^\$\(eval \$\(call BuildPackage/ && !done { print "define Build/Compile"; print "endef"; print ""; done = 1 } { print }' \
		"$OPENCLAW_MK" > "$OPENCLAW_MK.tmp" && mv -f "$OPENCLAW_MK.tmp" "$OPENCLAW_MK"
	grep -q '^define Build/Compile' "$OPENCLAW_MK" && echo "luci-app-openclaw: injected empty Build/Compile" \
		|| { echo "luci-app-openclaw: failed to inject Build/Compile" >&2; exit 1; }
fi

# OpenClaw 依赖写成了 ABI 包名 libstdcpp6，本源码树中 Kconfig 符号为 libstdcpp，改正以免插件被静默剔除。
if [ -f "$OPENCLAW_MK" ]; then
	sed -i 's/+libstdcpp6/+libstdcpp/' "$OPENCLAW_MK"
fi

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
