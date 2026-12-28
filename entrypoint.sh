#!/bin/bash
set -euo pipefail

TEMPLATES="${TEMPLATES:-/opt/packer-oraclelinux}"

log()  { echo "[packer-oraclelinux] $*"; }
die()  { echo "[packer-oraclelinux] ERROR: $*" >&2; exit 1; }
step() { echo; echo "==> $*"; }

usage() {
  cat >&2 <<'EOF'
Без аргументов: ставит Oracle Linux по ks.cfg из рабочего каталога, результат в output/oraclelinux.qcow2.
Один образ подходит для BIOS и UEFI, если это предусмотрено в ks.cfg.

  check [образ]   по желанию: проверить готовый образ в BIOS, UEFI и с Secure Boot

Переменные окружения:
  ISO          установочный ISO (по умолчанию самый новый OracleLinux-*-x86_64-dvd.iso)
  ISO_SHA256   контрольная сумма ISO
  DISK_SIZE    размер диска, по умолчанию 31G
EOF
  exit 1
}

find_iso() {
  local found
  found=$(find . -maxdepth 1 -name 'OracleLinux-*-x86_64-dvd.iso' -printf '%f\n' | sort -V | tail -1)
  [[ -n "$found" ]] || die "ISO не найден: положите OracleLinux-*-x86_64-dvd.iso в рабочий каталог или задайте ISO"
  echo "$found"
}

# Журнал консоли без управляющих последовательностей и строки состояния установщика
console() {
  sed -e 's/\x1b\[[0-9;?]*[a-zA-Z@]//g' -e 's/\r//g' "$INSTALL_LOG" 2>/dev/null | grep -a '[^[:space:]]' | grep -av '^\[anaconda\]' || true
}

console_has() { grep -qE "$1" <<< "$(console)"; }

fail() {
  console | tail -40 >&2
  echo >&2
  die "$*, полный журнал в output/install.log"
}

# Каталог output принадлежит тому, кто запустил сборку, а не root
cleanup() {
  rm -rf "$BUILD_DIR"
  chown -R --reference="$WORK" "$OUTPUT"
}

# ── параметры ─────────────────────────────────────────────────────────────────

if [[ "${1:-}" == check && $# -le 2 ]]; then
  exec /check.sh "${2:-output/oraclelinux.qcow2}"
fi
[[ $# -eq 0 ]] || usage
[[ -f ks.cfg ]] || die "ks.cfg не найден, примеры в examples/"

ISO="${ISO:-$(find_iso)}"
[[ -f "$ISO" ]] || die "ISO не найден: $ISO"
CHECKSUM=none
if [[ -n "${ISO_SHA256:-}" ]]; then
  CHECKSUM="sha256:$ISO_SHA256"
else
  log "ВНИМАНИЕ: ISO_SHA256 не задан, целостность ISO не проверяется"
fi

WORK="$PWD"
OUTPUT="$WORK/output"
BUILD_DIR="$OUTPUT/.build"
INSTALL_LOG="$OUTPUT/install.log"

# ── установка ─────────────────────────────────────────────────────────────────

step "Установка из $(basename "$ISO"), ход установки в output/install.log"
mkdir -p "$OUTPUT"
rm -rf "$BUILD_DIR" "$INSTALL_LOG"
trap cleanup EXIT
trap 'exit 130' INT TERM

packer build -color=false \
  -var "iso=$(realpath "$ISO")" -var "iso_checksum=$CHECKSUM" \
  -var "kickstart=$WORK/ks.cfg" -var "disk_size=${DISK_SIZE:-31G}" \
  -var "output_directory=$BUILD_DIR" -var "install_log=$INSTALL_LOG" \
  "$TEMPLATES" &
packer=$!

# После ошибки установщик не выключает ВМ. Не ждём её: вместе с контейнером завершится и она
while kill -0 "$packer" 2>/dev/null; do
  if console_has 'The installer will now terminate|Press ENTER to exit|Pane is dead \(status [1-9]'; then
    fail "Установка остановилась с ошибкой"
  fi
  sleep 2
done
wait "$packer" || die "Packer завершился с ошибкой"
console_has '^Installation complete' || fail "ВМ выключилась до конца установки"

mv -f "$BUILD_DIR/oraclelinux.qcow2" "$OUTPUT/oraclelinux.qcow2"
step "Готово: output/oraclelinux.qcow2"
