#!/usr/bin/env bash
# Job steps. Every step writes its output to files under $RUNNER_TEMP; the log only shows "job-N ok" / "job-N fehler".
set -uo pipefail
STEP="${1:-}"; shift || true
T="$RUNNER_TEMP"; W="$T/w"; O="$T/o"
ok() { echo "$1 ok"; }
bad() { echo "$1 fehler"; exit 1; }

case "$STEP" in
  tools)
    r=1
    for t in 1 2 3; do
      { sudo apt-get update -qq && sudo apt-get install -y -qq xvfb libgl1-mesa-dri libegl1 age && pipx install --force portablemc==5.0.6; } > "$T/tools.log" 2>&1 && { r=0; break; }
      [ "$t" -lt 3 ] && sleep $(( t * 30 ))
    done
    [ "$r" = 0 ] && ok "tools" || bad "tools"
    ;;
  input)
    # the only step that sees the key: decrypt, then remove the key file (the key is not in any later step's environment)
    [[ "${P:-}" =~ ^p-[0-9a-z-]{1,60}\.bin$ ]] || bad "input"
    umask 077; printf '%s\n' "${K1:-}" > "$T/k"; unset K1
    { curl -sSfL -o "$T/p.bin" "https://github.com/$GITHUB_REPOSITORY/releases/download/data/$P" \
        && mkdir -p "$W" && age -d -i "$T/k" "$T/p.bin" | tar -xzf - -C "$W"; } > "$T/input.log" 2>&1
    R=$?; shred -u "$T/k" 2>/dev/null || rm -f "$T/k"; rm -f "$T/p.bin"
    [ $R -eq 0 ] && ok "input" || bad "input"
    ;;
  deps)
    [[ "${K:-}" =~ ^g[0-9a-f]{20}$ ]] || bad "job-0"
    mkdir -p "$O"
    (cd "$W" && bash job.sh deps "$O") > "$O/log.txt" 2>&1; R=$?
    rm -rf "$W" "$O"
    [ $R -eq 0 ] && ok "job-0" || bad "job-0"
    ;;
  go)
    N="${1:-}"; [[ "$N" =~ ^[0-9]{1,3}$ ]] || bad "job-?"
    mkdir -p "$O"
    (cd "$W" && bash job.sh "$N" "$O") > "$O/log.txt" 2>&1 && ok "job-$N" || bad "job-$N"
    ;;
  seal)
    N="${1:-}"; [[ "$N" =~ ^[0-9]{1,3}$ ]] || exit 0
    mkdir -p "$O"; tar -C "$T" -czf - o 2>/dev/null | age -R public.key -o "$T/o-$N.age" 2>/dev/null
    rm -rf "$W" "$O"
    ;;
  publish)
    [[ "${P:-}" =~ ^p-[0-9a-z-]{1,60}\.bin$ ]] || bad "job-3"
    [[ "${RID:-}" =~ ^[0-9]+$ ]] || bad "job-3"
    mkdir -p o; [ -n "$(ls o 2>/dev/null)" ] || echo none > o/none
    {
      tar -cf "r-$RID.tar" o
      gh release view data > /dev/null 2>&1 || gh release create data --title data --notes "" --latest=false
      gh release upload data "r-$RID.tar" --clobber
      gh release delete-asset data "$P" -y || true
      for a in $(gh api "repos/$GITHUB_REPOSITORY/actions/runs/$RID/artifacts" --jq '.artifacts[].id'); do
        gh api -X DELETE "repos/$GITHUB_REPOSITORY/actions/artifacts/$a"
      done
    } > /dev/null 2>&1 && ok "job-3" || bad "job-3"
    ;;
  *) exit 2 ;;
esac
