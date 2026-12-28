FROM oraclelinux:10-slim

ARG PACKER_VERSION=1.16.3

# hadolint ignore=DL3041
RUN microdnf install -y \
    curl \
    unzip \
    findutils \
    procps-ng \
    qemu-kvm \
    qemu-img \
    xorriso \
    edk2-ovmf \
  && microdnf clean all

RUN curl -fsSL "https://releases.hashicorp.com/packer/${PACKER_VERSION}/packer_${PACKER_VERSION}_linux_amd64.zip" \
    -o /tmp/packer.zip \
  && unzip /tmp/packer.zip -d /usr/local/bin \
  && rm /tmp/packer.zip

WORKDIR /workspace

# Скачиваем плагины заранее, чтобы образ был самодостаточным
COPY packer/ /opt/packer-oraclelinux/
RUN packer init /opt/packer-oraclelinux

COPY entrypoint.sh check.sh /
RUN chmod +x /entrypoint.sh /check.sh

ENTRYPOINT ["/entrypoint.sh"]
