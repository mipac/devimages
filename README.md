# devimages

Images de développement et de CI communes aux projets : une par architecture, bibliothèques CPU + CUDA.

| Image | Contenu |
|---|---|
| `ghcr.io/mipac/devimages:amd64-ubuntu24.04-mkl2026.2-cuda12.9` | Ubuntu 24.04, oneMKL 2026.2, CUDA 12.9 |
| `ghcr.io/mipac/devimages:arm64-ubuntu24.04-armpl26.07.0-cuda12.9` | Ubuntu 24.04, ARM PL 26.07.0, CUDA 12.9 (sbsa : Grace, DGX Spark) |

Étiquette : `<arch>-ubuntu<v>-<mkl|armpl><v>-cuda<v>`, toutes les versions dedans : une étiquette ne change jamais
de contenu (hors outils de développement et paquets Python, aux versions libres). Paquet privé : `docker login ghcr.io` (jeton `read:packages`) pour tirer.

## Scripts

| Script | Rôle |
|---|---|
| `./image.sh build <arch> [--push]` | Construit l'image d'une architecture (`tag` : affiche son étiquette). |
| `./run.sh <arch> [commande...]` | Lance l'image sur le poste : shell (ou la commande), dossier courant sur `/src`, affichage, son, micro, SSH. |
| `.devcontainer/<arch>/` | La même chose en devcontainer (VS Code : « Reopen in Container », choisir l'architecture). |
| `./attach.sh [port]` | Sur le Mac : fenêtres et son d'un container lancé (devcontainer ; `run.sh` l'appelle lui-même). |
| `bin/devimages-session` | Dans l'image : démarre Xpra et sshd (appelé par `run.sh` et par le devcontainer). |
| `versions.sh` | Versions épinglées, lues par les autres scripts. |
| `install/*.sh` | Une couche de l'image chacun, exécutés par le `Dockerfile` (pas à lancer à la main). |

## Contenu

- Base `ubuntu` nue : build-essential, cmake, python3, git, curl, sudo, nodejs (actions de la CI Forgejo) ;
  utilisateur `vscode` (uid 1000, sudo sans mot de passe).
- `install/mkl.sh` (amd64) : `intel-oneapi-mkl-core-devel-<v>`, sans bibliothèques statiques.
- `install/armpl.sh` (arm64) : `arm-performance-libraries`, variantes séquentielles `ilp64` et `lp64`
  seulement (ni OpenMP, ni statiques, ni exemples).
- `install/cuda.sh` : dépôt apt de NVIDIA (`x86_64` / `sbsa`), paquets séparés : nvcc, cudart, cuBLAS, cuFFT,
  cuSOLVER (+ cuSPARSE, nvJitLink requis par cuSOLVER). Sans pilote (le NVIDIA Container Toolkit apporte celui de
  l'hôte), sans bibliothèques statiques sauf `cudart` / `cudadevrt`. `/usr/local/cuda/bin` dans le `PATH`.
- `install/dev_tools.sh` : GoogleTest, fmt, gcovr, clang-format, gh, client et serveur OpenSSH (sshd non lancé,
  sans clés d'hôte dans l'image : `sudo ssh-keygen -A && sudo mkdir -p /run/sshd && sudo /usr/sbin/sshd`).
- `install/gui.sh` (sert seulement avec `run.sh`, ne lance rien en CI) : Xpra (dépôt
  xpra.org), Xvfb, Mesa (llvmpipe) et libglvnd, PulseAudio (client, serveur, ALSA redirigé vers Pulse),
  bibliothèques d'exécution Qt et Electron. Voir « Affichage et son ».
- `install/python.sh` : `python3-venv`, `python3-pip`, et un venv `/opt/venv` en tête du `PATH` (`python3`, `pip`
  sont ceux du venv) avec numpy, scipy, matplotlib, pytest, ruff, setuptools. Versions libres : les dernières de
  PyPI à la construction. Le venv appartient à `vscode` : `pip install` sans sudo dans les devcontainers. Un projet
  s'y installe sans réseau si ses dépendances sont déjà là : `pip install --no-build-isolation -e .`.

Liaison dynamique uniquement (MKL : `MKL_LINK dynamic` ; CUDA : `CUDA::cublas`, pas `cublas_static`).

**Sans GPU** (CI, Mac) : les exécutables liés à `libcuda` (API driver) ne se chargent pas sans pilote. Le pilote
factice de CUDA est prêt hors du chemin par défaut :

```sh
LD_LIBRARY_PATH=/usr/local/cuda/lib64/stubs ctest ...   # toutes les fonctions driver : « pas de pilote »
```

Ne jamais le mettre dans le chemin par défaut : sur une machine avec GPU, il masquerait le vrai pilote.

## Construire et publier

```sh
./image.sh tag amd64                 # étiquette
./image.sh build arm64               # build local (chargée dans docker)
gh auth token | docker login ghcr.io -u mipac --password-stdin   # jeton avec write:packages
./image.sh build arm64 --push
./image.sh build amd64 --push        # sur Mac : sous Rosetta, ~10 min
```

Sur GitHub (runners natifs amd64 et arm64, pas d'émulation) : workflow `image` (`.github/workflows/image.yml`),
lancé par un push sur `main` qui touche l'image, ou à la main (Actions > image > Run workflow). Il publie avec le
jeton du workflow : le paquet `devimages` doit donner l'accès en écriture au dépôt `devimages` (Package settings >
Manage Actions access, rôle Write). Ensuite, retirer l'image sur la machine des runners Forgejo (`docker pull`).

## Affichage et son

`run.sh` lance l'image avec le dossier courant monté sur `/src` ; les fenêtres et le son des applis lancées
dedans (Python, Qt, Electron, ImGui...) arrivent sur le poste :

```sh
cd ~/devprojects/CODA && ~/devprojects/devimages/run.sh arm64          # shell dans le container
~/devprojects/devimages/run.sh arm64 python3 mon_script.py              # ou une commande directement
```

- **Mac (Colima)** : le container démarre un serveur Xpra (écran virtuel `:100`). Le rendu OpenGL se fait dans le
  container, en logiciel (Mesa llvmpipe, OpenGL 4.5) : aucune commande OpenGL ne traverse vers macOS (le GLX
  indirect de XQuartz ne marche plus). Le client Xpra du Mac (`brew install --cask xpra`) affiche chaque fenêtre
  comme une fenêtre macOS ; sans lui, `run.sh` ouvre le client HTML5 dans le navigateur. Le son passe par Xpra
  (latence de quelques centaines de ms, compressé : pour écouter, pas pour mesurer). Port publié sur `127.0.0.1`
  seulement (`XPRA_PORT`, 14500 par défaut).
- **Micro (Mac)** : coupé par défaut ; à allumer ou éteindre quand on veut dans le menu Xpra de la barre des menus
  (`XPRA_MIC=on` : allumé dès le lancement). Xpra n'a pas de micro à la demande : allumé, le Mac capture en continu.
  Dans le container, c'est la source PulseAudio par défaut (`Xpra-Mic-Source`), lue aussi en ALSA (`arecord`,
  PortAudio, sounddevice) ; micro coupé, on lit du silence. Le micro arrive ~5 s après l'allumage.
- **SSH (Mac)** : sshd dans le container, publié sur `127.0.0.1:2223` (`SSH_PORT` ; `off` pour s'en passer),
  utilisateur `vscode`, clés seulement (`~/.ssh/authorized_keys` de l'hôte). `~/.ssh` de l'hôte est monté en lecture
  seule (clés et config pour git/ssh depuis le container). Clé d'hôte de sshd gardée dans
  `~/.config/devimages/ssh` : même identité d'un lancement à l'autre (arm64 et amd64). Les sessions ont `PATH` (CUDA),
  `DISPLAY` et le son ; elles s'arrêtent avec `run.sh` (pour un container qui reste : `run.sh arm64 sleep infinity`).
  `ssh -p 2223 vscode@127.0.0.1` ; depuis le tailnet : `tailscale serve --bg --tcp 2223 tcp://127.0.0.1:2223` (une
  fois), puis `ssh -p 2223 vscode@<machine>`. Le port 2222 est celui de Forgejo.
- **Linux** : pas de Xpra. Socket X11 de l'hôte (`DISPLAY`, XWayland compris), GPU passé s'il y en a un (NVIDIA :
  `--gpus all` avec `NVIDIA_DRIVER_CAPABILITIES=compute,utility,graphics`, sans quoi pas d'OpenGL ; Intel/AMD :
  `/dev/dri`), son par le socket PulseAudio de l'hôte (fourni aussi par PipeWire).

Vérifier : `glxinfo -B` (renderer `llvmpipe` sur Mac, le GPU sur Linux), `glxgears`, `paplay` d'un fichier .wav,
`arecord -d 5 /tmp/m.wav && aplay /tmp/m.wav` (micro).

Electron dans le container : `--no-sandbox` (pas de namespaces utilisateur dans Docker), et `--disable-gpu` sur Mac.

## Devcontainers

`.devcontainer/arm64/` et `.devcontainer/amd64/` : l'image avec affichage, son, micro et SSH, comme `run.sh`. Le
container démarre Xpra et sshd (`postStartCommand` : `devimages-session --daemon`) ; sur le Mac, une fois le
container ouvert, `./attach.sh 14500` (arm64) ou `./attach.sh 14501` (amd64) affiche les fenêtres et le son, et ferme
le client quand VS Code arrête le container. SSH : `ssh -p 2223` (arm64) ou `2224` (amd64) `vscode@127.0.0.1`. Pour un
autre projet : reprendre les réglages de `.devcontainer/<arch>/devcontainer.json` dans les siens, avec ses propres
ports (un écart de 10 par projet, pour que plusieurs devcontainers tournent ensemble ; 2222 est pris par Forgejo) :

| Projet | Xpra arm64 / amd64 | SSH arm64 / amd64 |
|---|---|---|
| devimages | 14500 / 14501 | 2223 / 2224 |
| axplorer | 14510 / 14511 | 2233 / 2234 |
| suivant | 14520 / 14521 | 2243 / 2244 |

Depuis le tailnet : `tailscale serve --bg --tcp <port SSH> tcp://127.0.0.1:<port SSH>`, une fois par port.

## Changer une version

1. Modifier `versions.sh` (MKL, ARM PL, CUDA, Ubuntu).
2. `./image.sh build <arch> --push` pour les deux architectures : nouvelle étiquette, l'ancienne reste.
3. Reporter l'étiquette dans `.devcontainer/<arch>/devcontainer.json` et dans les projets (devcontainers, CI).

## Limites connues

- amd64 émulé sur Mac (Rosetta) : GCC plante en LTO avec éditions de liens parallèles (`lto1: internal compiler
  error` dans `return_token`, jobserver) ; désactiver LTO sur ces builds. Pas de problème en x86-64 natif.
