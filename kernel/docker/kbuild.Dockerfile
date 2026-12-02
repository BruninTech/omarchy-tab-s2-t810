# Reproducible cross-compilation environment for the mainline Linux kernel
# for the Samsung Galaxy Tab S2 9.7 Wi-Fi (SM-T810, Exynos5433).

FROM debian:trixie

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        gcc-arm-linux-gnueabihf \
        binutils-arm-linux-gnueabihf \
        gcc-aarch64-linux-gnu \
        binutils-aarch64-linux-gnu \
        gcc \
        make \
        bc \
        bison \
        flex \
        libssl-dev \
        libelf-dev \
        cpio \
        kmod \
        xz-utils \
        lz4 \
        python3 \
        device-tree-compiler \
        git \
        rsync \
    && rm -rf /var/lib/apt/lists/*
