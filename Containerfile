FROM docker.io/library/alpine:edge

RUN apk add curl && \
    sed -i \
    -e '1ihttp://mirror.postmarketos.org/postmarketos/master' \
    -e '1ihttp://mirror.postmarketos.org/postmarketos/extra-repos/systemd/master' /etc/apk/repositories && \
    curl -fsSLo /etc/apk/keys/build.postmarketos.org.rsa.pub "https://gitlab.postmarketos.org/postmarketOS/pmbootstrap/raw/master/pmb/data/keys/build.postmarketos.org.rsa.pub" && \
    apk add -u --allow-untrusted postmarketos-keys && \
    apk update && \
    apk upgrade && \
    apk add postmarketos-base-systemd lsblk losetup e2fsprogs wipefs sfdisk skopeo systemd-boot  coreutils ostree dracut linux-firmware linux-lts findutils cpio sed shadow && \
    mv /lib/modules /usr/lib && \
    ln -s /usr/lib/modules /lib/modules && \
    mv /boot/vmlinuz* "$(find /usr/lib/modules -maxdepth 1 -type d | grep -v -E "*.img" | tail -n 1)/vmlinuz" 

RUN --mount=type=tmpfs,dst=/tmp \
    apk add kmod-dev fts-dev && \
    git clone https://github.com/dracutdevs/dracut /tmp/dracut && \
    ./configure --systemdsystemunitdir=/usr/lib/systemd/system \
        --bashcompletiondir=$(pkg-config --variable=completionsdir bash-completion) \
        --libdir=/usr/lib \
        --enable-dracut-cpio \
        --disable-documentation
 

# https://github.com/bootc-dev/bootc/issues/1801
RUN --mount=type=tmpfs,dst=/tmp --mount=type=tmpfs,dst=/root \
    apk add make git rust cargo zstd-dev go-md2man glib-dev ostree-dev && \
    git clone "https://github.com/bootc-dev/bootc.git" /tmp/bootc && \
    sed -i 's/use-libc/use-libc-auxv/g' /tmp/bootc/Cargo.toml && \
    make -C /tmp/bootc bin install-all && \
    printf "systemdsystemconfdir=/etc/systemd/system\nsystemdsystemunitdir=/usr/lib/systemd/system\n" | tee /usr/lib/dracut/dracut.conf.d/30-bootcrew-fix-bootc-module.conf && \
    printf 'reproducible=yes\nhostonly=no\ncompress=zstd\nadd_dracutmodules+=" bootc systemd "' | tee "/usr/lib/dracut/dracut.conf.d/30-bootcrew-bootc-container-build.conf" && \
    dracut --force "$(find /usr/lib/modules -maxdepth 1 -type d | grep -v -E "*.img" | tail -n 1)/initramfs.img"

# Necessary for general behavior expected by image-based systems
RUN mkdir -p /etc/default && \
    echo 'HOME=/var/home' | tee "/etc/default/useradd" && \
    rm -rf /boot /home /root /usr/local /srv /var && \
    mkdir -p /sysroot /boot /usr/lib/ostree /var && \
    ln -s sysroot/ostree /ostree && ln -s var/roothome /root && ln -s var/srv /srv && ln -s var/opt /opt && ln -s var/mnt /mnt && ln -s var/home /home && \
    echo "$(for dir in opt home srv mnt usrlocal ; do echo "d /var/$dir 0755 root root -" ; done)" | tee -a "/usr/lib/tmpfiles.d/bootc-base-dirs.conf" && \
    printf "d /var/roothome 0700 root root -\nd /run/media 0755 root root -" | tee -a "/usr/lib/tmpfiles.d/bootc-base-dirs.conf" && \
    printf '[composefs]\nenabled = yes\n[sysroot]\nreadonly = true\n' | tee "/usr/lib/ostree/prepare-root.conf"

# # Setup a temporary root passwd (changeme) for dev purposes
RUN apk add whois fstrim dosfstools mount umount
RUN usermod -p "$(echo "changeme" | mkpasswd -s)" root

RUN bootc container lint
