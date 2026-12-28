# Все значения передаёт entrypoint.sh

variable "iso" {
  type        = string
  description = "Путь к установочному ISO"
}

variable "iso_checksum" {
  type        = string
  default     = "none"
  description = "Контрольная сумма ISO в формате Packer: sha256:<сумма> или none"
}

variable "kickstart" {
  type        = string
  description = "Путь к ks.cfg"
}

variable "disk_size" {
  type        = string
  default     = "31G"
  description = "Размер виртуального диска"
}

variable "output_directory" {
  type        = string
  description = "Каталог результата, Packer создаёт его сам"
}

variable "install_log" {
  type        = string
  description = "Файл, в который пишется последовательная консоль ВМ"
}

variable "cpus" {
  type    = number
  default = 4
}

variable "memory" {
  type    = number
  default = 4096
}
