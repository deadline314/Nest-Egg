#!/usr/bin/env bash
# 在沒有顯示卡的機器上用 Forward+（軟體 Vulkan）截圖或錄影。先跑過 tools/cloud/setup.sh。
# 用法：tools/cloud/shot.sh <輸出資料夾> [--movie] [--seconds=秒] [--scene=res://…] <場景自己的參數…>
#   tools/cloud/shot.sh /tmp/shots --scenario=place:ch1_street:40              一張圖
#   tools/cloud/shot.sh /tmp/shots --movie --seconds=5 --scenario=rain_look    錄成 mp4（遊戲時間 5 秒）
#   tools/cloud/shot.sh /tmp/shots --scene=res://tools/scene_tour.tscn --level=ch1_street --cells=2:1
#   --seconds   錄到這個遊戲時間就停；沒寫就等情境自己結束
#   --scene     換成別支擷取工具；預設 res://tools/screenshot.tscn
# 其他參數原封不動交給場景。同時跑好幾支不會互相影響：每一支有自己的虛擬螢幕和自己的存檔資料夾。
# 環境變數：SHOT_TIMEOUT 最多跑幾秒（預設 1800）；LP_NUM_THREADS 每一支用幾個繪圖執行緒。
set -euo pipefail
# 整支包在一個區塊裡：先讀完才執行，拍到一半有人更新這支腳本也不會壞。
{
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
PROJECT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FPS=60

if [ $# -lt 1 ] || [ "$1" = "-h" ] || [ "$1" = "--help" ] || [[ "$1" == --* ]]; then
	sed -n '2,10p' "${BASH_SOURCE[0]}"
	exit 2
fi
mkdir -p "$1"
OUT="$(cd "$1" && pwd)"
shift

MOVIE=0
SECONDS_LIMIT=""
SCENE="res://tools/screenshot.tscn"
SCENE_ARGS=()
for argument in "$@"; do
	case "$argument" in
		--movie) MOVIE=1 ;;
		--seconds=*) SECONDS_LIMIT="${argument#--seconds=}" ;;
		--scene=*) SCENE="${argument#--scene=}" ;;
		--out=*) cloud_fail "輸出資料夾寫在第一個參數，不要另外寫 --out" 2 ;;
		*) SCENE_ARGS+=("$argument") ;;
	esac
done
if [ -n "$SECONDS_LIMIT" ] && ! [[ "$SECONDS_LIMIT" =~ ^[1-9][0-9]*$ ]]; then
	cloud_fail "--seconds 要是正整數：$SECONDS_LIMIT" 2
fi

GODOT_BIN="$(find_godot)" || cloud_fail "找不到 Godot ${GODOT_VERSION}，先跑 tools/cloud/setup.sh"
[ -f "$PROJECT/.godot/global_script_class_cache.cfg" ] || cloud_fail "專案還沒匯入，先跑 tools/cloud/setup.sh"
LAVAPIPE=/usr/share/vulkan/icd.d/lvp_icd.json
[ -f "$LAVAPIPE" ] || cloud_fail "沒有軟體 Vulkan（$LAVAPIPE），先跑 tools/cloud/setup.sh"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
LOG="$OUT/shot-$(date +%H%M%S)-$$.log"

# 固定每格 1/60 秒：畫得慢不會讓遊戲時間跑掉，等待、淡入和雨看起來和實機 60 格一樣。
ENGINE_ARGS=(--path "$PROJECT" --rendering-driver vulkan --rendering-method forward_plus --audio-driver Dummy --fixed-fps "$FPS")
# 中間檔用不失真的 PNG 序列；引擎的 AVI 是壓過的 JPEG，暗處會有格紋。
if [ "$MOVIE" -eq 1 ]; then ENGINE_ARGS+=(--write-movie "$WORK/movie.png"); fi
if [ -n "$SECONDS_LIMIT" ]; then ENGINE_ARGS+=(--quit-after "$((SECONDS_LIMIT * FPS))"); fi

STARTED=$SECONDS
STATUS=0
# 存檔與設定放在用完就丟的資料夾，截圖不會讀到或改到別支的存檔。
VK_ICD_FILENAMES="$LAVAPIPE" VK_DRIVER_FILES="$LAVAPIPE" XDG_DATA_HOME="$WORK/data" XDG_CONFIG_HOME="$WORK/config" \
	timeout --kill-after=10 "${SHOT_TIMEOUT:-1800}" \
	xvfb-run -a -s "-screen 0 1280x720x24" \
	"$GODOT_BIN" "${ENGINE_ARGS[@]}" "$SCENE" -- "--out=$OUT" "${SCENE_ARGS[@]}" >"$LOG" 2>&1 || STATUS=$?

grep -m 1 -E '^Vulkan ' "$LOG" >&2 || true
if ! grep -qE '^Vulkan .*Forward\+.*llvmpipe' "$LOG"; then
	tail -n 20 "$LOG" >&2
	cloud_fail "沒有跑在 Forward+ 的軟體 Vulkan 上，這次的畫面不能用。紀錄：$LOG"
fi
if [ "$STATUS" -ne 0 ]; then
	grep -E '^(ERROR|SCRIPT ERROR)|push_error' "$LOG" | head -n 10 >&2 || true
	cloud_fail "擷取結束代碼 $STATUS（124 是超過時間上限）。紀錄：$LOG" "$STATUS"
fi
grep -E '^(ERROR|SCRIPT ERROR)' "$LOG" | sort | uniq -c | head -n 5 >&2 || true

if [ "$MOVIE" -eq 1 ]; then
	[ -s "$WORK/movie00000000.png" ] || cloud_fail "沒有錄到影片。紀錄：$LOG"
	MP4="${LOG%.log}.mp4"
	ffmpeg -y -loglevel error -framerate "$FPS" -i "$WORK/movie%08d.png" -i "$WORK/movie.wav" -shortest \
		-c:v libx264 -crf 16 -preset veryfast -pix_fmt yuv420p -c:a aac -movflags +faststart "$MP4"
	cloud_log "影片：$MP4"
fi
cloud_log "完成，$((SECONDS - STARTED)) 秒，輸出在 $OUT"
exit 0
}
