#!/usr/bin/env bash
# 讓沒有顯示卡的 Linux 機器能用 Forward+ 截圖與錄影：裝軟體 Vulkan、虛擬螢幕、ffmpeg、Godot，再匯入專案。
# 用法：tools/cloud/setup.sh [--sparse] [--no-import]
#   --sparse     把遊戲用不到的附件、票據圖、美術原稿從工作目錄拿掉（省約 3 GB；空間不夠時才用）
#   --no-import  只裝工具，不匯入
# 可以重跑：做過的步驟會略過。Godot 裝在 NEST_EGG_GODOT_DIR（預設 /opt/godot-<版本>，寫不進去就用 ~/.local/share）。
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
source tools/cloud/common.sh

# 官方發行檔的 SHA-256；下載後另外對過官方 SHA512-SUMS.txt（2026-12-24）。換版本時兩個一起改。
GODOT_ZIP="Godot_v${GODOT_VERSION}_linux.x86_64.zip"
GODOT_URL="https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/${GODOT_ZIP}"
GODOT_ZIP_SHA256="cadd3204e728a35d3f13adb7fd0d7902636b79f6b95c40c265eb73b6c35329e4"
PACKAGES=(mesa-vulkan-drivers libvulkan1 vulkan-tools xvfb xauth ffmpeg unzip curl)

SPARSE=0
IMPORT=1
for argument in "$@"; do
	case "$argument" in
		--sparse) SPARSE=1 ;;
		--no-import) IMPORT=0 ;;
		-h|--help) sed -n '2,7p' "${BASH_SOURCE[0]}"; exit 0 ;;
		*) cloud_fail "不認得的參數：$argument" 2 ;;
	esac
done

as_root() {
	if [ "$(id -u)" -eq 0 ]; then "$@"
	elif command -v sudo >/dev/null 2>&1; then sudo "$@"
	else cloud_fail "安裝套件需要 root 或 sudo：$*"
	fi
}

# 每一步都印出花了幾秒，README 的數字就是從這裡來的。
step() {
	local name="$1" started=$SECONDS
	shift
	cloud_log "$name"
	"$@"
	cloud_log "$name：$((SECONDS - started)) 秒"
}

install_packages() {
	local missing=() package
	for package in "${PACKAGES[@]}"; do
		dpkg-query -W -f='${Status}' "$package" 2>/dev/null | grep -q "install ok installed" || missing+=("$package")
	done
	if [ "${#missing[@]}" -eq 0 ]; then
		cloud_log "套件都在，略過"
		return 0
	fi
	# 某個第三方套件來源更新失敗不代表裝不了，讓真正的安裝步驟決定成敗。
	as_root apt-get update -qq || cloud_log "apt-get update 有來源失敗，繼續用現有清單"
	as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends "${missing[@]}" >/dev/null
}

download_godot() {
	local target="$1" scratch
	scratch="$(mktemp -d)"
	if curl -fsSL --retry 3 --retry-delay 2 -o "$scratch/$GODOT_ZIP" "$GODOT_URL" \
		&& echo "$GODOT_ZIP_SHA256  $scratch/$GODOT_ZIP" | sha256sum -c --quiet - \
		&& unzip -q "$scratch/$GODOT_ZIP" -d "$scratch" \
		&& install -D -m 755 "$scratch/${GODOT_ZIP%.zip}" "$target"; then
		rm -rf "$scratch"
		return 0
	fi
	rm -rf "$scratch"
	return 1
}

# 官方檔下載不到（或雜湊不對）時照 CI 的方式從原始碼建，約一小時。
build_godot() {
	local target="$1"
	cloud_log "官方版拿不到或核對不過，改照 CI 從原始碼建（約一小時）"
	as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq build-essential python3-venv pkg-config libwayland-bin >/dev/null
	python3 tools/godot_audio/build.py --jobs "$(nproc)"
	install -D -m 755 work/godot-audio-safe/dist/godot "$target"
}

install_godot() {
	local target
	if target="$(find_godot)"; then
		cloud_log "Godot 已經在：$target"
		return 0
	fi
	target="$(godot_install_path)"
	download_godot "$target" || build_godot "$target"
	is_right_godot "$target" || cloud_fail "裝好的 Godot 不是 ${GODOT_VERSION}：$target"
	cloud_log "Godot 裝在 $target"
}

drop_unused_files() {
	git sparse-checkout set --no-cone '/*' '!/pm/*/attachments/' '!/pm/*/images/' '!/art_src/'
}

# 遊戲內容的指紋：提交過的內容加上還沒提交的更動。一樣就不用再匯入。
content_stamp() {
	{
		echo "$GODOT_VERSION"
		git ls-tree HEAD -- "${GAME_PATHS[@]}"
		git status --porcelain -- "${GAME_PATHS[@]}"
		git diff HEAD -- "${GAME_PATHS[@]}"
	} | sha256sum | cut -d' ' -f1
}

# 匯入會替還沒登記的檔案補 .uid 與 .import。它們不是這次的工作，只在這份複本裡忽略，免得被一起提交。
ignore_import_leftovers() {
	local exclude
	exclude="$(git rev-parse --git-path info/exclude)"
	mkdir -p "$(dirname "$exclude")"
	comm -13 "$1" <(untracked_files) | grep -E '\.(uid|import)$' | sed -e 's/[][*?\\]/\\&/g' -e 's|^|/|' >> "$exclude" || true
}

untracked_files() { git -c core.quotePath=false ls-files --others --exclude-standard | LC_ALL=C sort; }

import_project() {
	local stamp_file=".godot/cloud_import_stamp" stamp log godot before
	stamp="$(content_stamp)"
	if [ -f "$stamp_file" ] && [ "$(cat "$stamp_file")" = "$stamp" ]; then
		cloud_log "內容沒變，不用再匯入"
		return 0
	fi
	godot="$(find_godot)"
	log="$(mktemp)"
	before="$(mktemp)"
	untracked_files > "$before"
	if ! "$godot" --headless --path . --import >"$log" 2>&1; then
		tail -n 40 "$log" >&2
		cloud_fail "匯入失敗，完整紀錄：$log"
	fi
	[ -f .godot/global_script_class_cache.cfg ] || cloud_fail "匯入結束但沒有類別快取，完整紀錄：$log"
	grep -E '^(ERROR|SCRIPT ERROR)' "$log" | sort | uniq -c | head -n 10 >&2 || true
	LC_ALL=C ignore_import_leftovers "$before"
	rm -f "$log" "$before"
	content_stamp > "$stamp_file"
}

TOTAL=$SECONDS
if [ "$SPARSE" -eq 1 ]; then step "拿掉用不到的檔案" drop_unused_files; fi
step "系統套件" install_packages
step "Godot ${GODOT_VERSION}" install_godot
if [ "$IMPORT" -eq 1 ]; then step "匯入專案" import_project; fi
cloud_log "全部完成：$((SECONDS - TOTAL)) 秒。拍一張試試：tools/cloud/shot.sh /tmp/shots --scenario=place:ch1_street:40"
