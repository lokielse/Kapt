#!/bin/zsh
# Compares Kap's GIF pipeline (ffmpeg palettegen/paletteuse + gifsicle) with gifski fed via y4m on stdin.
# Usage: gif.sh <master.mov>   (run from the workdir; requires ffmpeg, gifski, gifsicle)
s=${1:r}; mkdir -p out
ffmpeg -hide_banner -loglevel error -y -i $1 -t 8 -vf fps=15,format=yuv420p -c:v ffv1 out/${s}_ref15.mkv
ffmpeg -hide_banner -loglevel error -y -i out/${s}_ref15.mkv -vf palettegen out/pal.png
ffmpeg -hide_banner -loglevel error -y -i out/${s}_ref15.mkv -i out/pal.png -filter_complex "[0][1]paletteuse" -loop 0 out/${s}_kap.gif
gifsicle --batch out/${s}_kap.gif
ffmpeg -hide_banner -loglevel error -i out/${s}_ref15.mkv -f yuv4mpegpipe - | gifski --quiet --fps 15 --width 1440 --quality 90 -o out/${s}_gifski_q90.gif -
ffmpeg -hide_banner -loglevel error -i out/${s}_ref15.mkv -f yuv4mpegpipe - | gifski --quiet --fps 15 --width 1440 --quality 80 --lossy-quality 70 -o out/${s}_gifski_q80_lossy70.gif -
for g in kap gifski_q90 gifski_q80_lossy70; do f=out/${s}_$g.gif
  v=$(ffmpeg -hide_banner -i $f -i out/${s}_ref15.mkv -lavfi "[0]fps=15,format=yuv420p,setpts=N/15/TB[d];[1]format=yuv420p,setpts=N/15/TB[r];[d][r]libvmaf=n_threads=8:shortest=1" -f null - 2>&1 | grep -o 'VMAF score: [0-9.]*' | awk '{print $3}')
  printf "%-7s %-20s %7d KB  vmaf=%.2f\n" $s $g $(( $(stat -f%z $f)/1024 )) $v
done
