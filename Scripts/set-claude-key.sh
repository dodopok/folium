#!/bin/zsh
# Stores the Claude key on the server. Run it yourself: the key is typed without showing on the screen, goes straight
# to Railway and is never written to this computer. It also creates the token that lets only this app use the server.
set -euo pipefail
source "${0:A:h}/lib/common.sh"

require railway openssl curl
cd "$server_dir"
host="$(read_setting FOLIUM_SERVER_HOST)"
[[ -n "$host" ]] || fail "Suba o servidor primeiro: Scripts/deploy-server.sh"

read -rs "key?Cole a chave do Claude (ela não aparece na tela) e aperte Enter: "
print
[[ "$key" == sk-ant-* ]] || fail "Isso não parece uma chave do Claude. Nada foi enviado."

token="$(read_setting FOLIUM_APP_TOKEN)"
if [[ -z "$token" ]]; then
  token="$(openssl rand -hex 32)"
  write_setting FOLIUM_APP_TOKEN "$token"
fi

# Through standard input, so the values never show up in the list of running programs.
print -rn -- "$token" | railway variable set APP_TOKEN --stdin --skip-deploys --service "$service" >/dev/null
print -rn -- "$key" | railway variable set ANTHROPIC_API_KEY --stdin --service "$service" >/dev/null
unset key token

print "Chave guardada. Esperando o servidor reiniciar"
wait_for_health "$host" '"configured":true' || fail "O servidor não respondeu. Veja: railway logs --service $service"
print "Pronto. A próxima versão do app já usa o servidor."
