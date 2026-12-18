.pragma library

// Fetches GitHub profiles and avatars for the "who is here" rows. This is
// profilesCommand() from the Omarchy Elsewhen Model.js (see NOTICE), with the
// cache folder moved to ~/.cache/dms-elsewhen/people.

var GITHUB_HANDLE = /^[A-Za-z0-9](?:[A-Za-z0-9-]{0,38})$/

function profilesCommand(handles) {
  var script = [
    'dir="${XDG_CACHE_HOME:-$HOME/.cache}/dms-elsewhen/people"',
    'mkdir -p "$dir" && chmod 700 "$dir" || exit 0',
    'fetch() {',
    '  local tmp',
    '  tmp=$(mktemp "$dir/.fetch.XXXXXX") || return 1',
    '  if curl -fsSL --max-time 8 --proto =https --proto-redir =https --globoff -o "$tmp" --url "$1"; then',
    '    mv -f "$tmp" "$2"',
    '  else',
    '    rm -f "$tmp"',
    '    return 1',
    '  fi',
    '}',
    'for h; do',
    '  json="$dir/$h.json" img="$dir/$h.avatar"',
    '  (',
    '    flock -w 30 9 || exit 0',
    '    fresh=1',
    '    if [[ ! -s $json || -n $(find "$json" -mmin +10080) ]]; then',
    '      fetch "https://api.github.com/users/$h" "$json" && fresh=0',
    '    fi',
    '    if [[ -s $json ]] && { (( fresh == 0 )) || [[ ! -s $img ]]; }; then',
    '      id=$(jq -r \'.id // empty | tostring\' "$json")',
    '      [[ $id =~ ^[0-9]+$ ]] && fetch "https://avatars.githubusercontent.com/u/$id?s=96" "$img"',
    '    fi',
    '  ) 9>>"$dir/.$h.lock"',
    '  [[ -s $img ]] || img=""',
    '  [[ -s $json ]] && jq -c --arg h "$h" --arg img "$img" \'{handle: $h, login: (.login // $h | tostring), name: (.name // "" | tostring), avatar: $img}\' "$json"',
    'done',
    'true'
  ].join("\n")
  var valid = (handles || []).filter(function(h) { return GITHUB_HANDLE.test(String(h)) })
  return ["bash", "-c", script, "bash"].concat(valid.map(function(h) { return String(h).toLowerCase() }))
}
