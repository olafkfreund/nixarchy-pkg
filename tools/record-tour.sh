#!/usr/bin/env bash
# Makes the tour (tour.webm, tour.gif, tour-poster.png), the captioned video
# (showcase.mp4, showcase-poster.png) and the numbered stills in docs/img, in
# a disposable virtual machine. It never touches the desktop it is started
# from. See plan/2026-12-30-133-showcase-refresh.md and
# plan/2026-12-31-145-showcase-video.md.
#
#   nixarchy vm create tour --template nixarchy-desktop
#   nixarchy vm run --detach tour && nixarchy vm wait-ready tour --timeout 120
#   tools/record-tour.sh tour setup     # once: this checkout's build, an index, a sample
#   tools/record-tour.sh tour stills    # into docs/img, or a folder given last
#   tools/record-tour.sh tour tour
#   tools/record-tour.sh tour video    # the tour's scenes, 1080p with captions
#
# There is no video capture: the guest draws in software and would drop
# frames. One picture is taken after each key, and ffmpeg joins them.
#
# Not made here: 11-bar-widget.png, which is cut from a full screenshot.
set -euo pipefail

die() { printf 'record-tour: %s\n' "$*" >&2; exit 1; }
say() { printf '%s\n' "$*" >&2; }

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly REPO VM="${1:-}" MODE="${2:-}" OUT="${3:-$REPO/docs/img}"
readonly LIMIT=60 VIDEO_LIMIT=70   # seconds the tour and the video must stay under
CARD="179,88 921x624"              # the panel on the guest's 1280x800 screen
GRIM=() SLOW=0                     # extra options for each picture, extra seconds for each wait
WORK=$(mktemp -d); readonly WORK
trap 'rm -rf "$WORK"' EXIT

# A scene is name<TAB>tokens, run on a freshly opened panel:
#   k:<key>      press a key; S+<key> with Shift
#   t:<text>     type it, no spaces
#   w:<seconds>  wait for an answer, off camera
#   h:<seconds>  hold: this is a frame the viewer should read
#   p:<file>     take a still
# In the tour every key and letter is also a short frame of its own.
#
# The panel opens on Find with the keyboard in the field. Escape clears a
# query, and on an empty field closes the panel, so it is only sent after
# typing. Tab always changes tab. Letters are keys only on the lists.
readonly TOUR=$'find	h:1.2 t:google-chrome w:1.5 h:3.5
risky	t:cypress w:1.5 h:1.2 k:Return w:0.8 h:4
queued	t:lazygit w:1.5 k:Down k:Down k:Down h:1.5 k:Return w:12 h:3.5
form	t:services.tailscale.enable w:1.5 h:1.5 k:Return w:1.5 h:2.5 k:space h:2
flake	k:Tab k:Tab k:Tab k:Tab k:Tab k:Tab h:0.8 t:path:/home/dev/src/my-neovim h:0.8 k:Return w:6 h:3.5
apply	k:Tab k:Tab k:Tab k:Tab k:Tab k:Tab k:Tab w:4 h:2 k:a w:2 h:3.5'

# The video's captions: scene<TAB>zoom of its last hold, and where to, as
# fractions of the panel from the left and from the top<TAB>text.
readonly CAPTIONS=$'find	1.35 0 0.1	Type once. The recommended way comes first
risky	1.08 0 1	It explains a risky pick before it adds it
queued	1.35 0 1	Picks are queued. Nothing is built yet
form	1.35 0 0	Set NixOS options in a form
flake	1.35 0 0.3	See what a flake offers before you add it
apply	1.35 0 1	Apply when you are ready'

# Needs an empty selection, so it is shot before the sample is queued.
readonly STILLS_EMPTY=$'empty	k:Tab k:Tab k:Tab w:0.5 p:04-packages-empty.png'
readonly STILLS=$'find	k:F4 w:0.4 t:lazygit w:2 p:00-find.png k:F4 w:0.4 k:Escape w:0.4 t:google-chrome w:2 p:18-find-app.png
apps	k:Tab w:0.5 p:01-apps.png k:slash t:term w:1 p:02-apps-filter.png
services	k:Tab k:Tab w:0.5 p:03-services.png
selection	k:Tab k:Tab k:Tab k:slash t:lazygit w:2 p:06-packages-search.png k:Escape w:0.4 k:slash t:google-chrome w:2 p:05-packages-unfree.png
options	k:Tab k:Tab k:Tab k:Tab k:slash t:tailscale w:2 p:07-options-search.png
boolean	t:services.tailscale.enable w:2 k:Return w:2 p:08-option-form-boolean.png
scaffold	t:programs.git.config w:2 k:Return w:2 p:09-option-form-scaffold.png
keys	k:Tab w:0.5 k:question w:1 p:10-keys.png
drafts	k:Tab k:Tab k:Tab k:Tab k:Tab w:0.5 p:12-drafts.png
flakes	k:Tab k:Tab k:Tab k:Tab k:Tab k:Tab t:path:/home/dev/src/my-neovim k:Return w:6 p:13-flakes.png k:Next w:0.4 k:Return w:1 p:14-flake-name-confirm.png k:Escape
apply	k:Tab k:Tab k:Tab w:0.5 k:a w:2 p:15-apply-confirm.png k:Escape
queued	k:Tab k:Tab k:Tab k:slash t:lazygit w:2 k:Return w:6 p:17-queued.png'

# A shell line in the guest, with its desktop's environment.
guest() {
  # shellcheck disable=SC2016 # expands in the guest
  timeout "${T:-100}" nixarchy vm exec "$VM" -- bash -lc '
    export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-1
    export NIXARCHY_FLAKE=$HOME/nixos PATH=$HOME/bin:$PATH
    HYPRLAND_INSTANCE_SIGNATURE=$(ls $XDG_RUNTIME_DIR/hypr | head -1); export HYPRLAND_INSTANCE_SIGNATURE
    B=$HOME/.config/omarchy/plugins/nixarchy.pkg/bin/nixarchy-pkg
    '"$1" || { local rc=$?; [ $rc != 124 ] || echo "record-tour: the guest did not answer in time" >&2; return $rc; }
}

# While the guest's shell reads from the disk it loses keys. Mostly that is
# icons, loading from the shared store the first time each tab needs them. At
# rest it still draws a cursor, so only a disk wait (D) seen twice counts.
# rest SECONDS waits, in the guest, until there was none for that long.
# shellcheck disable=SC2016 # expands in the guest
readonly REST='rest() { python3 -I -c "
import sys, time
def waits(): return open(\"/proc/%s/stat\" % sys.argv[1]).read().rsplit(\")\", 1)[1].split()[0] == \"D\"
start = last = time.time()
while time.time() - last < float(sys.argv[2]):
    if time.time() - start > 80: sys.exit(\"the guest shell never came to rest\")
    if waits():
        time.sleep(.002)
        if waits(): last = time.time()
    time.sleep(.01)" "$(pgrep -f "quickshell -[n]" | tail -1)" "$1"; }; '
settle() { guest "$REST rest 1.2"; }

# The shell must start again to load the plugin and see the sample flake.
restart_shell() {
  # shellcheck disable=SC2016
  guest 'B=$HOME/bin; Q=$(pgrep -f "quickshell -[n]" | tail -1); L=$(ps -o ppid= -p $Q | tr -d " ")
    while IFS= read -r -d "" l; do export "$l" 2>/dev/null; done </proc/$Q/environ
    export NIXARCHY_FLAKE=$HOME/nixos PATH=$B:$PATH
    kill $L $Q; sleep 2; pkill -f "quickshell -[n]"; sleep 0.5
    setsid -f $OMARCHY_PATH/bin/omarchy-launch-shell >/tmp/shell.log 2>&1 </dev/null; sleep 7'
}

setup() {
  local build options
  build=$(nix build --no-link --print-out-paths "$REPO")
  # The guest has no list of NixOS options, but it can read the host's.
  options=$(grep -m1 '^optionsjson=' "$(readlink -f "$(command -v nixarchy-search)")" | cut -d= -f2 | tr -d "\"'")
  [ -r "$options" ] || die "this machine has no option list to lend to the guest"
  say "plugin $build"
  guest "mkdir -p ~/bin ~/nixos ~/src/my-neovim ~/src/tools
    sed 's#^optionsjson=.*#optionsjson=$options#' \"\$(readlink -f /run/current-system/sw/bin/nixarchy-search)\" >~/bin/nixarchy-search
    # The sample flake defines no host, so the panel's read of its options would
    # leave an error in every picture. Answer that one question from the same list.
    cat >~/bin/nix <<'N'
#!/usr/bin/env bash
case \"\$*\" in *nixosConfigurations.*) exec jq -c '{nixos: (to_entries | map(.value + {name: .key, declarations: (.value.declarations | map(if type == \"object\" then .name else . end))})),
  home: null, homeManager: false, users: [], perUser: false, useGlobalPkgs: false}' $options ;; esac
exec /run/current-system/sw/bin/nix \"\$@\"
N
    chmod +x ~/bin/nixarchy-search ~/bin/nix
    cat >~/src/my-neovim/flake.nix <<'F'
{
  description = \"My Neovim\";
  outputs = _: let d = name: derivation { inherit name; system = \"x86_64-linux\"; builder = \"/bin/sh\"; }; in {
    nixosModules.default = { };
    nixosModules.my-neovim = { };
    homeManagerModules.default = { };
    packages.x86_64-linux = { neovim = d \"neovim\"; neovim-minimal = d \"neovim-minimal\"; docs = d \"docs\"; };
    overlays.default = _: _: { };
  };
}
F
    echo '{ outputs = _: { nixosModules.default = { }; }; }' >~/src/tools/flake.nix
    printf '{\n  inputs = {\n    tools.url = \"path:/home/dev/src/tools\";\n  };\n  outputs = _: { };\n}\n' >~/nixos/flake.nix
    (cd ~/nixos && nix flake lock) 2>/dev/null
    ln -sfn $build ~/.config/omarchy/plugins/nixarchy.pkg
    mkdir -p ~/.local/state/nixarchy; echo all >~/.local/state/nixarchy/pkg-tabs # the scenes count all tabs
    omarchy theme set Gruvbox >/dev/null 2>&1
    omarchy-toggle-idle stay-awake >/dev/null # or it locks, and the keys go to the lock screen
    systemctl --user reset-failed tour-index 2>/dev/null
    systemd-run --user --quiet --unit=tour-index --setenv=PATH=\"\$PATH\" \$B reindex"
  sleep 3 # the theme change restarts things of its own
  restart_shell
  local i
  for i in $(seq 60); do
    [ "$(guest 'systemctl --user is-active tour-index' || true)" = activating ] || [ "$(guest 'systemctl --user is-active tour-index' || true)" = active ] || break
    sleep 5
  done
  say "index done after $((i * 5)) s at most"
}

# What the scenes rely on. A take without it would show the wrong panel.
ready() {
  local want have
  want=$(nix build --no-link --print-out-paths "$REPO")
  # shellcheck disable=SC2016
  have=$(guest 'readlink ~/.config/omarchy/plugins/nixarchy.pkg')
  [ "$want" = "$have" ] || die "the guest runs $have, not this checkout; run setup"
  # shellcheck disable=SC2016
  guest '
    no() { echo "record-tour: $*" >&2; exit 1; }
    ! omarchy-hyprland-session-locked || no "the guest is locked; restart it and run setup"
    tr "\\0" "\\n" </proc/$(pgrep -f "quickshell -[n]" | tail -1)/environ | grep -qx "NIXARCHY_FLAKE=$HOME/nixos" || no "the guest shell does not see the sample flake"
    [ "$($B state | jq .indexStale)" = false ] || no "the index in the guest is stale"
    $B search --per-kind 20 -- google-chrome | jq -e "any(.rows[]; (.flags // []) | any(startswith(\"curated:\")))" >/dev/null || no "google-chrome has no app link"
    # The scenes press Return on a row by its place: options first, then packages.
    $B search --per-kind 5 -- cypress | jq -e "([.rows[] | select(.kind == \"opt\")] == []) and (.rows[0] | .name == \"cypress\" and (.flags | any(. == \"insecure\" or . == \"broken\")))" >/dev/null || no "cypress is no longer the first row, marked insecure or broken; choose another"
    $B search --per-kind 5 -- lazygit | jq -e "([.rows[] | select(.kind == \"opt\")] | length == 3) and ([.rows[] | select(.kind == \"pkg\")][0].name == \"lazygit\")" >/dev/null || no "lazygit is no longer the fourth row; change the queued scene"
    for o in services.tailscale.enable:boolean programs.git.config:scaffold; do
      [ "$($B opt describe "${o%:*}" | jq -r .widget)" = "${o#*:}" ] || no "${o%:*} no longer has a ${o#*:} form; choose another"; done'
}

clear_selection() {
  guest "for p in apps services; do install -m600 /etc/nixarchy/\$p-template.nix ~/.config/nixarchy/\$p.nix; done; rm -f ~/.config/nixarchy/home.nix"
}
sample() {
  # shellcheck disable=SC2016
  guest 'for c in "pkg add ripgrep" "pkg add vlc" "opt set programs.git.enable true"; do
      $B $c | jq -e .ok >/dev/null || { echo "record-tour: $c failed" >&2; exit 1; }; done
    for _ in $(seq 20); do omarchy-shell shell isOpen nixarchy.pkg >/dev/null 2>&1 && break; sleep 0.5; done
    omarchy-shell -q notifications clear >/dev/null 2>&1 || true'
}

open_panel() {
  # An idle guest turns its screen off, and grim waits for ever on a dark one.
  # shellcheck disable=SC2016
  guest 'hyprctl dispatch "hl.dsp.dpms({ action = \"enable\" })" >/dev/null
    is() { hyprctl layers -j | jq -e "[..|.namespace? // empty]|index(\"nixarchy-pkg-menu\")" >/dev/null; }
    is && { omarchy-shell -q shell toggle nixarchy.pkg "{}"; sleep 1; }
    omarchy-shell -q shell toggle nixarchy.pkg "{}"; sleep 1.5; is || { echo "record-tour: the panel did not open" >&2; exit 1; }'
  settle
}

# Every tab and the first search once, off camera, until each has loaded.
# Minutes long, so once for each start of the guest's shell.
warm() {
  # shellcheck disable=SC2016
  local mark='/tmp/warm-$(pgrep -f "quickshell -[n]" | tail -1)'
  if guest "test -e $mark"; then return 0; fi
  say "warming up"
  open_panel
  guest 'wtype google-chrome'; settle
  guest 'wtype -k Escape'; settle
  for _ in 1 2 3 4 5 6 7; do guest 'wtype -k Tab'; settle; done
  guest "touch $mark"
}

# Turns one scene's tokens into a script for the guest, which leaves
# NAME-NNN.png and a list of durations (or the named stills) in /tmp/shots.
play() {
  local name=$1 film=$2 token key n=0 i text s
  s="set -e; $REST mkdir -p /tmp/shots; cd /tmp/shots; g() { grim ${GRIM[*]} -g '$CARD' \"\$1\"; }; "
  frame() { n=$((n + 1)); s+="g $name-$(printf %03d $n).png; echo $name-$(printf %03d $n).png $1 >>$name.list; "; }
  press() { s+="$1; sleep 0.1; rest 0.25; "; if $film; then frame "$2"; fi; }
  for token in $3; do
    text=${token#*:}
    case $token in
      k:S+*) press "wtype -M shift -k ${text#S+} -m shift" 0.5 ;;
      k:?)   press "wtype $text" 0.5 ;;
      k:question) press "wtype '?'" 0.5 ;;
      k:slash) press "wtype /" 0.5 ;;
      k:*)   key=$text; press "wtype -k $key" 0.5 ;;
      t:*)   if $film; then for ((i = 0; i < ${#text}; i++)); do
               key="'${text:i:1}'"; [ "$key" = "'-'" ] && key="-k minus" # a lone - means stdin
               press "wtype $key" 0.09
             done
             else press "wtype '$text'" 0; fi ;;
      w:*)   s+="sleep $text $SLOW; " ;;
      h:*)   frame "$text" ;;
      p:*)   s+="g $text; " ;;
      *) die "unknown token: $token" ;;
    esac
  done
  open_panel
  guest "$s"
}

scenes() {
  local film=$1 name tokens
  while IFS=$'\t' read -r name tokens; do
    say "scene $name"; play "$name" "$film" "$tokens" </dev/null
  done <<<"$2"
}
fetch() { guest 'tar -C /tmp/shots -c . | base64 -w0' | base64 -d | tar -x -C "$WORK"; }

stills() {
  local want got
  guest 'rm -rf /tmp/shots'
  clear_selection; scenes false "$STILLS_EMPTY"
  sample; scenes false "$STILLS"
  fetch
  want=$(cd "$REPO/docs/img" && printf '%s\n' [0-9]*.png | sed '/^11-/d')
  got=$(cd "$WORK" && printf '%s\n' [0-9]*.png)
  [ "$want" = "$got" ] || die "the stills made differ from docs/img: $(diff <(echo "$want") <(echo "$got") | tr '\n' ' ')"
  mkdir -p "$OUT"; cp "$WORK"/[0-9]*.png "$OUT"/
  say "$(wc -l <<<"$got") stills in $OUT"
}

tour() {
  local name _ f d last seconds
  guest 'rm -rf /tmp/shots'
  clear_selection; sample; scenes true "$TOUR"
  guest 'wtype -k Escape' # off camera: the last scene leaves the apply armed
  fetch
  while IFS=$'\t' read -r name _; do
    while read -r f d; do last=$f; printf "file '%s'\nduration %s\n" "$WORK/$f" "$d"; done <"$WORK/$name.list"
  done <<<"$TOUR" >"$WORK/all"
  # The concat reader drops the last duration unless the file is named again.
  printf "file '%s'\n" "$WORK/$last" >>"$WORK/all"
  mkdir -p "$OUT"
  ffmpeg -nostdin -y -v error -f concat -safe 0 -i "$WORK/all" -vf "fps=25,scale=920:624:flags=lanczos" \
    -c:v libvpx-vp9 -row-mt 1 -threads 8 -cpu-used 3 -b:v 0 -crf 34 -pix_fmt yuv420p -an "$OUT/tour.webm"
  ffmpeg -nostdin -y -v error -f concat -safe 0 -i "$WORK/all" \
    -vf "fps=10,scale=720:-2:flags=lanczos,split[a][b];[a]palettegen=max_colors=48[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" "$OUT/tour.gif"
  f=$(awk '$2 > 3 {print $1; exit}' "$WORK/find.list"); cp "$WORK/$f" "$OUT/tour-poster.png"
  seconds=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$OUT/tour.webm")
  [ "${seconds%.*}" -lt "$LIMIT" ] || die "the tour is $seconds s, over $LIMIT s"
  say "tour: $seconds s in $OUT"
}

# The guest's screen: screen MODE SCALE KEY-REPEAT. When it draws slowly a key
# seems held down, so a large screen needs a repeat rate of 0.
screen() {
  guest "hyprctl eval 'hl.config({ input = { repeat_rate = $3 } })' >/dev/null
    hyprctl eval 'hl.monitor({ output = \"Virtual-1\", mode = \"$1\", position = \"auto\", scale = $2 })' >/dev/null; sleep 2
    hyprctl monitors -j | jq -e --arg m '${1%@*}' '.[0] | \"\(.width)x\(.height)\" == \$m and .scale == $2' >/dev/null"
}
restore() {
  local jobs; jobs=$(jobs -p) # encoders left over from a failed take
  # shellcheck disable=SC2086 # one word for each
  [ -z "$jobs" ] || { kill $jobs; wait; } 2>/dev/null || true
  # shellcheck disable=SC2086
  screen $BEFORE || say "the guest keeps its large screen"
  rm -rf "$WORK"
}

# clip NAME SECONDS CAPTION INPUT-OPTIONS... -- FILTER
# One part of the video. FILTER makes [v]; [0] is the backdrop, [1] the first input.
clip() {
  local name=$1 seconds=$2 caption=$3 in=(); shift 3
  while [ "$1" != -- ]; do in+=("$1"); shift; done
  printf %s "$caption" >"$WORK/$name.txt"
  ffmpeg -nostdin -y -v error -loop 1 -framerate 30 -i "$WORK/backdrop.png" "${in[@]}" -filter_complex "$2;
    [v]drawtext=fontfile='$FONT':textfile='$WORK/$name.txt':fontcolor=#ebdbb2:fontsize=48:borderw=4:bordercolor=#1d2021:x=(w-tw)/2:y=52,
    fade=in:d=0.25,fade=out:st=$(awk "BEGIN {print $seconds - 0.25}"):d=0.25,format=yuv420p[o]" \
    -map '[o]' -t "$seconds" -r 30 -c:v libx264 -preset medium -crf 20 -threads 4 "$WORK/$name.mp4" &
  CLIPS+=($!)
  printf "file '%s'\n" "$WORK/$name.mp4" >>"$WORK/clips"
}
# card NAME SECONDS SUBTITLE LAST-LINE
card() {
  printf %s "$3" >"$WORK/$1.sub"; printf %s "$4" >"$WORK/$1.last"
  clip "$1" "$2" "" -- "[0]drawtext=fontfile='$FONT':text=nixarchy.pkg:fontcolor=#d4be98:fontsize=130:x=(w-tw)/2:y=360,
    drawtext=fontfile='$FONT':textfile='$WORK/$1.sub':fontcolor=#ebdbb2:fontsize=52:x=(w-tw)/2:y=560,
    drawtext=fontfile='$FONT':textfile='$WORK/$1.last':fontcolor=#89b482:fontsize=44:x=(w-tw)/2:y=680[v]"
}

video() {
  local name at text total last zoom x y seconds pid CLIPS=()
  # The panel's own font, which the host can read in the shared store.
  # shellcheck disable=SC2016 # expands in the guest
  FONT=$(guest 'readlink -f "$(fc-match -f "%{file}" monospace)"'); [ -r "$FONT" ] || die "cannot read the guest's font: $FONT"
  # More pixels than 1080p needs, so that a zoom stays sharp.
  BEFORE=$(guest 'hyprctl monitors -j | jq -r ".[0] | \"\(.width)x\(.height)@\(.refreshRate) \(.scale)\"" | tr "\n" " "; hyprctl getoption -j input:repeat_rate | jq .int')
  [[ "$BEFORE" =~ ^[0-9]+x[0-9]+@[0-9.]+\ [0-9.]+\ [0-9]+$ ]] || die "cannot read the guest's screen: $BEFORE"
  trap restore EXIT
  screen 3840x2160@60 3 0 || die "the guest's screen did not change"
  CARD="179,79 922x562"; GRIM=(-l 1); SLOW=2
  guest "hyprctl dispatch 'hl.dsp.cursor.move({ x = 1279, y = 719 })' >/dev/null; rm -rf /tmp/shots; mkdir -p /tmp/shots"
  clear_selection; sample
  open_panel; guest 'omarchy-shell -q shell toggle nixarchy.pkg "{}"; sleep 1.5
    ! hyprctl layers -j | jq -e "[..|.namespace? // empty]|index(\"nixarchy-pkg-menu\")" >/dev/null || { echo "record-tour: the panel did not close" >&2; exit 1; }
    grim -l 1 /tmp/shots/desktop-1.png'
  open_panel; guest 'grim -l 1 /tmp/shots/desktop-2.png'
  scenes true "$TOUR"
  guest 'wtype -k Escape' # off camera: the last scene leaves the apply armed
  fetch

  ffmpeg -nostdin -y -v error -i "$WORK/desktop-1.png" -vf "scale=1920:1080,gblur=sigma=20,colorchannelmixer=rr=0.42:gg=0.42:bb=0.42" -frames:v 1 "$WORK/backdrop.png"
  card title 2.5 "A package manager panel for NixOS" "Find it, queue it, apply it. All on the keyboard"
  clip desktop 4 "It opens on top of your desktop" -loop 1 -framerate 30 -i "$WORK/desktop-1.png" -loop 1 -framerate 30 -i "$WORK/desktop-2.png" -- \
    "[0]nullsink;[1]scale=1920:1080[a];[2]scale=1920:1080,format=yuva420p,fade=in:st=1.3:d=0.2:alpha=1[b];[a][b]overlay[v]"
  while IFS=$'\t' read -r name at text; do
    read -r zoom x y <<<"$at"
    # The last picture is named twice, or its duration is dropped.
    awk -v d="$WORK" '{print "file \047" d "/" $1 "\047\nduration " $2; l = $1} END {print "file \047" d "/" l "\047"}' "$WORK/$name.list" >"$WORK/$name.in"
    read -r total last < <(awk '{t += $2; l = $2} END {print t, l}' "$WORK/$name.list")
    clip "$name" "$total" "$text" -f concat -safe 0 -i "$WORK/$name.in" -- \
      "[1]fps=30,zoompan=d=1:fps=30:s=1480x902:z='1+($zoom-1)*(1-cos(PI*clip((it-$total+$last-0.4)/1.2,0,1)))/2':x='$x*(iw-iw/zoom)':y='$y*(ih-ih/zoom)',
      drawbox=c=#d4be98:t=3[p];[0][p]overlay=(W-w)/2:140[v]"
  done <<<"$CAPTIONS"
  card end 4 "Part of nixarchy: Omarchy on NixOS" "github.com/olafkfreund/nixarchy-pkg"
  for pid in "${CLIPS[@]}"; do wait "$pid" || die "a part of the video could not be made"; done

  mkdir -p "$OUT"
  ffmpeg -nostdin -y -v error -f concat -safe 0 -i "$WORK/clips" -c:v libx264 -preset slow -crf 23 -pix_fmt yuv420p -movflags +faststart -an "$OUT/showcase.mp4"
  ffmpeg -nostdin -y -v error -sseof -1 -i "$WORK/find.mp4" -frames:v 1 "$OUT/showcase-poster.png"
  seconds=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$OUT/showcase.mp4")
  [ "${seconds%.*}" -lt "$VIDEO_LIMIT" ] || die "the video is $seconds s, over $VIDEO_LIMIT s"
  say "video: $seconds s in $OUT"
}

case "$MODE" in setup|check|stills|tour|video) ;; *) die "usage: record-tour.sh VM setup|check|stills|tour|video [folder]" ;; esac
machine=$(nixarchy vm list --json | jq -c --arg v "$VM" '.[] | select(.name == $v and .running)')
[ -n "$machine" ] || die "no running virtual machine called '$VM'"
# setup writes in the guest's home, so nothing there may be a folder of the host.
jq -e '.template == "nixarchy-desktop" and .shares == []' <<<"$machine" >/dev/null \
  || die "'$VM' must be a nixarchy-desktop machine without shared folders"
case "$MODE" in
  setup)  setup; ready ;;
  check)  ready ;;
  *)      ready; warm; "$MODE" ;;
esac
