#!/usr/bin/env bash
# Installe les outils de développement depuis les paquets Ubuntu : GoogleTest (libgtest-dev), fmt (libfmt-dev),
# gcovr (rapport de couverture), clang-format, gh (GitHub CLI ; authentification une fois par « gh auth login »),
# client et serveur OpenSSH. sshd n'est pas lancé ; clés d'hôte supprimées de l'image (sinon partagées par tous les
# containers), créées au premier lancement : sudo ssh-keygen -A && sudo mkdir -p /run/sshd && sudo /usr/sbin/sshd
# Utilisé par l'image (Dockerfile). Demande root (ou sudo).
set -euo pipefail
SUDO=""
if [ "$(id -u)" -ne 0 ]; then SUDO="sudo"; fi
if ls /usr/lib/*/cmake/GTest/GTestConfig.cmake > /dev/null 2>&1 && [ -f /usr/include/fmt/format.h ] \
  && command -v gcovr > /dev/null 2>&1 && command -v clang-format > /dev/null 2>&1 \
  && command -v gh > /dev/null 2>&1 && command -v ssh > /dev/null 2>&1 && [ -x /usr/sbin/sshd ]; then
  echo "outils de développement déjà installés"
  exit 0
fi
export DEBIAN_FRONTEND=noninteractive
$SUDO apt-get update -qq
$SUDO apt-get install -y -qq --no-install-recommends libgtest-dev libfmt-dev gcovr clang-format gh \
  openssh-client openssh-server
$SUDO rm -f /etc/ssh/ssh_host_*
