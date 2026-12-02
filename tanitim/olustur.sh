#!/bin/bash
# Tanıtım videosu: ekran turundaki gerçek oyun kareleri (web sürümü), İngilizce yazılarla.
# Çalıştırma (proje klasöründe): bash tanitim/olustur.sh
cd "$(dirname "$0")/.." || exit 1
T="ekran_turu/390x844"
D=3.5
FONT="C\\:/futbol frikik oyunu/assets/fonts/BarlowCondensed-ExtraBoldItalic.ttf"

clip() { # $1 = giriş no, $2 = yazı
  printf "[%s:v]scale=720:1280,setsar=1,format=yuv420p,drawtext=fontfile='%s':text='%s':fontsize=46:fontcolor=white:box=1:boxcolor=black@0.55:boxborderw=24:x=(w-text_w)/2:y=h-330[v%s];" "$1" "$FONT" "$2" "$1"
}

FILTER="$(clip 0 'GOAL CHAOS - draw the curve')$(clip 1 'Draw a curve to the goal')$(clip 2 'The ball follows your line')$(clip 3 'Goal! Build the crowd hype')$(clip 4 'Bosses every 5 levels')$(clip 5 'Three tries per level')$(clip 6 'Achievements and daily chaos')$(clip 7 'Full credits and licenses')"
FILTER="${FILTER}[v0][v1][v2][v3][v4][v5][v6][v7]concat=n=8:v=1:a=0[out]"

ffmpeg -y \
  -loop 1 -t $D -i "$T/menu_home.png" \
  -loop 1 -t $D -i "$T/b01_3_vurus.png" \
  -loop 1 -t $D -i "$T/b01_4_ucus.png" \
  -loop 1 -t $D -i "$T/b01_5_sonuc.png" \
  -loop 1 -t $D -i "$T/b15_5_sonuc.png" \
  -loop 1 -t $D -i "$T/x_oyun_bitti.png" \
  -loop 1 -t $D -i "$T/menu_profile.png" \
  -loop 1 -t $D -i "$T/menu_credits.png" \
  -filter_complex "$FILTER" \
  -map "[out]" -r 30 -c:v libx264 -pix_fmt yuv420p -movflags +faststart \
  tanitim/goal_chaos_tanitim.mp4
