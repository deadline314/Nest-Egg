# setup.sh、shot.sh 共用的設定與小工具（用 source 載入）。
GODOT_VERSION="4.7.2-stable"
# 遊戲執行時真的會讀到的資料夾；匯入要不要重跑只看這些。
GAME_PATHS=(project.godot art audio autoload core data game scenes tests tools ui)

cloud_log() { echo "[cloud] $*" >&2; }

cloud_fail() {
	cloud_log "錯誤：$1"
	exit "${2:-1}"
}

is_right_godot() {
	[ -x "$1" ] && [[ "$("$1" --version 2>/dev/null)" == "${GODOT_VERSION/-/.}"* ]]
}

godot_install_path() {
	local folder="${NEST_EGG_GODOT_DIR:-}"
	if [ -z "$folder" ]; then
		folder="/opt/godot-${GODOT_VERSION}"
		[ -w /opt ] || folder="$HOME/.local/share/godot-${GODOT_VERSION}"
	fi
	echo "$folder/godot"
}

# 印出版本對的 Godot：先看環境變數 GODOT，再看安裝腳本裝的位置。
find_godot() {
	local candidate
	for candidate in "${GODOT:-}" "$(godot_install_path)"; do
		if [ -n "$candidate" ] && is_right_godot "$candidate"; then
			echo "$candidate"
			return 0
		fi
	done
	return 1
}
