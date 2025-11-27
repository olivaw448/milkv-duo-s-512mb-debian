KERNELREV="2"
FSBLVERSION=1.0.0
PACKAGES="ca-certificates debian-archive-keyring dosfstools binutils file tree sudo bash-completion u-boot-menu openssh-server network-manager dnsmasq-base libpam-systemd ppp libengine-pkcs11-openssl iptables wireguard-tools systemd-timesyncd vim usbutils parted exfatprogs systemd-sysv i2c-tools net-tools ethtool avahi-utils sudo gnupg rsync gpiod u-boot-tools libubootenv-tool v4l-utils locales kmod"

IMAGE_ADDITIONS="usb-gadget"
IMAGE_ADDITIONS += "media-sdk"

# default user/password for ssh; can be overridden via IMAGE_USER/IMAGE_PASSWORD envs
IMAGE_USER?=duo
IMAGE_PASSWORD?=duo
