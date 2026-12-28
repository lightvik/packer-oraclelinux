#!/bin/bash
# Проверка готового образа: временные ВМ в BIOS, UEFI и с Secure Boot. Сам образ не меняется.
# Запускается только по команде check. Задание ВМ получает через cloud-init, ответ пишет в последовательную консоль.
set -euo pipefail

IMAGE=$(realpath "${1:-output/oraclelinux.qcow2}")
[[ -f "$IMAGE" ]] || { echo "[packer-oraclelinux] ERROR: образ не найден: ${1:-output/oraclelinux.qcow2}" >&2; exit 1; }
OVMF=/usr/share/edk2/ovmf
TIMEOUT=90

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
cd "$WORK"

echo "instance-id: check" > meta-data
cat > user-data <<'EOF'
#cloud-config
runcmd:
  - |
    boot=bios
    [ -d /sys/firmware/efi ] && boot=uefi
    [ "$(od -An -tu1 /sys/firmware/efi/efivars/SecureBoot-* 2>/dev/null | awk '{print $NF}')" = 1 ] && boot=secboot
    # Корень вырос, если его раздел доходит до конца диска, а файловая система занимает весь раздел
    part=$(findmnt -no SOURCE /)
    size=$(lsblk -bdno SIZE "$part")
    end=$(( $(lsblk -dno START "$part") * 512 + size ))
    disk=$(lsblk -bdno SIZE "/dev/$(lsblk -dno PKNAME "$part")")
    root=no
    [ $((disk - end)) -lt 67108864 ] && [ $(($(df -B1 --output=size / | tail -1) * 100 / size)) -ge 90 ] && root=yes
    echo "CHECK boot=$boot root_grown=$root failed_units=$(systemctl --failed --no-legend | wc -l)" > /dev/ttyS0
  - poweroff
EOF
xorriso -report_about SORRY -as mkisofs -quiet -V cidata -J -r -o seed.iso user-data meta-data 2>/dev/null

check() {
  local mode=$1 machine=q35 firmware=() result
  qemu-img create -q -f qcow2 -F qcow2 -b "$IMAGE" "$mode.qcow2"
  qemu-img resize -q "$mode.qcow2" +5G
  case $mode in
  uefi)
    cp "$OVMF/OVMF_VARS.fd" "$mode.vars"
    firmware=(-drive "if=pflash,format=raw,readonly=on,file=$OVMF/OVMF_CODE.fd" -drive "if=pflash,format=raw,file=$mode.vars")
    ;;
  secboot)
    cp "$OVMF/OVMF_VARS.secboot.fd" "$mode.vars" # с ключами Microsoft, ими подписан shim
    machine=q35,smm=on
    firmware=(-global "driver=cfi.pflash01,property=secure,value=on"
      -drive "if=pflash,format=raw,readonly=on,file=$OVMF/OVMF_CODE.secboot.fd" -drive "if=pflash,format=raw,file=$mode.vars")
    ;;
  esac

  timeout "$TIMEOUT" /usr/libexec/qemu-kvm -machine "$machine,accel=kvm" -cpu host -smp 2 -m 2048 -display none -monitor none \
    "${firmware[@]}" -device virtio-scsi-pci,id=scsi0 \
    -drive "if=none,id=disk0,file=$mode.qcow2,format=qcow2,cache=unsafe" -device scsi-hd,drive=disk0,bus=scsi0.0,bootindex=0 \
    -drive if=none,id=cd0,media=cdrom,readonly=on,file=seed.iso -device scsi-cd,drive=cd0,bus=scsi0.0 \
    -netdev user,id=net0 -device virtio-net-pci,netdev=net0 -serial "file:$mode.log" > "$mode.qemu" 2>&1 || true

  sed -i -e 's/\x1b\[[0-9;?]*[a-zA-Z@]//g' -e 's/\r//g' "$mode.log"
  result=$(grep -aoP 'CHECK \Kboot=.*' "$mode.log" || true)
  if [[ "$result" == "boot=$mode root_grown=yes failed_units=0" ]]; then
    echo "ok    $mode: $result"
  else
    touch failed
    echo "FAIL  $mode: ${result:-ВМ не ответила за $TIMEOUT секунд, последние строки её консоли:}"
    [[ -n "$result" ]] || cat "$mode.qemu" "$mode.log" | awk 'NF {print "      | " $0}' | tail -10
  fi
}

echo "[packer-oraclelinux] Проверка $(basename "$IMAGE")"
for mode in bios uefi secboot; do check "$mode" > "$mode.txt" 2>&1 & done
wait
cat bios.txt uefi.txt secboot.txt
[[ ! -e failed ]]
