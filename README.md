<div align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="logo-dark.svg">
    <img src="logo-light.svg" alt="logo" width="660">
  </picture>
</div>

## Описание

Ставит Oracle Linux с DVD ISO по вашему `ks.cfg` и сохраняет готовый образ в `output/oraclelinux.qcow2`. Внутри Packer и QEMU/KVM.

- Один образ для BIOS, UEFI и Secure Boot, если это предусмотрено в `ks.cfg` (см. `examples/cloud-ks.cfg`).
- При ошибке установки сборка сразу останавливается и показывает причину.

Протестировано с Oracle Linux **10.3**.

## Требования

- Linux-хост с KVM (`/dev/kvm`), процессор уровня x86-64-v3
- Docker

## Быстрый старт

1. Скачать DVD ISO с [yum.oracle.com](https://yum.oracle.com/oracle-linux-isos.html) в пустой каталог.
2. Положить рядом `ks.cfg`. Для облачного образа подойдёт [`examples/cloud-ks.cfg`](examples/cloud-ks.cfg) без изменений.
3. Запустить:

   ```bash
   docker run \
     --rm \
     --device /dev/kvm \
     --volume "$(pwd):/workspace" \
     ghcr.io/lightvik/packer-oraclelinux:latest
   ```

Ход установки: `tail -f output/install.log`.

## Проверка образа

По желанию, сборка от неё не зависит и сама её не запускает:

```bash
docker run \
  --rm \
  --device /dev/kvm \
  --volume "$(pwd):/workspace" \
  ghcr.io/lightvik/packer-oraclelinux:latest \
  check
```

Образ загружается на временных ВМ в BIOS, UEFI и с Secure Boot. Проверяется, что корень вырос вместе с диском и нет упавших
служб. Сам образ не меняется, код возврата `0` или `1`. Другой файл можно указать после `check`.

Нужны около 6 ГБ памяти, а в образе cloud-init, `console=ttyS0` в параметрах ядра и корень последним разделом, без LVM.
В `examples/cloud-ks.cfg` всё это есть.

## Параметры

Передаются через `--env`.

| Переменная | По умолчанию | Назначение |
|---|---|---|
| `ISO` | самый новый `OracleLinux-*-x86_64-dvd.iso` | установочный ISO |
| `ISO_SHA256` | пусто | контрольная сумма ISO, её публикует [Oracle](https://linux.oracle.com/security/gpg/). Без неё целостность не проверяется |
| `DISK_SIZE` | `31G` | размер виртуального диска |

## Требования к `ks.cfg`

- Диск называется `sda` (virtio-scsi).
- Установка идёт в UEFI, поэтому нужен раздел `/boot/efi`. Чтобы образ загружался и в BIOS, нужны раздел `biosboot`,
  пакеты `grub2-pc`, `grub2-pc-modules` и `grub2-install --target=i386-pc /dev/sda` в `%post`.
- В конце ВМ должна выключиться: `poweroff`, `shutdown` или `reboot`.
- Чтобы ошибка в `%post` останавливала сборку, нужны `%post --erroronfail` и `set -e` в самом скрипте.
- Вывод `%post` попадёт в `output/install.log`, если начать скрипт с `exec > /dev/ttyS0 2>&1`.

## Что учесть

- В `examples/cloud-ks.cfg` пароля нет: root заблокирован, вход по ключу SSH, который передаёт cloud-init. Если cloud-init не нужен,
  замените `rootpw --lock` на `rootpw --iscrypted <хеш>`, хеш создаёт `openssl passwd -6`.
- Если в `ks.cfg` есть пароли, они попадут в образ. Во время сборки файл доступен по HTTP только на `127.0.0.1`.
- Экран ВМ: VNC `127.0.0.1:59592`, при параллельных сборках порт указан в выводе. Чтобы подключиться, добавьте
  `--network=host`.

## Переход с версии 1

- Аргумента `bios` или `uefi` больше нет, установка всегда идёт в UEFI.
- Шаблоны Packer лежат внутри Docker-образа, копировать их к себе не нужно.
- Диск называется `sda`, а не `vda`.
- По HTTP ВМ доступен только `ks.cfg`. Другие файлы из рабочего каталога подключить нельзя.

## Файлы

| Файл | Назначение |
|---|---|
| `entrypoint.sh` | точка входа: проверяет параметры, запускает Packer, следит за установкой |
| `check.sh` | проверка готового образа, команда `check` |
| `packer/` | шаблон Packer, его переменные и версия плагина |
| `examples/cloud-ks.cfg` | облачный образ: cloud-init, BIOS и UEFI, без паролей |
| `examples/example-ks.cfg` | справочник по командам kickstart с комментариями |
| `Dockerfile` | образ с Packer, QEMU и OVMF на базе Oracle Linux 10 |

## CI

При push в `master` и в pull request: проверка Dockerfile, shell-скриптов, шаблона Packer и синтаксиса примеров.  
При теге `vX.Y.Z`: то же, затем сборка и публикация образа в `ghcr.io/lightvik/packer-oraclelinux`.
