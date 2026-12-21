# Shared by the server scripts.

# While a file is being sourced, zsh puts its own path in $0.
root="${0:A:h:h:h}"
server_dir="$root/Server"
secrets="$root/App/Config/Secrets.xcconfig"
service="folium-server"

fail() { print -u2 -- "$1"; exit 1 }

require() {
  for tool in "$@"; do command -v "$tool" >/dev/null || fail "Falta instalar: $tool"; done
}

# Values of the app that stay out of the repository.
read_setting() {
  [[ -f "$secrets" ]] || return 0
  sed -n "s/^$1 *= *//p" "$secrets" | tail -1
}

# Replaces or adds one line and leaves the others alone.
write_setting() {
  touch "$secrets"
  chmod 600 "$secrets"
  local others="$(grep -v "^$1 *=" "$secrets" || true)"
  print -r -- "${others:+$others
}$1 = $2" > "$secrets"
}

# Lets only this app use the server. Created once and kept with the other private values.
ensure_app_token() {
  [[ -n "$(read_setting FOLIUM_APP_TOKEN)" ]] || write_setting FOLIUM_APP_TOKEN "$(openssl rand -hex 32)"
}

server_host() {
  railway domain list --service "$service" --json 2>/dev/null \
    | grep -oE '[a-z0-9.-]+\.up\.railway\.app' | head -1 || true
}

# Waits up to a minute for the health page to contain the text.
wait_for_health() {
  for _ in {1..20}; do
    curl -fsS --max-time 5 "https://$1/health" 2>/dev/null | grep -q "$2" && return 0
    sleep 3
  done
  return 1
}
