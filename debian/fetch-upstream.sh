#!/bin/sh
# KubeOS network: fetch the pinned CoreDNS release at build time.
#
# WHY    CoreDNS ships as a GitHub release tarball, it is not packaged for Debian, and the
#        node has no network after installation. (The CNI plugins come from the
#        kubernetes-cni package - see debian/control.) Fetching it here keeps the
#        repository small; the download is verified against the checksum file upstream
#        publishes.
# SAFE   Writes only into the directory it is given, and only after a checksum matches.
set -eu

USR_BIN=${1:?usage: fetch-upstream.sh <usr-bin-dir>}

COREDNS_VERSION=${COREDNS_VERSION:-1.14.7}

log() { printf 'fetch-upstream: %s\n' "$*"; }
die() { printf 'fetch-upstream: ERROR: %s\n' "$*" >&2; exit 1; }

install -d "$USR_BIN"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

fetch() {
    _i=0
    while [ "$_i" -lt 4 ]; do
        _i=$((_i + 1))
        if curl -fsSL --retry 3 --retry-delay 5 --retry-all-errors -o "$2" "$1"; then
            return 0
        fi
        log "attempt $_i/4 failed: $1"
        [ "$_i" -lt 4 ] && sleep 5
    done
    return 1
}

# --- coredns: upstream publishes a .sha256 ---------------------------------
TARBALL="coredns_${COREDNS_VERSION}_linux_amd64.tgz"
BASE="https://github.com/coredns/coredns/releases/download/v${COREDNS_VERSION}"
log "fetching $BASE/$TARBALL"
fetch "$BASE/$TARBALL" "$WORK/$TARBALL" || die "could not download $TARBALL"
fetch "$BASE/$TARBALL.sha256" "$WORK/$TARBALL.sha256" || die "could not download the coredns checksum"
( cd "$WORK" && sha256sum -c "$TARBALL.sha256" ) || die "coredns checksum mismatch"
tar -xzf "$WORK/$TARBALL" -C "$WORK"
install -m 0755 "$WORK/coredns" "$USR_BIN/coredns"

# --- prove the version we think we shipped ---------------------------------
case "$("$USR_BIN/coredns" -version 2>&1 | head -n 1)" in
    *"$COREDNS_VERSION"*) log "coredns $COREDNS_VERSION ok" ;;
    *) die "coredns does not report $COREDNS_VERSION" ;;
esac
log "ok: coredns installed"
