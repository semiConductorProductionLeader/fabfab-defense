#!/bin/bash
# 배경음 반복 파일 만들기 (구현사항 256 §4-3 바뀜 4). Suno에서 받은 원본 → 이음새 없이 도는 게임용 ogg.
# 사용: tools/make_bgm.sh <파일 이름> <반복 끝 초 | whole> [겹침 초, 기본 1.0]
#   whole: 곡 전체를 그대로 (번갈아 트는 곡 — 자연스러운 끝이 있다, sound_list.json bgm의 "tracks")
#   원본: tools/bgm_raw/<자리>.wav (커밋 안 함 — Suno 라이브러리에 남는다)
#   결과: assets/audio/bgm/<자리>.ogg — [0, 끝) 구간. 끝 뒤 겹침만큼을 처음 겹침만큼과 겹쳐 흐려
#         끝 → 처음으로 넘어갈 때 곡이 그대로 이어지는 것처럼 들린다. 크기는 -16 LUFS로 맞춘다.
#   반복 끝은 처음 몇 초와 가장 닮은 마디 경계를 고른다 (들어 보고 정함).
# 필요: ffmpeg, oggenc (brew install ffmpeg vorbis-tools). 개발용 맥 도구.
set -euo pipefail
cd "$(dirname "$0")/.."
id="$1"; end="$2"; xf="${3:-1.0}"
raw="tools/bgm_raw/$id.wav"
out="assets/audio/bgm/$id.ogg"
[ -f "$raw" ] || { echo "원본이 없다: $raw"; exit 1; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
if [ "$end" = whole ]; then
	ffmpeg -hide_banner -loglevel error -y -i "$raw" -af "areverse,silenceremove=start_periods=1:start_threshold=-60dB,areverse" -ar 48000 -c:a pcm_s16le "$tmp/loop.wav"
else
tail_end=$(echo "$end + $xf" | bc)
ffmpeg -hide_banner -loglevel error -y -i "$raw" -filter_complex "\
[0]atrim=0:$xf,asetpts=PTS-STARTPTS[h];\
[0]atrim=$end:$tail_end,asetpts=PTS-STARTPTS[t];\
[0]atrim=$xf:$end,asetpts=PTS-STARTPTS[m];\
[t][h]acrossfade=d=$xf:c1=qsin:c2=qsin[x];\
[x][m]concat=n=2:v=0:a=1[o]" -map "[o]" -ar 48000 -c:a pcm_s16le "$tmp/loop.wav"
fi
lufs=$(ffmpeg -hide_banner -i "$tmp/loop.wav" -af ebur128 -f null - 2>&1 | awk '/Integrated loudness/{f=1} f&&/I:/{print $2; exit}')
gain=$(echo "-16 - ($lufs)" | bc -l)
ffmpeg -hide_banner -loglevel error -y -i "$tmp/loop.wav" -af "volume=${gain}dB,alimiter=limit=0.89:level=false" -c:a pcm_s16le "$tmp/norm.wav"
oggenc -Q -q 4 -o "$out" "$tmp/norm.wav"
printf "%s: %.2f초, 원본 %s LUFS → -16, %s\n" "$id" "$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$out")" "$lufs" "$(du -h "$out" | cut -f1)"
