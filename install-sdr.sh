#!/usr/bin/env bash
#
# sdr-vhf-installer — instala SDR++ e Gqrx no Debian/Ubuntu e deixa
# as frequências de VHF aeronáutica salvas como favoritas nos dois apps.
#
# Uso:  ./install-sdr.sh [opções]
#   -h, --help          mostra esta ajuda
#   --no-sdrpp          não instala o SDR++
#   --no-gqrx           não instala o Gqrx
#   --bookmarks-only    só grava os favoritos (não instala nada)
#   -y, --yes           não pergunta nada
#   --check             no fim, testa o dongle com rtl_test por 8 s
#
# Testado em Debian 13 (trixie) e Ubuntu 22.04/24.04, x86_64.
# Licença: MIT
#
set -euo pipefail

VERSION="1.1.0"
SDRPP_REPO="AlexandreRouma/SDRPlusPlus"

INSTALL_SDRPP=1
INSTALL_GQRX=1
BOOKMARKS_ONLY=0
ASSUME_YES=0
RUN_CHECK=0

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m  ok\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[!]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[x]\033[0m %s\n' "$*" >&2; exit 1; }

usage() {
    sed -n '6,12p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

while [ $# -gt 0 ]; do
    case "$1" in
        -h|--help)          usage; exit 0 ;;
        --no-sdrpp)         INSTALL_SDRPP=0 ;;
        --no-gqrx)          INSTALL_GQRX=0 ;;
        --bookmarks-only)   BOOKMARKS_ONLY=1 ;;
        -y|--yes)           ASSUME_YES=1 ;;
        --check)            RUN_CHECK=1 ;;
        *)                  die "opção desconhecida: $1 (use --help)" ;;
    esac
    shift
done

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DATA_DIR="$SCRIPT_DIR/data"
[ -d "$DATA_DIR" ] || die "pasta data/ não encontrada ao lado do script (clone o repositório inteiro)."

# ---------------------------------------------------------------- usuário alvo
# Grava as configs no home do usuário real, mesmo quando chamado com sudo.
if [ "$(id -u)" -eq 0 ]; then
    TARGET_USER="${SUDO_USER:-root}"
    TARGET_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
else
    TARGET_USER="$(id -un)"
    TARGET_HOME="$HOME"
fi
[ -n "$TARGET_HOME" ] && [ -d "$TARGET_HOME" ] || die "home de $TARGET_USER não encontrado."

SUDO=""
[ "$(id -u)" -ne 0 ] && SUDO="sudo"

# ------------------------------------------------------------------ distro
. /etc/os-release
DISTRO_ID="${ID:-}"
CODENAME="${VERSION_CODENAME:-}"
ARCH="$(uname -m)"
case "$ARCH" in
    x86_64)          DEB_ARCH="amd64" ;;
    aarch64|arm64)   DEB_ARCH="aarch64" ;;
    *)               die "arquitetura não suportada: $ARCH" ;;
esac

log "sistema: ${PRETTY_NAME:-desconhecido} (${ARCH})"
log "usuário alvo: ${TARGET_USER} (${TARGET_HOME})"

if [ "$BOOKMARKS_ONLY" -eq 0 ]; then
    command -v apt-get >/dev/null || die "este script é para Debian/Ubuntu (apt-get não encontrado)."
    if [ "$(id -u)" -ne 0 ]; then
        log "pedindo senha do sudo…"
        sudo -v || die "sem sudo não dá para instalar pacotes."
    fi
    log "atualizando lista de pacotes…"
    $SUDO apt-get update -qq
fi

# ------------------------------------------------------------ só favoritos
seed_bookmarks() {
    local stamp; stamp="$(date +%Y%m%d-%H%M%S)"

    # --- SDR++ -------------------------------------------------------
    local sdrpp_dir="$TARGET_HOME/.config/sdrpp"
    mkdir -p "$sdrpp_dir"
    local sdrpp_target="$sdrpp_dir/frequency_manager_config.json"
    if [ -f "$sdrpp_target" ]; then
        cp -f "$sdrpp_target" "$sdrpp_target.bak.$stamp"
        warn "SDR++: config existente salva em $(basename "$sdrpp_target").bak.$stamp"
    fi
    install -m 0644 "$DATA_DIR/sdrpp-frequency_manager_config.json" "$sdrpp_target"
    ok "SDR++: favoritos em $sdrpp_target"

    # --- Gqrx --------------------------------------------------------
    local gqrx_dir="$TARGET_HOME/.config/gqrx"
    mkdir -p "$gqrx_dir"
    local gqrx_target="$gqrx_dir/bookmarks.csv"
    if [ -f "$gqrx_target" ]; then
        cp -f "$gqrx_target" "$gqrx_target.bak.$stamp"
        warn "Gqrx: bookmarks antigos salvos em bookmarks.csv.bak.$stamp"
    fi
    install -m 0644 "$DATA_DIR/gqrx-bookmarks.csv" "$gqrx_target"
    ok "Gqrx: favoritos em $gqrx_target"

    if [ "$(id -u)" -eq 0 ] && [ "$TARGET_USER" != "root" ]; then
        chown -R "$TARGET_USER:" "$sdrpp_dir" "$gqrx_dir" 2>/dev/null || true
    fi
}

# ------------------------------------------------------------- instala SDR++
install_sdrpp() {
    case "${DISTRO_ID}:${CODENAME}" in
        debian:trixie|debian:bookworm|debian:bullseye|debian:sid|\
        ubuntu:focal|ubuntu:jammy|ubuntu:noble|ubuntu:resolute) ;;
        *)
            warn "SDR++: sem pacote oficial para ${DISTRO_ID} ${CODENAME}. Pulando."
            warn "  baixe manualmente em https://github.com/${SDRPP_REPO}/releases"
            return 0
            ;;
    esac

    local asset="sdrpp_${DISTRO_ID}_${CODENAME}_${DEB_ARCH}.deb"
    local api="https://api.github.com/repos/${SDRPP_REPO}/releases/latest"
    local url
    url="$(curl -fsSL "$api" \
        | grep -o "\"browser_download_url\": *\"[^\"]*${asset}\"" \
        | head -1 | sed 's/.*"\(https[^"]*\)".*/\1/')" || true
    [ -n "$url" ] || die "não achei $asset no release nightly do SDR++ (internet/rede?)."

    local tmp; tmp="$(mktemp -d)"
    # shellcheck disable=SC2064
    trap "rm -rf '$tmp'" RETURN
    log "baixando SDR++ ($asset)…"
    curl -fL --retry 3 --connect-timeout 15 -o "$tmp/$asset" "$url" \
        || die "falha no download do SDR++. Verifique a conexão."

    log "instalando SDR++ e dependências (≈5 MB de download)…"
    # apt-get install em .deb local resolve as dependências sozinho.
    $SUDO apt-get install -y "$tmp/$asset"
    ok "SDR++ instalado: $(command -v sdrpp || echo /usr/bin/sdrpp)"
}

# -------------------------------------------------------------- instala Gqrx
install_gqrx() {
    command -v gqrx >/dev/null && { ok "Gqrx já instalado."; return 0; }
    log "instalando Gqrx (GNU Radio, ~36 pacotes — sem recommends)…"
    # --no-install-recommends evita puxar soapysdr-all, xtrx-dkms, uhd e
    # firmwares de hardware que você não usa (208 pacotes -> 36).
    $SUDO apt-get install -y --no-install-recommends gqrx-sdr
    ok "Gqrx instalado: $(command -v gqrx)"
}

# ------------------------------------------------------------------ execução
if [ "$BOOKMARKS_ONLY" -eq 0 ]; then
    log "instalando utilitários base (rtl-sdr, curl, ca-certificates)…"
    $SUDO apt-get install -y --no-install-recommends rtl-sdr curl ca-certificates libusb-1.0-0

    if pgrep -x sdrpp >/dev/null 2>&1 || pgrep -x gqrx >/dev/null 2>&1; then
        die "feche o SDR++ e o Gqrx antes de rodar o script (eles regravam a config ao sair)."
    fi

    [ "$INSTALL_SDRPP" -eq 1 ] && install_sdrpp
    [ "$INSTALL_GQRX"  -eq 1 ] && install_gqrx
else
    if [ "$ASSUME_YES" -eq 0 ]; then
        warn "--bookmarks-only vai sobrescrever os favoritos atuais (backup automático)."
    fi
fi

log "gravando favoritos…"
seed_bookmarks

# plugdev: regra udev do rtl-sdr libera o dongle para esse grupo
if ! id -nG "$TARGET_USER" | tr ' ' '\n' | grep -qx plugdev; then
    if [ "$BOOKMARKS_ONLY" -eq 0 ]; then
        $SUDO usermod -aG plugdev "$TARGET_USER" && \
            warn "usuário adicionado ao grupo plugdev — faça logout/login para valer."
    fi
fi

if [ "$RUN_CHECK" -eq 1 ]; then
    if command -v rtl_test >/dev/null; then
        log "testando o dongle por 8 s…"
        timeout 8 rtl_test -s 2048000 2>&1 | tail -5 || \
            warn "rtl_test não abriu o dispositivo (dongle conectado? grupo plugdev?)."
    fi
fi

cat <<EOF

Pronto. Favoritos gravados (7 frequências, AM 10 kHz):
  TORRE 118.400   GND 121.600   PRAIA 123.625   RIO 1 133.300
  RIO 2 126.200   RIO 3 126.200   CENTRO 133.500

SDR++   -> abra, escolha "RTL-SDR Source" no menu Source e clique Start.
           Os favoritos aparecem no menu Frequency Manager (lista "SBJR").
Gqrx    -> abra, selecione o dispositivo RTL-SDR e Start DSP.
           Favoritos no painel Bookmarks, tag "SBJR".

Se o dongle não abrir: verifique se você está no grupo plugdev (comando: id -Gn)
e reconecte o USB.
EOF
