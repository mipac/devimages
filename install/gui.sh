#!/usr/bin/env bash
# Installe la couche graphique et son de l'image (lancée avec affichage et son par run.sh ; inerte en CI) :
#   - Xpra (dépôt xpra.org, dernière version publiée : 7.0 en décembre 2026 ; le paquet Ubuntu, 3.1, est trop
#     ancien pour les clients actuels) :
#     serveur X virtuel dont chaque fenêtre est affichée comme une fenêtre native sur le poste (client Xpra macOS,
#     ou client HTML5 dans un navigateur). Sert sur Mac ; sur un poste Linux, run.sh partage directement l'affichage
#     de l'hôte et Xpra n'est pas lancé.
#   - Mesa (llvmpipe : OpenGL 4.5 en logiciel quand il n'y a pas de GPU ; pilotes matériels si /dev/dri est passé)
#     et libglvnd (libGL, libEGL : le NVIDIA Container Toolkit y branche le pilote NVIDIA de l'hôte).
#   - Son : client PulseAudio (libpulse0, paplay/parec/pactl), alsa-utils (aplay/arecord), serveur pulseaudio
#     (utilisé par Xpra pour échanger le son et le micro avec le poste), ALSA redirigé vers PulseAudio
#     (/etc/asound.conf) pour les applis qui parlent ALSA.
#   - Bibliothèques d'exécution courantes des applis graphiques : Qt (xcb), Electron/Chromium (nss, gbm), polices.
# Utilisé par l'image (Dockerfile). Demande root (ou sudo).
set -euo pipefail
SUDO=""
if [ "$(id -u)" -ne 0 ]; then SUDO="sudo"; fi
if command -v xpra > /dev/null 2>&1 && command -v glxinfo > /dev/null 2>&1 && command -v pactl > /dev/null 2>&1; then
  echo "couche graphique et son déjà installée"
  exit 0
fi
. /etc/os-release
export DEBIAN_FRONTEND=noninteractive

# Dépôt Xpra : clé téléchargée à l'installation (pas versionnée), fichier .sources de la distribution.
$SUDO curl -fsSL -o /usr/share/keyrings/xpra.asc https://xpra.org/xpra.asc
$SUDO curl -fsSL -o /etc/apt/sources.list.d/xpra.sources \
  "https://raw.githubusercontent.com/Xpra-org/xpra/master/packaging/repos/$VERSION_CODENAME/xpra.sources"
$SUDO apt-get update -qq

# Sans les recommandés, comme le reste de l'image : ceux de Xpra en cascade font ~1,2 Go (ibus, CUPS, Vulkan, GTK4,
# fonds d'écran GNOME...). Pas le méta-paquet xpra (il impose le client GTK3, inutile dans le container) : serveur X11,
# codecs d'image, son (PulseAudio + GStreamer), client HTML5, et les modules Python recommandés qui servent au serveur.
$SUDO apt-get install -y -qq --no-install-recommends \
  xpra-server xpra-x11 xpra-codecs xpra-audio-server xpra-html5 \
  python3-gi-cairo python3-dbus python3-xdg python3-setproctitle python3-lxml \
  xvfb xauth x11-xserver-utils dbus-x11 \
  libgl1 libegl1 libgles2 libgl1-mesa-dri libglx-mesa0 libegl-mesa0 libgbm1 mesa-utils \
  pulseaudio pulseaudio-utils libpulse0 libasound2-plugins alsa-utils \
  libxkbcommon-x11-0 libxcb-cursor0 libxcb-icccm4 libxcb-keysyms1 libxcb-image0 libxcb-render-util0 \
  libxcb-shape0 libxcb-xinerama0 \
  libnss3 libasound2t64 \
  fonts-dejavu-core

# ALSA -> PulseAudio : PortAudio, sounddevice... passent par le serveur désigné par PULSE_SERVER (run.sh).
printf 'pcm.!default { type pulse }\nctl.!default { type pulse }\n' | $SUDO tee /etc/asound.conf > /dev/null
