# shellcheck shell=bash
# lib/flake.sh -- the flake commands of bin/nixarchy-pkg, which sources this file.
# Locking, backup, undo, die and nix_why stay there: the other commands share them.

# ---- the system flake -------------------------------------------------
#
# The one place this project writes outside its own selection files, and
# the reason the writes here are appended rather than edited.
#
# `{ a = { x = 1; }; a.y = 2; }` evaluates to `{ a = { x = 1; y = 2; }; }`:
# a path assignment merges with an attrset that already exists. So an
# input is declared by appending ONE top-level line and letting Nix merge
# it, rather than by finding the `inputs { }` block and inserting into it
# -- which would mean matching braces in somebody else's Nix and rewriting
# a region they own and formatted.

# The line the flake's outer attrset opens on. Verified rather than
# assumed: a flake whose outer brace is not a bare `{` at column 0 is
# declined, because appending to the wrong scope would produce a file that
# parses and means something else.
flake_anchor() {
  local file=$1 n
  # One awk rather than `grep -n | head -1 | cut`: `|| true` kept the
  # no-match case alive but swallowed a grep that failed for a real reason,
  # and a SIGPIPE from head closing the pipe would lose a match that did
  # happen -- and an empty answer here means the flake is DECLINED, so a
  # lost match declines a flake that was fine.
  n=$(awk '/^\{$/ { print NR; exit }' "$file")
  [ -n "$n" ] || return 1
  printf '%s' "$n"
}

# Two lists, both read, neither hard-coded.
#
# The flake's own input names are a hard constraint: declaring one twice
# is an error, so a collision is refused.
#
# nixarchy's are a warning, not a refusal, and the difference is measured.
# The installer template hands modules `self.inputs // nixarchy.inputs`,
# and `//` is right-biased, so there a colliding name locks fine and is
# then silently ignored. A flake that adopted nixarchy as one input among
# many typically passes its own `inputs` straight through and shadows
# nothing. Refusing everyone to protect the first group would block
# legitimate names for the larger second one.
#
# Read, because a hand-kept list was wrong before it was used: it had
# twelve names where the lock says seventeen, and the five it missed
# included `nixpkgs`.
flake_names() {
  local lock="${NIXARCHY_FLAKE:-/etc/nixos}/flake.lock"
  [ -r "$lock" ] || return 0
  case "${1-}" in
    own)      jq -r '.nodes[.root].inputs | keys[]' "$lock" 2>/dev/null || true ;;
    nixarchy) jq -r '
        (.nodes[.root].inputs.nixarchy // empty) as $n
        | if ($n | type) == "string"
          then (.nodes[$n].inputs // {} | keys[])
          else empty end
      ' "$lock" 2>/dev/null || true ;;
  esac
  return 0
}

# What a flake offers, before anything is written. `nix flake show`
# needs no build -- measured at 1.4s on a local flake and 10s for a first
# remote fetch.
#
# It enumerates less than it looks like it does, and the gap is the whole
# reason this reports three lists instead of one. Measured identically on
# nixvim, home-manager and sops-nix:
#
#   nixosModules        {"default": {"type":"nixos-module"}, "<name>": ...}
#   homeManagerModules  {"type": "unknown"}
#
# `nixosModules` is typed and enumerable. Every other module namespace is
# a community convention rather than schema, and comes back as one opaque
# leaf. Those are reported as unreadable BY NAME: an empty list would read
# as "this flake offers none", which is a different and false statement.
#
# A timeout, because a flake using import-from-derivation can make even
# `show` build. Bounded and reported, rather than left hanging.
cmd_flake_show() {
  local ref=${1-} out rc=0
  [ -n "$ref" ] || die "usage: nixarchy-pkg flake show <flakeref>"
  need nix
  # Streams kept apart, unlike run_writer, which merges them deliberately
  # because a writer's output IS prose. This one is a data channel: nix
  # prints progress and warnings on stderr, and folding those into stdout
  # puts banner text in front of the JSON and breaks the parse.
  local err; err=$(mktemp)
  # shellcheck disable=SC2064  # $err is fixed at trap time, deliberately
  trap "rm -f '$err'" RETURN
  out=$(timeout 120 "${NIX[@]}" flake show --json "$ref" 2>"$err") || rc=$?
  if [ "$rc" != 0 ]; then
    local why; why=$(nix_why "$err")
    local not_flake=false
    if [[ $why =~ [Pp]ath\ \'[^\']*flake\.nix\'\ does\ not\ exist ]] &&
       ! grep -Eq 'while (fetching|updating) (the )?(flake )?input ' "$err"; then
      not_flake=true
    fi
    jq -nc --arg ref "$ref" --arg why "${why:-could not inspect $ref}" --argjson nf "$not_flake" \
      '{ok: false, ref: $ref, message: $why} + (if $nf then {notFlake: true} else {} end)'
    return 0
  fi
  # An enumerable namespace is an object of attributes; an opaque one is a
  # single leaf carrying "type". `has("type")` is the whole difference.
  # shortcut: Linux only (uname -m)-linux; a Darwin host needs builtins.currentSystem.
  printf '%s' "$out" | jq -c --arg ref "$ref" --arg sys "$(uname -m)-linux" '
    . as $f
    | {
      ok: true,
      ref: $ref,
      nixosModules:
        (($f.nixosModules // {}) | if has("type") then [] else keys end),
      packages:
        (($f.packages // {}) | if has("type") then [] else (.[$sys] // {} | keys) end),
      overlays:
        (($f.overlays // {}) | if has("type") then [] else keys end),
      otherCount:
        (($f.packages // {}) | if has("type") then 0 else
          (to_entries | map(select(.key != $sys) | .value | length) | add // 0) end),
      opaque:
        ([ "homeManagerModules", "homeManagerModule", "homeModules",
           "darwinModules", "nixDarwinModules", "flakeModules", "modules" ]
         | map(select($f[.] != null
                      and ($f[.] | type) == "object"
                      and ($f[.] | has("type")))))
    }' 2>/dev/null || {
      jq -nc --arg ref "$ref" '{ok: false, ref: $ref, message: "could not read what that flake exposes"}'
    }
}

# One rule for an input name, for add and remove alike: the pattern
# `flake list` parses, so anything declared here is also listed here. Nix
# would also take `'`; nothing is lost by leaving it out. Checked whole,
# because the name goes on into grep, awk and sed -- `add` once looked at
# the first character only, and `remove` at none, so `sub$` removed `sub`
# past the check meant to stop it (#29).
valid_input_name() {
  [[ ${1-} =~ ^[A-Za-z_][A-Za-z0-9_-]*$ ]] ||
    die "'${1-}' is not a usable input name: letters, digits, _ and -, starting with a letter or _. Nothing was changed."
}

# Declare an input. The riskiest write this project makes -- the system
# flake, where a bad line fails the whole machine's evaluation rather than
# one package -- so it follows cmd_opt_set's discipline below (backup,
# write, validate, restore, report nix's own words) with one step added
# for the lock and one taken BEFORE the write.
#
# The baseline matters more than it looks. Checking only afterwards means
# a flake that was already broken gets blamed on whatever was added last,
# which is this. So the question asked is a delta -- did THIS change it --
# not an absolute.
#
# What is deliberately NOT checked is whether a host still builds.
# Evaluating one costs minutes and proves far more than is at stake: an
# input nothing imports cannot break a host. Parse, resolve, lock.
cmd_flake_add() {
  local nofollows=false noflake=false
  while [ $# -gt 0 ]; do
    case $1 in
      --no-follows) nofollows=true; shift ;;
      --no-flake) noflake=true; nofollows=true; shift ;;
      *) break ;;
    esac
  done
  [ $# -eq 2 ] && [[ $1 != -* ]] && [[ $2 != -* ]] ||
    die "usage: nixarchy-pkg flake add [--no-follows] [--no-flake] <name> <flakeref>"
  local name=$1 ref=$2
  valid_input_name "$name"
  # The ref goes between quotes in the system flake, so it is data or it
  # is refused: a quote, a backslash or ${ in it would write Nix that
  # parses and means something else, and parse and lock would not notice
  # (#29). No real flakeref needs any of them. [[:graph:]] rather than a
  # range like [!-~]: a range is collation order, and under a UTF-8 locale
  # it refused an ordinary path.
  [[ $ref =~ ^[[:graph:]]+$ ]] && [[ $ref != *[\"\\\$\`]* ]] ||
    die "that flakeref has a character a flakeref never needs (quotes, backslash, \$, backtick or whitespace). Nothing was written."
  need nix
  begin_write

  local dir="${NIXARCHY_FLAKE:-/etc/nixos}" file lock
  file="$dir/flake.nix"; lock="$dir/flake.lock"
  [ -w "$file" ] || die "cannot write $file"
  # Before ANY nix call: `nix flake metadata` writes a lock the flake lacks.
  guard "$file" "$lock"

  local at; at=$(flake_anchor "$file") ||
    die "cannot find where $file opens -- its outer { is not on a line of its own, so I do not know where a top-level line would go. Add the input by hand."

  if grep -qE "#@flake-input ${name}\$" "$file"; then
    die "'$name' is already declared here by this tool"
  fi
  if flake_names own | grep -qxF "$name"; then
    die "'$name' is already an input of this flake. Two definitions of one input is an error, so nothing was changed."
  fi

  # A warning, not a refusal. See flake_names.
  local warn=""
  if flake_names nixarchy | grep -qxF "$name"; then
    warn="nixarchy also has an input called '$name'. If this flake hands its modules nixarchy's inputs merged over its own -- the installer's template does -- yours will be locked and then silently ignored. If it passes its own inputs straight through, this is fine."
  fi

  local err; err=$(mktemp)

  if ! timeout -k 10 120 "${NIX[@]}" flake metadata "$dir" >/dev/null 2>"$err" 9>&- 8>&-; then
    die "this flake does not evaluate as it stands, so I have changed nothing rather than add to a broken file: $(nix_why "$err")"
  fi

  # After the outer brace, so it lands at the top level of the flake's own
  # attrset. Nix merges it with whatever `inputs = { ... }` is already
  # there, which is why the existing block is never touched.
  local line="  inputs.${name}.url = \"${ref}\";  #@flake-input ${name}"
  local tmp; tmp=$(mktemp)
  # Through the environment, not -v, which would process escapes in it.
  NIXARCHY_PKG_LINE="$line" NIXARCHY_PKG_EXTRA="$(if $noflake; then printf '  inputs.%s.flake = false;  #@flake-input %s' "$name" "$name"; fi)" \
    awk -v at="$at" 'NR == at { print; print ENVIRON["NIXARCHY_PKG_LINE"];
      if (ENVIRON["NIXARCHY_PKG_EXTRA"] != "") print ENVIRON["NIXARCHY_PKG_EXTRA"]; next } { print }' \
      "$file" > "$tmp"

  if ! nix-instantiate --parse "$tmp" >/dev/null 2>"$err" 9>&- 8>&-; then
    die "that would have left $file unparseable, so nothing was changed: $(nix_why "$err")"
  fi
  cp "$tmp" "$file"   # not mv; see cmd_opt_set (#39)

  if ! timeout -k 10 120 "${NIX[@]}" flake lock "$dir" >/dev/null 2>"$err" 9>&- 8>&-; then
    die "could not lock '$ref', so nothing was changed: $(nix_why "$err")"
  fi

  local follows=false
  if ! $nofollows && jq -e --arg n "$name" '
    (.nodes[.root].inputs.nixpkgs | type) == "string" and
    ((.nodes[.root].inputs[$n]) as $k | ($k | type) == "string" and
      ((.nodes[$k].inputs.nixpkgs // null) | type) == "string")' "$lock" >/dev/null; then
    follows=true
    tmp=$(mktemp)
    NIXARCHY_PKG_LINE="  inputs.${name}.inputs.nixpkgs.follows = \"nixpkgs\";  #@flake-input ${name}" \
      awk -v at="$at" 'NR == at + 1 { print; print ENVIRON["NIXARCHY_PKG_LINE"]; next } { print }' \
        "$file" > "$tmp"
    if ! nix-instantiate --parse "$tmp" >/dev/null 2>"$err" 9>&- 8>&-; then
      die "that would have left $file unparseable, so nothing was changed: $(nix_why "$err")"
    fi
    cp "$tmp" "$file"
    if ! timeout -k 10 120 "${NIX[@]}" flake lock "$dir" >/dev/null 2>"$err" 9>&- 8>&-; then
      die "could not lock '$ref' with nixpkgs follows, so nothing was changed: $(nix_why "$err")"
    fi
  fi

  if ! timeout -k 10 120 "${NIX[@]}" flake metadata "$dir" >/dev/null 2>"$err" 9>&- 8>&-; then
    die "the flake stopped evaluating with '$name' in it, so nothing was changed: $(nix_why "$err")"
  fi
  committed

  # The adapter has not inspected this flake's outputs, so it cannot name
  # a module to import. `flake show` lets the caller see what it offers.
  jq -nc --arg name "$name" --arg ref "$ref" --arg warn "$warn" --argjson follows "$follows" \
    '{ok: true, name: $name, url: $ref, follows: $follows,
      message: (("declared " + $name + " and locked it -- run \u0027nixarchy-pkg flake show " + $ref + "\u0027 to see what it offers")
                + (if $follows then " -- follows this flake\u0027s nixpkgs" else "" end)
                + (if $warn == "" then "" else " -- " + $warn end))}'
}

# Removal refuses rather than succeeds-and-breaks. Taking out a
# declaration something else depends on fails evaluation, which is the one
# thing this must never do quietly.
cmd_flake_remove() {
  local name=${1-}
  [ -n "$name" ] || die "usage: nixarchy-pkg flake remove <name>"
  valid_input_name "$name"
  need nix
  begin_write

  local dir="${NIXARCHY_FLAKE:-/etc/nixos}" file lock
  file="$dir/flake.nix"; lock="$dir/flake.lock"
  [ -w "$file" ] || die "cannot write $file"
  grep -qE "#@flake-input ${name}\$" "$file" ||
    die "no input '$name' declared here by this tool. Nothing was changed."
  # Before ANY nix call: `nix flake metadata` writes a lock the flake lacks.
  guard "$file" "$lock"

  # The same baseline as add: a flake that was already broken is not this
  # removal's fault, and must not look like it (#29).
  local err; err=$(mktemp)
  if ! timeout -k 10 120 "${NIX[@]}" flake metadata "$dir" >/dev/null 2>"$err" 9>&- 8>&-; then
    die "this flake does not evaluate as it stands, so I have changed nothing rather than remove from a broken file: $(nix_why "$err")"
  fi

  # Anything that names it other than the declaration itself -- an import
  # somebody pasted, a specialArgs reference -- in ANY .nix file of the
  # flake, not just flake.nix: a host module handed `inputs` and using
  # inputs.<name> is the case that matters most (#29).
  #
  # A whole Nix identifier, bounded by what cannot be part of one, so that
  # `sub-projects` is not `sub`; `-` and `'` are identifier characters.
  # It stays conservative: the name inside a string or a comment still
  # counts, and the refusal says where, so a false alarm can be removed by
  # hand. -v is safe here: the name was validated above.
  #
  # One find + awk, stopping at the first hit, rather than grep into head:
  # an empty answer here means "go ahead and remove it", so a match lost to
  # a pipe is a declaration removed while something still uses it.
  local used
  # The slash follows a flake directory that is itself a symlink, as
  # /etc/nixos often is; find follows no link below it, so `result` build
  # links stay out. -xtype f keeps linked files and drops dangling links (#117).
  used=$(find "${dir%/}/" -name .git -prune -o -name '*.nix' -xtype f \
    -exec awk -v n="$name" '
      BEGIN { re = "(^|[^A-Za-z0-9_'"'"'-])" n "([^A-Za-z0-9_'"'"'-]|$)" }
      $0 ~ re && $0 !~ ("#@flake-input " n "$") { print FILENAME ":" FNR; exit }' {} +) ||
    die "could not search every .nix file under $dir for '$name', so its declaration stays. Nothing was changed."
  used=${used%%$'\n'*}
  if [ -n "$used" ]; then
    die "'$name' is still referred to at $used, so removing its declaration could break evaluation. Take that reference out first -- or, if that line only mentions the name in a string or a comment, remove the input by hand."
  fi

  if [ -r "$lock" ]; then
    local follower
    # Two shapes, and missing the second is how this check quietly does
    # nothing: a direct dependency is stored as the node name, a string,
    # while a `follows` is stored as a PATH -- ["mine"] -- so comparing
    # against the string alone never matches the case this exists for.
    follower=$(jq -r --arg n "$name" '
      .nodes | to_entries
      | map(select(.value.inputs? // {} | to_entries
                   | any(.value == $n
                         or ((.value | type) == "array" and .value[0] == $n))))
      | map(.key) | map(select(. != "root")) | first // empty' "$lock" 2>/dev/null || true)
    if [ -n "$follower" ]; then
      die "'$follower' follows '$name' in flake.lock, so removing it would break evaluation. Nothing was changed."
    fi
  fi

  local tmp; tmp=$(mktemp)

  # Not `sed -i`: it writes a temp file beside the target and renames it, so
  # although GNU sed copies the mode across, the inode is still replaced --
  # which loses the owner and turns a symlinked flake.nix into a real file.
  # Same reason the other three writers use cp (#39).
  sed -E "/#@flake-input ${name}\$/d" "$file" > "$tmp"

  if ! nix-instantiate --parse "$tmp" >/dev/null 2>"$err" 9>&- 8>&-; then
    die "that would have left $file unparseable, so nothing was changed: $(nix_why "$err")"
  fi
  cp "$tmp" "$file"   # not mv; see cmd_opt_set (#39)
  if ! timeout -k 10 120 "${NIX[@]}" flake lock "$dir" >/dev/null 2>"$err" 9>&- 8>&-; then
    die "could not lock the flake without '$name', so nothing was changed: $(nix_why "$err")"
  fi
  if ! timeout -k 10 120 "${NIX[@]}" flake metadata "$dir" >/dev/null 2>"$err" 9>&- 8>&-; then
    die "the flake stopped evaluating without '$name', so nothing was changed: $(nix_why "$err")"
  fi
  committed

  # nix flake lock prunes the input and its dependencies (Nix 2.35.6).
  # List reads the lock; leaving it would keep the input visible and block re-add.
  jq -nc --arg name "$name" '{ok: true, name: $name, message: ("removed " + $name + " -- the flake still parses, locks and evaluates its metadata; hosts were not evaluated")}'
}

cmd_flake_update() {
  [ $# -eq 1 ] || die "usage: nixarchy-pkg flake update <name>"
  local name=$1
  valid_input_name "$name"
  need nix
  begin_write

  local dir="${NIXARCHY_FLAKE:-/etc/nixos}" file lock key err snap lc ans
  file="$dir/flake.nix"; lock="$dir/flake.lock"
  [ -r "$lock" ] || die "no flake.lock in $dir -- nothing is locked yet. Nothing was changed."
  [ -w "$lock" ] && [ -w "$dir" ] || die "cannot write $lock. Nothing was changed."
  key=$(jq -r --arg n "$name" '.nodes[.root].inputs[$n] // empty | if type == "array" then "follows:" + join("/") else . end' "$lock") ||
    die "cannot read $lock. Nothing was changed."
  [ -n "$key" ] || die "'$name' is not an input of this flake's lock. Nothing was changed."
  case $key in follows:*) die "$name follows ${key#follows:}; update that one. Nothing was changed." ;; esac
  guard "$file" "$lock"
  snap=$(mktemp); cp "$lock" "$snap"
  err=$(mktemp)
  if ! (cd "$dir" && timeout -k 10 120 "${NIX[@]}" flake metadata) >/dev/null 2>"$err" 9>&- 8>&-; then
    die "this flake does not evaluate as it stands, so I have changed nothing rather than update a broken file: $(nix_why "$err")"
  fi
  if ! cmp -s "$snap" "$lock"; then
    die "metadata changed other inputs in flake.lock; update them separately. Nothing was changed."
  fi
  if ! (cd "$dir" && timeout -k 10 120 "${NIX[@]}" flake update "$name") >/dev/null 2>"$err" 9>&- 8>&-; then
    die "could not update $name, so nothing was changed: $(nix_why "$err")"
  fi
  if ! (cd "$dir" && timeout -k 10 120 "${NIX[@]}" flake metadata) >/dev/null 2>"$err" 9>&- 8>&-; then
    die "the flake stopped evaluating after updating '$name', so nothing was changed: $(nix_why "$err")"
  fi
  if cmp -s "$snap" "$lock"; then lc=false; else lc=true; fi
  ans=$(jq -nc --arg name "$name" --argjson lc "$lc" --slurpfile a "$snap" --slurpfile b "$lock" '
    ($a[0]) as $old | ($b[0]) as $new |
    ($old.nodes[$old.nodes[$old.root].inputs[$name]].locked.lastModified // null) as $from |
    ($new.nodes[$new.nodes[$new.root].inputs[$name]].locked.lastModified // null) as $to |
    ([ $new.nodes | to_entries[] | select(.key != "root" and
       (.value.locked.narHash != $old.nodes[.key].locked.narHash)) | .key ]) as $moved |
    ([ $old.nodes | keys[] | . as $key | select($key != "root" and ($new.nodes | has($key) | not)) ]) as $removed |
    (if $from == null then "an unknown date" else ($from | todate[:10]) end) as $fromDate |
    (if $to == null then "an unknown date" else ($to | todate[:10]) end) as $toDate |
    ($new.nodes[$new.root].inputs[$name]) as $named |
    {ok: true, name: $name, changed: ($moved | length > 0), lockChanged: $lc,
     moved: $moved, removed: $removed, from: $from, to: $to,
     message: (if ($moved | length) > 0 then
       (if ($moved | index($named)) == null
        then "updated " + $name + "\u0027s dependencies (" + ($moved | join(", ")) + ")"
        else "updated " + $name end) + ": " + $fromDate + " -> " + $toDate + ". Nothing is built until you apply."
       elif $lc then $name + ": a newer revision with the same contents -- nothing to rebuild"
       else $name + " is already up to date" end)}' 2>"$err") ||
    die "could not read the updated lock. Nothing was changed."
  committed
  printf '%s\n' "$ans"
}

# Root inputs from the lock, plus marked lines not locked yet.
cmd_flake_list() {
  local dir="${NIXARCHY_FLAKE:-/etc/nixos}" file lock source
  file="$dir/flake.nix"; lock="$dir/flake.lock"; source=/dev/null
  [ -r "$file" ] || { jq -nc --arg dir "$dir" '{ok: true, dir: $dir, stale: false, inputs: []}'; return; }
  [ -r "$lock" ] && source="$lock"
  jq -nc --arg dir "$dir" \
    --rawfile marks <(awk '
      /#@flake-input [A-Za-z_][A-Za-z0-9_-]*$/ {
        n = $0; sub(/^.*#@flake-input /, "", n)
        u = ""
        if ($0 ~ "^[[:space:]]*inputs\\." n "\\.url[[:space:]]*=[[:space:]]*\"[^\"]+\";[[:space:]]*#@flake-input " n "$") {
          u = $0; sub(/^[^"]*"/, "", u); sub(/".*/, "", u)
        }
        print n "\t" u
      }' "$file") \
    --slurpfile locks "$source" '
    def original($o; $dir):
      if ($o | type) != "object" then null
      elif (["github", "gitlab", "sourcehut"] | index($o.type)) then
        ($o.type + ":" + $o.owner + "/" + $o.repo
         + (if ($o.ref // "") != "" and ($o.ref | contains("/") | not) and ($o.rev == null)
            then "/" + $o.ref else "" end)
         + (if $o.host != null and $o.host != ({github:"github.com",gitlab:"gitlab.com",sourcehut:"git.sr.ht"}[$o.type])
            then "?host=" + ($o.host | @uri) else "" end))
      elif $o.type == "git" then "git+" + $o.url
      elif $o.type == "tarball" or $o.type == "file" then $o.url
      elif $o.type == "indirect" then $o.id + (if $o.ref then "/" + $o.ref else "" end)
      elif $o.type == "path" then "path:" + (if ($o.path | startswith("/")) then $o.path else $dir + "/" + $o.path end)
      else null end
      | if . == null then null else
          . as $base
          | ([if $o.rev then "rev=" + ($o.rev | @uri) else empty end,
              if $o.type == "git" and $o.ref then "ref=" + ($o.ref | @uri) else empty end,
              if (["github","gitlab","sourcehut"] | index($o.type)) and $o.ref
                 and (($o.ref | contains("/")) or $o.rev) then "ref=" + ($o.ref | @uri) else empty end,
              if $o.dir then "dir=" + ($o.dir | @uri) else empty end] | join("&")) as $q
          | $base + (if $q == "" then "" elif ($base | contains("?")) then "&" + $q else "?" + $q end)
        end;
    ($locks[0] // {}) as $l
    | (reduce ($marks | split("\n")[] | select(length > 0) | split("\t")) as $m
        ({}; .[$m[0]] = (if ($m[1] // "") != "" then $m[1] else (.[ $m[0] ] // "") end))) as $marked
    | (($l.nodes // {})[($l.root // "root")].inputs // {}) as $root
    | {ok: true, dir: $dir, stale: ([$marked | keys[] | select($root[.] == null)] | length > 0),
       inputs: ((($root | keys) + ($marked | keys) | unique | sort) | map(
         . as $name | $root[$name] as $entry
         | (if ($entry | type) == "string" then $l.nodes[$entry] else null end) as $node
         | ($marked | has($name)) as $mine
         | {name: $name,
            url: (if $mine then (if $marked[$name] == "" then null else $marked[$name] end) else original($node.original; $dir) end),
            mine: $mine, flake: ($node.flake != false),
            follows: (if ($entry | type) == "array" then ($entry | join("/")) else null end),
            locked: ($root | has($name)),
            inspectable: (if ($entry | type) == "array" then false
                          elif $mine then ($marked[$name] != "")
                          else original($node.original; $dir) != null end),
            lastModified: ($node.locked.lastModified // null)}))}' \
    || die "could not read $lock"
}

cmd_flake() {
  local action=${1-}; shift || true
  case "$action" in
    show)   cmd_flake_show "$@" ;;
    add)    cmd_flake_add "$@" ;;
    remove) cmd_flake_remove "$@" ;;
    update) cmd_flake_update "$@" ;;
    list)   cmd_flake_list "$@" ;;
    *) die "flake takes show, add, remove, update or list, not '${action:-nothing}'" ;;
  esac
}
