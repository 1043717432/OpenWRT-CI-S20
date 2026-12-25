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

# ── 把 Docker 版集客AC 镜像(tearsful/gecoosac, arm64) 预装进固件 ────────────────
# 在构建机(GitHub Runner, 有 docker)上拉取 arm64 镜像存成 tar 放进 files 覆盖层，
# 固件里就自带 /root/gecoosac.tar；首次开机由 init.d 脚本等 dockerd 起来后 load 并启动容器。
# 全程容错：拉取失败只跳过这步，绝不让固件编译失败。
GECOOSAC_IMAGE="tearsful/gecoosac:latest"
GECOOSAC_TAR="./files/root/gecoosac.tar"
if command -v docker >/dev/null 2>&1; then
	mkdir -p ./files/root
	if docker pull --platform linux/arm64 "$GECOOSAC_IMAGE" >/dev/null 2>&1; then
		docker save "$GECOOSAC_IMAGE" -o "$GECOOSAC_TAR" 2>/dev/null \
			&& echo "[PRIVATE] 已把 $GECOOSAC_IMAGE (arm64) 打包进固件: $GECOOSAC_TAR" \
			|| echo "[PRIVATE][warn] docker save 失败，跳过 gecoosac 镜像预装"
	else
		echo "[PRIVATE][warn] 拉取 $GECOOSAC_IMAGE arm64 失败，跳过镜像预装(不影响固件)"
	fi
else
	echo "[PRIVATE][warn] 构建机没有 docker，跳过 gecoosac 镜像预装"
fi

# 首次开机加载并启动容器(等 dockerd 就绪, 后台运行不阻塞启动; 只做一次)
if [ -f "$GECOOSAC_TAR" ]; then
	mkdir -p ./files/etc/init.d
	cat > ./files/etc/init.d/gecoosac-bootstrap <<'BOOT'
#!/bin/sh /etc/rc.common
# 开机把预置的 Docker 版集客AC 镜像载入并启动一次(host 网络, 掉线自启)。
START=99
boot() {
	( # 后台执行，别卡住系统启动
		i=0
		while [ ! -S /var/run/docker.sock ] && [ "$i" -lt 120 ]; do sleep 3; i=$((i+3)); done
		[ -S /var/run/docker.sock ] || exit 0
		if [ -f /root/gecoosac.tar ] && ! docker image inspect tearsful/gecoosac:latest >/dev/null 2>&1; then
			docker load -i /root/gecoosac.tar >/dev/null 2>&1
		fi
		if ! docker ps -a --format '{{.Names}}' | grep -qx gecoosac; then
			docker run -d --name gecoosac --network host --restart unless-stopped tearsful/gecoosac:latest >/dev/null 2>&1
		fi
	) &
}
BOOT
	chmod 0755 ./files/etc/init.d/gecoosac-bootstrap
	# 开机自启软链
	mkdir -p ./files/etc/rc.d
	ln -sf ../init.d/gecoosac-bootstrap ./files/etc/rc.d/S99gecoosac-bootstrap 2>/dev/null || true
fi
