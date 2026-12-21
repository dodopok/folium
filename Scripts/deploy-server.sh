#!/bin/zsh
# Sends the server to Railway, creating the project the first time, and tells the app where it is.
set -euo pipefail
source "${0:A:h}/lib/common.sh"

require railway curl
railway whoami >/dev/null 2>&1 || fail "Entre na Railway primeiro: railway login"

cd "$server_dir"
if ! railway status >/dev/null 2>&1; then
  print "Criando o projeto na Railway"
  railway init --name folium ${RAILWAY_WORKSPACE:+--workspace "$RAILWAY_WORKSPACE"} >/dev/null
  railway add --service "$service" >/dev/null
  railway link --service "$service" >/dev/null 2>&1 || true
fi

print "Enviando o servidor"
railway up . --path-as-root --service "$service" --ci

host="$(server_host)"
if [[ -z "$host" ]]; then
  railway domain --service "$service" >/dev/null
  host="$(server_host)"
fi
[[ -n "$host" ]] || fail "O servidor subiu, mas a Railway não devolveu o endereço."
write_setting FOLIUM_SERVER_HOST "$host"

wait_for_health "$host" '"ok":true' || fail "O servidor não respondeu. Veja: railway logs --service $service"
print "Servidor no ar em $host"
if ! curl -fsS "https://$host/health" | grep -q '"configured":true'; then
  print "Falta a chave do Claude: rode Scripts/set-claude-key.sh"
fi
