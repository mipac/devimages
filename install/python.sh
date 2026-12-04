#!/usr/bin/env bash
# Installe Python pour le calcul : python3-venv et python3-pip (paquets Ubuntu), puis un venv /opt/venv (mis dans le
# PATH de l'image par le Dockerfile) avec la pile scientifique : numpy, scipy, matplotlib, pytest, ruff, et
# setuptools (pour « pip install -e . --no-build-isolation » sans réseau). PySide6-Essentials (Qt 6 officiel, LGPL,
# ~270 Mo : la wheel embarque Qt) : fenêtres matplotlib (QtAgg) et applis Qt, affichées par run.sh / Xpra ;
# pyqtgraph (tracés interactifs rapides, sur PySide6). Versions libres : les dernières de PyPI à
# chaque construction de l'image (comme les outils de développement, une même étiquette peut changer de versions).
# Venv et non pip du système : Ubuntu 24.04 refuse « pip install » hors venv (PEP 668). Le venv appartient à
# l'utilisateur vscode (uid 1000) : dans les devcontainers, « pip install » s'y fait sans sudo.
# Utilisé par l'image (Dockerfile). Demande root (ou sudo).
set -euo pipefail
SUDO=""
if [ "$(id -u)" -ne 0 ]; then SUDO="sudo"; fi
VENV=/opt/venv
PACKAGES="numpy scipy matplotlib pytest ruff setuptools PySide6-Essentials pyqtgraph"
if [ -x "$VENV/bin/python" ] && "$VENV/bin/python" -c "import numpy, scipy, matplotlib, pytest" 2>/dev/null; then
  echo "Python déjà installé ($VENV)"
  exit 0
fi
export DEBIAN_FRONTEND=noninteractive
$SUDO apt-get update -qq
$SUDO apt-get install -y -qq --no-install-recommends python3-venv python3-pip
$SUDO python3 -m venv "$VENV"
$SUDO "$VENV/bin/pip" install --no-cache-dir -q --upgrade pip
# shellcheck disable=SC2086
$SUDO "$VENV/bin/pip" install --no-cache-dir -q $PACKAGES
if id vscode > /dev/null 2>&1; then $SUDO chown -R vscode:vscode "$VENV"; fi
"$VENV/bin/python" -c "import sys, numpy, scipy, matplotlib, pytest; print('Python', sys.version.split()[0], \
'numpy', numpy.__version__, 'scipy', scipy.__version__, 'matplotlib', matplotlib.__version__)"
