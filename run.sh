#!/usr/bin/env bash
# Lance l'image de développement (./image.sh build <arch>) avec affichage et son :
#   ./run.sh <amd64|arm64> [commande...]   commande dans le container (bash par défaut), dossier courant monté sur /src
# Les fenêtres et le son des applis lancées dans le container (Python, Qt, Electron, ImGui...) arrivent sur le poste :
#   Mac (Colima) : le container démarre un serveur Xpra (écran virtuel :100, OpenGL 4.5 en logiciel par Mesa
#     llvmpipe, son par son propre PulseAudio) ; le client Xpra du Mac (brew install --cask xpra) affiche chaque
#     fenêtre comme une fenêtre macOS. Sans client installé : client HTML5 ouvert dans le navigateur. Port publié sur
#     127.0.0.1 seulement (XPRA_PORT, 14500 par défaut ; un port par container lancé en même temps). Côté container :
#     devimages-session (bin/), côté Mac : attach.sh, communs avec les devcontainers (.devcontainer/).
#     Serveur SSH dans le container (utilisateur vscode, clés seulement : ~/.ssh/authorized_keys de l'hôte), publié
#     sur 127.0.0.1 (SSH_PORT, 2223 par défaut ; off : ni sshd ni ~/.ssh) ; depuis le tailnet : tailscale serve.
#     ~/.ssh de l'hôte monté en lecture seule (clés et config pour git/ssh depuis le container). Clés d'hôte de sshd
#     gardées dans ~/.config/devimages/ssh (même identité d'un container à l'autre, pas d'alerte « host key changed »).
#     Les sessions SSH ont l'affichage et le son (DISPLAY, PULSE_SERVER) ; elles s'arrêtent avec run.sh.
#     Micro : XPRA_MIC=on l'envoie au container dès le lancement (source PulseAudio par défaut ; macOS demande
#     l'autorisation à Xpra.app la première fois). Sinon coupé, activable dans le menu Xpra de la barre des menus.
#   Linux : pas de Xpra, l'affichage de l'hôte est partagé (socket X11 : DISPLAY, y compris XWayland), le GPU passé
#     s'il y en a un (NVIDIA : --gpus all et la capacité graphics du NVIDIA Container Toolkit ; Intel/AMD :
#     /dev/dri), le son par le socket PulseAudio de l'hôte (PipeWire le fournit aussi).
# GUI_WORKDIR : dossier monté sur /src (dossier courant par défaut).
# Compatible avec le bash 3.2 de macOS.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)

usage() { sed -n '2,3p' "$0" | sed 's/^# \?//' >&2; exit 1; }
[ $# -ge 1 ] || usage
arch=$1
shift
case $arch in
  amd64 | arm64) ;;
  *) usage ;;
esac
[ $# -gt 0 ] || set -- bash
image=$("$here/image.sh" tag "$arch")
workdir=${GUI_WORKDIR:-$PWD}
tty=-i
if [ -t 0 ] && [ -t 1 ]; then tty=-it; fi

case $(uname -s) in
  Darwin)
    port=${XPRA_PORT:-14500}
    name=devimages-$arch-$port
    attach_pid=""
    # Arrêt : container (serveur Xpra) puis attach.sh, qui ferme le client du Mac et ses processus de son et de micro.
    cleanup()
    {
      docker rm -f "$name" > /dev/null 2>&1 || true
      if [ -n "$attach_pid" ]; then
        kill "$attach_pid" 2> /dev/null || true
        wait "$attach_pid" 2> /dev/null || true
      fi
    }
    trap cleanup EXIT
    # SSH : port publié, ~/.ssh de l'hôte (lecture seule), clés d'hôte de sshd persistantes dans ~/.config (le
    # montage de /etc/ssh/devimages fait démarrer sshd par devimages-session).
    ssh_port=${SSH_PORT:-2223}
    ssh_args=()
    if [ "$ssh_port" != off ]; then
      keydir=${XDG_CONFIG_HOME:-$HOME/.config}/devimages/ssh
      mkdir -p "$keydir"
      chmod 700 "$keydir"
      ssh_args=(-p "127.0.0.1:$ssh_port:22" -v "$keydir:/etc/ssh/devimages")
      if [ -d "$HOME/.ssh" ]; then ssh_args+=(-v "$HOME/.ssh:/home/vscode/.ssh:ro"); fi
    fi
    # devimages-session (processus principal) : serveur Xpra, et sshd si les clés d'hôte sont montées.
    docker run -d --name "$name" --platform "linux/$arch" \
      -p "127.0.0.1:$port:14500" ${ssh_args[@]+"${ssh_args[@]}"} \
      -v "$workdir:/src" -w /src \
      --user 1000:1000 -e XDG_RUNTIME_DIR=/tmp/xdg-1000 --shm-size=1g \
      "$image" devimages-session > /dev/null
    # Attente du serveur (sa page HTML5 répond).
    ready=0
    for _ in $(seq 60); do
      if curl -fs -o /dev/null "http://127.0.0.1:$port/"; then
        ready=1
        break
      fi
      sleep 0.5
    done
    if [ $ready -eq 0 ]; then
      echo "run.sh : le serveur Xpra ne répond pas sur 127.0.0.1:$port ; journal du container :" >&2
      docker logs --tail 30 "$name" >&2 || true
      exit 1
    fi
    # Client du Mac, surveillé par attach.sh.
    "$here/attach.sh" "$port" &
    attach_pid=$!
    # Commande dans le container : écran :100, son et micro par le PulseAudio de Xpra.
    docker exec $tty -e DISPLAY=:100 -e PULSE_SERVER=unix:/tmp/xdg-1000/pulse/native "$name" "$@"
    ;;
  Linux)
    args=(--rm --platform "linux/$arch" -v "$workdir:/src" -w /src --user "$(id -u):$(id -g)" --shm-size=1g)
    # Utilisateur de l'hôte : son dossier personnel n'existe pas dans l'image si son uid n'est pas 1000 (vscode).
    if [ "$(id -u)" -ne 1000 ]; then args+=(-e HOME=/tmp); fi
    # Affichage : socket X11 de l'hôte ; xhost autorise ce seul utilisateur local (même uid dans le container).
    # --ipc=host : mémoire partagée MIT-SHM du serveur X (Qt, Chromium).
    if [ -n "${DISPLAY:-}" ]; then
      if command -v xhost > /dev/null 2>&1; then xhost "+si:localuser:$(id -un)" > /dev/null; fi
      args+=(-e "DISPLAY=$DISPLAY" -v /tmp/.X11-unix:/tmp/.X11-unix:ro --ipc=host)
    else
      echo "run.sh : DISPLAY vide, pas d'affichage" >&2
    fi
    # GPU : NVIDIA (toolkit configuré dans Docker : capacité graphics pour OpenGL, en plus de CUDA), sinon /dev/dri.
    if command -v nvidia-smi > /dev/null 2>&1 && docker info 2> /dev/null | grep -qi 'runtimes.*nvidia'; then
      args+=(--gpus all -e "NVIDIA_DRIVER_CAPABILITIES=compute,utility,graphics")
    elif [ -d /dev/dri ]; then
      args+=(--device /dev/dri)
      for d in /dev/dri/renderD*; do
        if [ -e "$d" ]; then args+=(--group-add "$(stat -c %g "$d")"); fi
      done
    fi
    # Son : socket PulseAudio de l'hôte (PulseAudio ou PipeWire).
    sock=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/pulse/native
    if [ -S "$sock" ]; then args+=(-v "$sock:/run/pulse/native" -e PULSE_SERVER=unix:/run/pulse/native); fi
    docker run $tty "${args[@]}" "$image" "$@"
    ;;
  *)
    echo "run.sh : système non pris en charge : $(uname -s)" >&2
    exit 1
    ;;
esac
