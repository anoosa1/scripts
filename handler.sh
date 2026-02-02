#!/bin/sh

case "$1" in
  -q|--qndl)
    # Exit if no args
    [ -z "$2" ] && exit
    url="$2"
    cmd="$3"
    name="$4"

    # Get name from url if not passed as argument
    [ -z "$cmd" ] && [ -z "$name" ] && name=$(yt-dlp --print filename $url)
    [ -z "$name" ] && name=$(basename $2)
    [ -z "$cmd" ] && cmd="yt-dlp --embed-metadata -ic -P $XDG_DOWNLOAD_DIR"

    notify-send "⏳ Queuing $name..."
    idnum="$(ts $cmd "$2")"
    ts -D "$idnum" notify-send "👍 $name done."
    ;;

  -m|--menu)
    feed="${2:-$(true | bemenu -p 'Paste URL or file path')}"
    action="$(printf "Copy URL\\nnsxiv\\nsetbg\\nPDF\\nbrowser\\nelinks\\nnvim\\nMPV\\ndownload\\nyt-dlp\\nyt-dlp audio" | bemenu -i -p "Open it with?")"
    
    case "$action" in
      "Copy URL") echo "$feed" | wl-copy -n ;;
      "MPV") setsid -f -- mpv -quiet --loop "$feed" >/dev/null 2>&1 ;;
      "nsxiv") curl -sL "$feed" > "/tmp/$(echo "$feed" | sed "s|.*/||;s/%20/ /g")" && nsxiv -a "/tmp/$(echo "$feed" | sed "s|.*/||;s/%20/ /g")"  >/dev/null 2>&1 ;;
      "zathura") curl -sL "$feed" > "/tmp/$(echo "$feed" | sed "s|.*/||;s/%20/ /g")" && zathura "/tmp/$(echo "$feed" | sed "s|.*/||;s/%20/ /g")"  >/dev/null 2>&1 ;;
      "nvim") curl -sL "$feed" > "/tmp/$(echo "$feed" | sed "s|.*/||;s/%20/ /g")" && setsid -f -- "${TERMINAL:-kitty}" -e "$\{EDITOR:-nvim}" "/tmp/$(echo "$feed" | sed "s|.*/||;s/%20/ /g")"  >/dev/null 2>&1 ;;
      "setbg") curl -L "$feed" > $WALLPAPER >/dev/null 2>&1 ;;
      "browser") setsid -f -- "$BROWSER" "$feed" >/dev/null 2>&1 ;;
      "elinks") ${TERMINAL:-kitty} -e elinks "$feed" >/dev/null 2>&1 ;;
      "yt-dlp") $0 --qndl "$feed" >/dev/null 2>&1 ;;
      "yt-dlp audio") name="$(yt-dlp --print filename "$feed")"; $0 --qndl "$feed" 'yt-dlp -x --audio-format flac --embed-metadata -P $XDG_DOWNLOAD_DIR' "$name" ;;
      "download") $0 --qndl "$feed" 'curl -LO' >/dev/null 2>&1 ;;
    esac
    ;;

  *)
    if [ -z "$1" ]; then
      url="$(wl-copy -n)"
    else
      url="$1"
    fi
    
    case "$url" in
      *mkv|*webm|*mp4|*youtube.com/watch*|*youtube.com/playlist*|*youtube.com/shorts*|*youtu.be*|*videos.lukesmith.xyz*|*odysee.com*)
        setsid -f mpv -quiet "$url" >/dev/null 2>&1 ;;
      *png|*jpg|*jpe|*jpeg|*gif)
        curl -sL "$url" > "/tmp/$(echo "$url" | sed "s/.*\///;s/%20/ /g")" && nsxiv -a "/tmp/$(echo "$url" | sed "s/.*\///;s/%20/ /g")"  >/dev/null 2>&1 & ;;
      *pdf|*cbz|*cbr)
        curl -sL "$url" > "/tmp/$(echo "$url" | sed "s/.*\///;s/%20/ /g")" && zathura "/tmp/$(echo "$url" | sed "s/.*\///;s/%20/ /g")"  >/dev/null 2>&1 & ;;
      *mp3|*flac|*opus|*mp3?source*)
        $0 --qndl "$url" 'curl -LO'  >/dev/null 2>&1 ;;
      *)
        [ -f "$url" ] && setsid -f "${TERMINAL:-kitty}" -e "${EDITOR:-nvim}" "$url" >/dev/null 2>&1 || setsid -f "$BROWSER" "$url" >/dev/null 2>&1
    esac
    ;;
esac
