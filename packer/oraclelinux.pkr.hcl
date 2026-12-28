# Установка всегда идёт в UEFI. Загрузку готового образа в BIOS добавляет kickstart, см. examples/cloud-ks.cfg

source "qemu" "oraclelinux" {
  qemu_binary      = "/usr/libexec/qemu-kvm" # в контейнере его нет в $PATH
  iso_url          = var.iso                 # Packer проверяет сумму, в ВМ ISO попадает через qemuargs
  iso_checksum     = var.iso_checksum
  output_directory = var.output_directory
  vm_name          = "oraclelinux.qcow2"
  format           = "qcow2"
  disk_size        = var.disk_size
  disk_compression = true
  accelerator      = "kvm"
  machine_type     = "q35"
  cpus             = var.cpus
  memory           = var.memory
  net_device       = "virtio-net"
  communicator     = "none" # всё делает kickstart, в конце ВМ выключается сама
  shutdown_timeout = "40m"
  headless         = true
  vnc_bind_address = "127.0.0.1"
  vnc_port_min     = 59592
  vnc_port_max     = 59692

  # По HTTP доступен только ks.cfg и только с этой машины: в нём могут быть пароли.
  # ВМ обращается к 127.0.0.1 через сеть QEMU
  http_bind_address = "127.0.0.1"
  http_content      = { "/ks.cfg" = file(var.kickstart) }

  # qemuargs заменяют диски Packer, поэтому перечислены все
  qemuargs = [
    ["-cpu", "host"], # Oracle Linux 10 требует x86-64-v3
    ["-drive", "if=pflash,format=raw,readonly=on,file=/usr/share/edk2/ovmf/OVMF_CODE.fd"],
    ["-device", "virtio-scsi-pci,id=scsi0"],
    ["-drive", "if=none,id=disk0,file=${var.output_directory}/oraclelinux.qcow2,format=qcow2,cache=unsafe,discard=unmap,detect-zeroes=unmap"],
    ["-device", "scsi-hd,drive=disk0,bus=scsi0.0"],
    ["-drive", "if=none,id=cd0,media=cdrom,readonly=on,file=${var.iso}"],
    ["-device", "scsi-cd,drive=cd0,bus=scsi0.0"],
    ["-boot", "once=d"],
    ["-no-reboot"], # reboot в ks.cfg тоже завершает сборку
    ["-serial", "file:${var.install_log}"],
  ]

  # Меню ISO: пункт «Install», правка строки ядра, запуск.
  # inst.nosave: ks.cfg и журналы установщика не остаются в образе.
  # Последняя консоль основная: в неё установщик пишет ход установки, а entrypoint.sh его читает
  boot_wait = "5s"
  boot_command = [
    "<up>e<down><down><end>",
    " inst.ks=http://{{ .HTTPIP }}:{{ .HTTPPort }}/ks.cfg inst.cmdline inst.nosave=all console=tty0 console=ttyS0,115200n8",
    "<leftCtrlOn>x<leftCtrlOff>",
  ]
}

build {
  sources = ["source.qemu.oraclelinux"]
}
