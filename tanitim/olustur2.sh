#!/bin/bash
# İnceleme ekibi için tanıtım videosu (v2): oyunun gerçek karelerinden, yavaş yakınlaştırma ve sakin altyazılarla.
# Çalıştırma (proje klasöründe): bash tanitim/olustur2.sh
cd "$(dirname "$0")/.." || exit 1
OUT=tanitim/goal_chaos_tanitim_v2.mp4
TMP=tanitim/_parca
LOG=$TMP/log.txt
mkdir -p "$TMP"
: > "$LOG"

FONT_B="C\:/futbol frikik oyunu/assets/fonts/BarlowCondensed-ExtraBoldItalic.ttf"
FONT_M="C\:/futbol frikik oyunu/assets/fonts/BarlowCondensed-Medium.ttf"
SRC="C:/Users/gg/.claude/projects/C--futbol-frikik-oyunu/0ceda0b2-fb13-4837-8204-ac1a8031fcfb/tool-results"
K1="$SRC/mcp-claude-in-chrome-blob-1796214998101-7wkwhu.jpg"
K2="$SRC/mcp-claude-in-chrome-blob-1796214998101-r6wim7.jpg"
K3="$SRC/mcp-claude-in-chrome-blob-1796214998102-ga2208.jpg"
K4="$SRC/mcp-claude-in-chrome-blob-1796214998102-bdk1l2.jpg"

COL="crop=413:734:577:0,scale=1080:1920"

clip() {
  local frames=$(( $2 * 30 ))
  ffmpeg -y -loop 1 -i "$1" -t "$2" -filter_complex "[0:v]${COL},scale=2160:3840,zoompan=z='min(zoom+0.0007,1.10)':d=${frames}:x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':s=1080x1920:fps=30,format=yuv420p,fade=t=in:st=0:d=0.5,fade=t=out:st=$(( $2 - 1 )).0:d=0.5,drawbox=x=0:y=0:w=1080:h=250:color=black@0.55:t=fill,drawtext=fontfile='${FONT_B}':text='$4':fontsize=52:fontcolor=white:x=(w-text_w)/2:y=105[v]" -map "[v]" -r 30 -c:v libx264 -preset medium -crf 18 "$3" >>"$LOG" 2>&1
}

card() {
  ffmpeg -y -f lavfi -i "color=c=0x0B1A33:s=1080x1920:r=30:d=$1" -filter_complex "drawtext=fontfile='${FONT_B}':text='$2':fontsize=150:fontcolor=0xFFD23F:x=(w-text_w)/2:y=h/2-190:borderw=6:bordercolor=0x160B1C,drawtext=fontfile='${FONT_M}':text='$3':fontsize=50:fontcolor=white:x=(w-text_w)/2:y=h/2+40,fade=t=in:st=0:d=0.6,fade=t=out:st=$(( $1 - 1 )).0:d=0.6[v]" -map "[v]" -c:v libx264 -preset medium -crf 18 -pix_fmt yuv420p "$4" >>"$LOG" 2>&1
}

card 3 "GOAL CHAOS" "Draw the curve. Bend the free kick." "$TMP/c0.mp4"
clip "$K1" 4 "$TMP/c1.mp4" "Level 1 - draw a curve from the ball to the goal"
clip "$K2" 4 "$TMP/c2.mp4" "The ball follows your line around the wall"
clip "$K3" 4 "$TMP/c3.mp4" "Clever keepers save shots. Try again."
clip "$K4" 4 "$TMP/c4.mp4" "Every level brings a new twist"
card 4 "GOAL CHAOS" "Free kick game  ·  No login  ·  No ads  ·  No tracking" "$TMP/c5.mp4"

( cd "$TMP" && printf "file '%s'\n" c0.mp4 c1.mp4 c2.mp4 c3.mp4 c4.mp4 c5.mp4 > liste.txt && ffmpeg -y -f concat -safe 0 -i liste.txt -c copy "../../$OUT" >>log.txt 2>&1 )
echo "tamam: $OUT"
