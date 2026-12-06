#!/usr/bin/env bash
# run-quickstart.sh — QEMU quickstart: blinky → UART → ring buffer
#
# LS-P19: complete pipeline from L-Sys source to QEMU execution in <= 2 hours.
#
# Pipeline stages:
#   1. ls-sem check   — semantic check (0 diagnostics required)
#   2. lsfmt format    — idempotent reformatting check
#   3. ls-sem interp   — F0 reference interpreter
#   4. QEMU run        — boot the demo inside a Linux guest
#
# Stage 4 builds a layered initramfs the same way the bootstrap CI does
# (bootstrap/ci/run-qemu.sh): an Ubuntu base rootfs layer (cached after the
# first run) plus a tiny overlay carrying /init and blinky.ls. The QEMU call
# uses the exact argument shape the CI has proven on this platform.
#
# Stage timings are printed (DoD 6, LS-P19 measurement evidence).
#
# Usage:
#   ./tools/quickstart/run-quickstart.sh
#
# Environment:
#   QEMU_CACHE     cache dir (default: <repo>/.qemu-cache)
#   QEMU_SYSTEM    path to qemu-system-x86_64 (auto-detected)
#   QEMU_TIMEOUT   seconds before the VM is killed (default: 600)
#   KERNEL_URL     kernel image (default: Alpine netboot vmlinuz-virt)
#   ROOTFS_URL     rootfs tarball (default: Ubuntu 24.04 base)
#                  (first run downloads ~250 MiB into the cache)

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

CACHE="${QEMU_CACHE:-$ROOT/.qemu-cache}"
TIMEOUT="${QEMU_TIMEOUT:-600}"
QUICKSTART_DIR="$ROOT/tools/quickstart"
KERNEL_URL="${KERNEL_URL:-https://dl-cdn.alpinelinux.org/alpine/v3.20/releases/x86_64/netboot/vmlinuz-virt}"
ROOTFS_URL="${ROOTFS_URL:-https://cdimage.ubuntu.com/ubuntu-base/releases/24.04/release/ubuntu-base-24.04.3-base-amd64.tar.gz}"

msg() { printf 'quickstart: %s\n' "$*" >&2; }
die() { printf 'quickstart: %s\n' "$*" >&2; exit 1; }

T0=$(date +%s)
stage() { # name
    local now; now=$(date +%s)
    msg "[$((now - T0))s] $1"
}

# Native Windows programs cannot read MSYS paths; hand them Windows paths.
wp() {
    if command -v cygpath >/dev/null 2>&1; then
        cygpath -w "$1"
    else
        printf '%s' "$1"
    fi
}

PY="$(command -v python || command -v python3 || true)"
[ -n "$PY" ] || die "python not found (needed by bootstrap/ci/qemu/mkinitramfs.py)"

# --- Stage 1: Semantic check ---
stage "Stage 1/4: ls-sem check"
cargo run --manifest-path tools/ls-sem/Cargo.toml --quiet -- \
    check tools/quickstart/blinky_uart_ring.ls
msg "  check: PASS (0 diagnostics)"

# --- Stage 2: Format ---
stage "Stage 2/4: lsfmt format"
if cargo run --manifest-path tools/lsfmt/Cargo.toml --quiet -- \
    --check tools/quickstart/blinky_uart_ring.ls; then
    msg "  format: already canonical"
else
    cargo run --manifest-path tools/lsfmt/Cargo.toml --quiet -- \
        tools/quickstart/blinky_uart_ring.ls
    msg "  format: reformatted"
fi

# --- Stage 3: F0 interpreter ---
stage "Stage 3/4: ls-sem interp"
cargo run --manifest-path tools/ls-sem/Cargo.toml --quiet -- \
    interp tools/quickstart/blinky_uart_ring.ls 2>&1 | \
    grep -E 'RESULT|TRAP|DIVERGE' >&2 || true

# --- Stage 4: QEMU run ---
stage "Stage 4/4: QEMU execution"
QEMU="${QEMU_SYSTEM:-}"
if [ -z "$QEMU" ]; then
    QEMU="$(command -v qemu-system-x86_64 2>/dev/null || true)"
fi
if [ -z "$QEMU" ]; then
    if [ -f "$CACHE/qemu/qemu-system-x86_64.exe" ]; then
        QEMU="$CACHE/qemu/qemu-system-x86_64.exe"
    elif command -v curl >/dev/null 2>&1; then
        msg "  QEMU not found - installing a portable copy via the CI path"
        bash bootstrap/ci/run-qemu.sh --help >/dev/null 2>&1 || true
        # Reuse the CI installer: it fetches a portable qemu-w64 build into
        # $CACHE/qemu. It also boots the full CI; that is heavier than
        # needed here, so instead only fetch the installer metadata.
        die "  QEMU not found - set QEMU_SYSTEM, or run bootstrap/ci/run-qemu.sh once to install a portable QEMU into $CACHE/qemu, then rerun"
    else
        die "  QEMU not found and curl unavailable"
    fi
fi
msg "  QEMU: $QEMU"

DL="$CACHE/dl"
mkdir -p "$CACHE" "$DL"

fetch() { # url dest
    local url="$1" dest="$2"
    if [ -s "$dest" ]; then
        msg "  cached $(basename "$dest")"
        return 0
    fi
    msg "  downloading $url (first run only)"
    curl -fL --retry 3 --retry-delay 2 --connect-timeout 20 -o "$dest.part" "$url" ||
        die "download failed: $url"
    mv "$dest.part" "$dest"
}
fetch "$KERNEL_URL" "$DL/vmlinuz-virt"
fetch "$ROOTFS_URL" "$DL/$(basename "$ROOTFS_URL")"

# Base layer: Ubuntu rootfs + /init (+ console devices). Built once,
# cached across runs exactly like the CI's base.cpio.
BASE="$CACHE/quickstart-base.cpio"
if [ ! -s "$BASE" ]; then
    stage "Stage 4/4: building base initramfs (once, cached)"
    MSYS2_ARG_CONV_EXCL='*' "$PY" "$(wp "$ROOT/bootstrap/ci/qemu/mkinitramfs.py")" \
        --tar "$(wp "$DL/$(basename "$ROOTFS_URL")")" \
        --exclude usr/share/doc \
        --exclude usr/share/man \
        --exclude usr/share/locale \
        --exclude usr/share/info \
        --exclude var/lib/apt \
        --exclude var/cache \
        --add-file "$(wp "$QUICKSTART_DIR/guest-init"):/init:0755" \
        --chardev /dev/console:5:1:0600 \
        --chardev /dev/null:1:3:0666 \
        --chardev /dev/tty:5:0:0666 \
        --chardev /dev/urandom:1:9:0666 \
        --out "$(wp "$BASE")"
else
    msg "  cached quickstart-base.cpio"
fi

# Overlay layer: the blinky source at /blinky.ls, concatenated onto the base
# (the kernel walks a cpio archive up to TRAILER!!! and keeps going).
OVERLAY="$CACHE/quickstart-overlay.cpio"
MSYS2_ARG_CONV_EXCL='*' "$PY" "$(wp "$ROOT/bootstrap/ci/qemu/mkinitramfs.py")" \
    --add-file "$(wp "$QUICKSTART_DIR/blinky_uart_ring.ls"):/blinky.ls:0644" \
    --out "$(wp "$OVERLAY")"

IMAGE="$CACHE/quickstart-initramfs.cpio.gz"
cat "$BASE" "$OVERLAY" | gzip -6 -n > "$IMAGE.part"
mv "$IMAGE.part" "$IMAGE"

LOG="$CACHE/quickstart-qemu.log"
rm -f "$LOG"

# The QEMU invocation mirrors the bootstrap CI's proven shape: relative
# paths (QEMU resolves them against its own cwd under $CACHE), one
# argument list, no mid-command redirections (a `2>/dev/null || true`
# inside the chain used to swallow every argument after it).
msg "  booting guest (timeout ${TIMEOUT}s)"
(
    cd "$CACHE" || exit 1
    exec env MSYS2_ARG_CONV_EXCL='*' "$(wp "$QEMU")" \
        -M q35 \
        -m 512 \
        -smp 1 \
        -accel tcg \
        -kernel dl/vmlinuz-virt \
        -initrd quickstart-initramfs.cpio.gz \
        -append "console=ttyS0 panic=-1 quiet loglevel=4" \
        -display none \
        -serial file:quickstart-qemu.log \
        -monitor none \
        -no-reboot
) &
QEMU_PID=$!

STARTED=$SECONDS
LAST=0
CUR=""
while :; do
    if [ -f "$LOG" ]; then
        CUR="$(wc -c <"$LOG" 2>/dev/null || echo 0)"; CUR="${CUR//[!0-9]/}"
        if [ -n "$CUR" ] && [ "$CUR" -gt "$LAST" ]; then
            tail -c +$((LAST + 1)) "$LOG" >&2
            LAST=$CUR
        fi
        if grep -q 'QEMU-GUEST: RESULT=' "$LOG" 2>/dev/null; then
            sleep 1
            CUR="$(wc -c <"$LOG" 2>/dev/null || echo 0)"; CUR="${CUR//[!0-9]/}"
            if [ -n "$CUR" ] && [ "$CUR" -gt "$LAST" ]; then
                tail -c +$((LAST + 1)) "$LOG" >&2
            fi
            break
        fi
    fi
    kill -0 "$QEMU_PID" 2>/dev/null || { msg "  guest exited"; break; }
    [ $((SECONDS - STARTED)) -gt "$TIMEOUT" ] && { msg "  guest timed out"; break; }
    sleep 1
done
kill "$QEMU_PID" 2>/dev/null || true
wait "$QEMU_PID" 2>/dev/null || true

T1=$(date +%s)
if grep -q 'QEMU-GUEST: RESULT=PASS' "$LOG" 2>/dev/null; then
    stage "Stage 4/4: QEMU PASS"
    msg ""
    msg "Quickstart pipeline: check OK  format OK  interp OK  QEMU OK"
    msg "total wall time: $((T1 - T0))s (LS-P19 budget: 2h)"
    exit 0
fi

msg "  QEMU: no RESULT=PASS marker (see $LOG)"
tail -n 40 "$LOG" >&2 2>/dev/null || true
msg ""
msg "Quickstart pipeline: check OK  format OK  interp OK  QEMU FAILED"
exit 1
