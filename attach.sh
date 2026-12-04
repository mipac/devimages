#!/usr/bin/env bash
# Sur le poste : affiche les fenêtres et le son d'un container lancé par run.sh ou en devcontainer (serveur Xpra) :
#   ./attach.sh [port]   port publié du serveur Xpra (XPRA_PORT, 14500 par défaut ; devcontainer amd64 : 14501)
# Attend que le serveur réponde, attache le client Xpra (brew install --cask xpra ; sinon client HTML5 dans le
# navigateur) et le surveille : quand le serveur disparaît (container arrêté) ou sur Ctrl-C, ferme le client et ses
# processus de son et de micro. Indispensable : le client macOS ne se ferme pas de lui-même (il ignore SIGTERM et
# reste dans le Dock après la déconnexion, micro ouvert).
# XPRA_MIC=on : micro allumé dès le début (sinon coupé, à allumer dans le menu Xpra). Compatible bash 3.2 (macOS).
set -euo pipefail
port=${1:-${XPRA_PORT:-14500}}
url=http://127.0.0.1:$port/
up() { curl -fs -o /dev/null --max-time 2 "$url"; }

ready=0
for _ in $(seq 120); do
  if up; then
    ready=1
    break
  fi
  sleep 0.5
done
if [ $ready -eq 0 ]; then
  echo "attach.sh : pas de serveur Xpra sur 127.0.0.1:$port" >&2
  exit 1
fi

client=$(command -v xpra || true)
for c in /Applications/Xpra.app/Contents/MacOS/Xpra /Applications/Xpra.app/Contents/Helpers/Xpra; do
  if [ -z "$client" ] && [ -x "$c" ]; then client=$c; fi
done
if [ -z "$client" ]; then
  echo "attach.sh : client Xpra absent (brew install --cask xpra) : client HTML5 dans le navigateur" >&2
  if command -v open > /dev/null 2>&1; then open "$url"; else xdg-open "$url"; fi
  exit 0
fi

"$client" attach "tcp://127.0.0.1:$port/" --reconnect=no --microphone="${XPRA_MIC:-off}" \
  > "${TMPDIR:-/tmp}/xpra-client-$port.log" 2>&1 &
pid=$!
stop()
{
  local kids
  kids=$(pgrep -P "$pid" | tr '\n' ' ' || true)
  kill -KILL "$pid" $kids 2> /dev/null || true
}
trap stop EXIT
while kill -0 "$pid" 2> /dev/null && up; do sleep 1; done
