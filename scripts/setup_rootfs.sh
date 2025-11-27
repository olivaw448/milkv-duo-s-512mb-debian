#!/bin/sh
#
set -ex

BOARD=$(cat /tmp/install/board)
HOSTNAME=$(cat /tmp/install/hostname)
STORAGETYPE=$(cat /tmp/install/storage)
IMAGE_USER=$(cat /tmp/install/image_user 2>/dev/null || echo "duo")
IMAGE_PASSWORD=$(cat /tmp/install/image_password 2>/dev/null || echo "duo")


export DEBIAN_FRONTEND=noninteractive DEBCONF_NONINTERACTIVE_SEEN=true
export LC_ALL=C LANGUAGE=C LANG=C

/var/lib/dpkg/info/base-passwd.preinst install || true
/var/lib/dpkg/info/sgml-base.preinst install || true

mkdir -p /etc/sgml
mount proc -t proc /proc
mount -B sys /sys
mount -B run /run
mount -B dev /dev
#mount devpts -t devpts /dev/pts
dpkg --configure -a

unset DEBIAN_FRONTEND DEBCONF_NONINTERACTIVE_SEEN

# Locale setup to avoid warnings
sed -i 's/^# *en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' /etc/locale.gen
locale-gen en_US.UTF-8
update-locale LANG=en_US.UTF-8

#
# Change root password to the requested IMAGE_PASSWORD
usermod --password "$(echo "${IMAGE_PASSWORD}" | openssl passwd -1 -stdin)" root

# Add a new sudo-capable user with the requested credentials
mkdir -p /home/${IMAGE_USER}
useradd --password dummy \
    -G cdrom,floppy,sudo,audio,dip,video,plugdev \
    --home-dir /home/${IMAGE_USER} --shell /bin/bash ${IMAGE_USER} || true
chown ${IMAGE_USER}:${IMAGE_USER} /home/${IMAGE_USER}
usermod --password "$(echo "${IMAGE_PASSWORD}" | openssl passwd -1 -stdin)" ${IMAGE_USER} || true

# Set up fstab
cat > /etc/fstab <<EOF
# <file system> <mount point>   <type>  <options>                 <dump>  <pass>
/dev/root       /               auto    defaults                  1       1
EOF

if [ "$STORAGETYPE" = "sd" ]; then
  cat >> /etc/fstab <<EOF
/dev/mmcblk0p1  /boot           auto    defaults                  1       2
EOF
fi



#regenerate SSH keys on first boot
cat > /etc/systemd/system/finalize-image.service <<EOF
[Unit]
Description=Finalize the Image
Before=ssh.service

[Service]
Type=oneshot
ExecStartPre=-/usr/sbin/parted -s -f /dev/mmcblk0 resizepart 2 100%
ExecStartPre=-/usr/sbin/resize2fs /dev/mmcblk0p2
ExecStartPre=-/bin/dd if=/dev/hwrng of=/dev/urandom count=1 bs=4096
ExecStartPre=-/bin/sh -c "/bin/rm -f -v /etc/ssh/ssh_host_*_key*"
ExecStart=/usr/bin/ssh-keygen -A -v
ExecStartPost=/bin/systemctl disable finalize-image

[Install]
WantedBy=multi-user.target
EOF

if [ "$STORAGETYPE" = "emmc" ]; then
sed -i -e 's|ExecStartPre=-/usr/sbin/parted -s -f /dev/mmcblk0 resizepart 2 100%|ExecStartPre=-/usr/sbin/parted -s -f /dev/mmcblk0 resizepart 1 100%|' /etc/systemd/system/finalize-image.service
fi

cat /etc/systemd/system/finalize-image.service

# Choose single kernel version to install (avoid multiple linux-image variants)
best_image=$(ls /tmp/install/linux-image-$(BOARD)-*.deb 2>/dev/null | sort -V | tail -n1 || true)
if [ -n "$best_image" ]; then
  best_ver=$(basename "$best_image"); best_ver=${best_ver#linux-image-$(BOARD)-}; best_ver=${best_ver%%_*}
  # Keep only matching versioned packages
  for f in /tmp/install/linux-image-$(BOARD)-*.deb; do
    [ "$f" = "$best_image" ] || rm -f "$f"
  done
  for f in /tmp/install/linux-headers-*.deb; do
    ver=$(basename "$f"); ver=${ver#linux-headers-}; ver=${ver%%_*}
    [ "$ver" = "$best_ver" ] || rm -f "$f"
  done
  for f in /tmp/install/linux-libc-dev*.deb; do
    ver=$(basename "$f"); ver=${ver#linux-libc-dev_}; ver=${ver%%_*}
    [ "$ver" = "$best_ver" ] || rm -f "$f"
  done
fi

# Install remaining artifacts (fsbl + single kernel/headers/libc)
apt install -y -f /tmp/install/*.deb


# change device tree
echo "===== ln -s dtb files ====="
lib_dir=$(ls -d /usr/lib/linux-image-* 2>/dev/null | sort -V | tail -n1 || true)
kernel_image=""
if [ -n "$lib_dir" ] && [ -d "$lib_dir" ]; then
  echo "Kernel image dir: $lib_dir"
  kernel_image=${lib_dir##*/}
  mkdir -p /boot/fdt/${kernel_image}
  cp ${lib_dir}/cvitek/*.dtb /boot/fdt/${kernel_image}/ || true
else
  echo "Kernel image dir not found under /usr/lib/linux-image-*"
fi


cat /boot/extlinux/extlinux.conf

if [ "$STORAGETYPE" = "sd" ]; then
sed -i -i 's|#U_BOOT_PARAMETERS=".*"|U_BOOT_PARAMETERS="console=ttyS0,115200 earlycon=sbi root=/dev/mmcblk0p2 rootwait rw"|' /etc/default/u-boot
else
sed -i -i 's|#U_BOOT_PARAMETERS=".*"|U_BOOT_PARAMETERS="console=ttyS0,115200 earlycon=sbi root=/dev/mmcblk0p1 rootwait rw"|' /etc/default/u-boot
fi

sed -i -e 's|#U_BOOT_SYNC_DTBS=".*"|U_BOOT_SYNC_DTBS="true"|' /etc/default/u-boot
#doing this dance, as in the chroot, / and /boot are same filesystem, so u-boot-update doesn't setup correctly
echo "U_BOOT_FDT_DIR=\"/usr/lib/linux-image-$BOARD-\"" >> /etc/default/u-boot
u-boot-update
if [ "$STORAGETYPE" = "sd" ]; then
  sed -i -e 's|fdtdir /usr/lib/|fdtdir /fdt/|' /boot/extlinux/extlinux.conf
  sed -i -e 's|linux /boot/|linux /|' /boot/extlinux/extlinux.conf
  sed -i -e "s|U_BOOT_FDT_DIR=\".*\"|U_BOOT_FDT_DIR=\"/fdt/linux-image-$BOARD-\"|" /etc/default/u-boot
else 
  sed -i -e 's|fdtdir /usr/lib/|fdtdir /boot/fdt/|' /boot/extlinux/extlinux.conf
fi

cat /boot/extlinux/extlinux.conf

# Set hostname
cat /tmp/install/hostname > /etc/hostname

# 
cat >> /etc/hosts << EOF
127.0.0.1      ${HOSTNAME} 
EOF

# 
# Enable system services
#
systemctl enable finalize-image.service
if [ -f /tmp/install/systemd-enable ]; then
  systemctl enable `cat /tmp/install/systemd-enable`
fi

# Update source list 

rm -rf /etc/apt/sources.list.d/multistrap-debian.list

cat > /etc/apt/sources.list <<EOF
deb http://deb.debian.org/debian sid main non-free-firmware
deb [signed-by=/etc/apt/keyrings/sophgo-archive-keyring.gpg] https://sophgo.my-ho.st:8443/ debian sophgo
EOF

install -d /etc/apt/keyrings /usr/share/keyrings
gpg --dearmor -o /etc/apt/keyrings/sophgo-archive-keyring.gpg /tmp/install/public-key.asc
cp /etc/apt/keyrings/sophgo-archive-keyring.gpg /usr/share/keyrings/sophgo-archive-keyring.gpg

echo "/boot/uboot.env	0x0000          0x20000" > /etc/fw_env.config
mkenvimage -s 0x20000 -o /boot/uboot.env /etc/u-boot-initial-env


#
# Clean apt cache on the system
#
apt-get clean

# Vendor multimedia drop (optional; staged by media-sdk addon)
if [ -d /tmp/vendor ]; then
  mkdir -p /usr/lib /usr/local/bin /lib/firmware
  kernel_ver=$(ls /lib/modules | head -n1)
  # Warn if vermagic mismatches kernel
  vendormagic=$(modinfo -F vermagic /tmp/vendor/modules/ko/*.ko 2>/dev/null | head -n1 | awk '{print $1}')
  if [ -n "$vendormagic" ] && [ "$vendormagic" != "$kernel_ver" ]; then
    echo "WARNING: vendor module vermagic $vendormagic != running kernel $kernel_ver; modules may not load" >&2
  fi
  if [ -n "$kernel_ver" ] && [ -d /tmp/vendor/modules ]; then
    mkdir -p /lib/modules/${kernel_ver}/extra
    find /tmp/vendor/modules -type f -name '*.ko' -print0 | xargs -0 -I{} cp -a {} /lib/modules/${kernel_ver}/extra/
    depmod -a ${kernel_ver} || true
    if ls /tmp/vendor/modules/ko/*.ko >/dev/null 2>&1; then
      modinfo -F name /tmp/vendor/modules/ko/*.ko 2>/dev/null | sort -u > /etc/modules-load.d/cvitek-media.conf
    fi
  fi
  [ ! -d /tmp/vendor/lib ] || rsync -a /tmp/vendor/lib/ /usr/lib/
  [ ! -d /tmp/vendor/firmware ] || rsync -a /tmp/vendor/firmware/ /lib/firmware/
  [ ! -d /tmp/vendor/bin ] || rsync -a /tmp/vendor/bin/ /usr/local/bin/
  rm -rf /tmp/vendor
fi

# Harden SSH for password logins as requested
install -d /etc/ssh/sshd_config.d
cat > /etc/ssh/sshd_config.d/99-local.conf <<EOF
PasswordAuthentication yes
PermitRootLogin yes
PermitEmptyPasswords no
EOF
systemctl enable ssh || true


rm -rf /var/cache/*
find /var/lib/apt/lists -type f -not -name '*.gpg' -print0 | xargs -0 rm -f
find /var/log -type f -print0 | xargs -0 truncate --size=0
