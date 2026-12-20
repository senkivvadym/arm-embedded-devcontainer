# Pin base image by digest (@sha256:...) when cutting immutable release tags.
FROM ubuntu:26.04

ARG CMAKE_VERSION=4.4.4
ARG ARM_GCC_VERSION=15.3.rel2
ARG LLVM_VERSION=22
ARG DOXYGEN_VERSION=1.18.0
ARG CPPCHECK_VERSION=2.23.0

ENV DEBIAN_FRONTEND=noninteractive
ENV LANG=C.UTF-8
ENV LC_ALL=C.UTF-8
ENV ARM_TOOLCHAIN_DIR=/opt/arm-toolchain
ENV PATH="/opt/cmake-venv/bin:${ARM_TOOLCHAIN_DIR}/bin:/opt/doxygen/bin:${PATH}"

RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    ca-certificates \
    ccache \
    curl \
    gdb-multiarch \
    git \
    gnupg \
    less \
    libpcre2-dev \
    ninja-build \
    openocd \
    openssh-client \
    procps \
    python3 \
    python3-venv \
    stlink-tools \
    unzip \
    usbutils \
    xz-utils \
    zip \
    && mkdir -p /usr/share/keyrings \
    && curl -fsSL https://apt.llvm.org/llvm-snapshot.gpg.key \
        | gpg --dearmor -o /usr/share/keyrings/llvm-archive-keyring.gpg \
    && echo "deb [signed-by=/usr/share/keyrings/llvm-archive-keyring.gpg] https://apt.llvm.org/resolute/ llvm-toolchain-resolute-${LLVM_VERSION} main" \
        > /etc/apt/sources.list.d/llvm.list \
    && apt-get update && apt-get install -y --no-install-recommends \
    "clang-format-${LLVM_VERSION}" \
    "clang-tidy-${LLVM_VERSION}" \
    "clangd-${LLVM_VERSION}" \
    && update-alternatives --install /usr/bin/clangd clangd "/usr/bin/clangd-${LLVM_VERSION}" 100 \
    && update-alternatives --install /usr/bin/clang-tidy clang-tidy "/usr/bin/clang-tidy-${LLVM_VERSION}" 100 \
    && update-alternatives --install /usr/bin/clang-format clang-format "/usr/bin/clang-format-${LLVM_VERSION}" 100 \
    && python3 -m venv /opt/cmake-venv \
    && /opt/cmake-venv/bin/python -m pip install --no-cache-dir --no-deps "cmake==${CMAKE_VERSION}" \
    && mkdir -p "${ARM_TOOLCHAIN_DIR}" \
    && curl -fL --retry 3 \
        "https://gitlab.arm.com/api/v4/projects/tooling%2Fgnu-toolchains-for-arm/packages/generic/gnu-toolchain/${ARM_GCC_VERSION}/arm-gnu-toolchain-${ARM_GCC_VERSION}-x86_64-arm-none-eabi.tar.xz" \
        -o /tmp/arm-gnu-toolchain.tar.xz \
    && tar -xJf /tmp/arm-gnu-toolchain.tar.xz --strip-components=1 -C "${ARM_TOOLCHAIN_DIR}" \
    && rm /tmp/arm-gnu-toolchain.tar.xz \
    && doxygen_tag="Release_$(echo "${DOXYGEN_VERSION}" | tr '.' '_')" \
    && mkdir -p /opt/doxygen \
    && curl -fL --retry 3 \
        "https://github.com/doxygen/doxygen/releases/download/${doxygen_tag}/doxygen-${DOXYGEN_VERSION}.linux.bin.tar.gz" \
        -o /tmp/doxygen.tar.gz \
    && tar -xzf /tmp/doxygen.tar.gz --strip-components=1 -C /opt/doxygen \
    && rm /tmp/doxygen.tar.gz \
    && curl -fL --retry 3 \
        "https://github.com/cppcheck-opensource/cppcheck/archive/refs/tags/${CPPCHECK_VERSION}.tar.gz" \
        -o /tmp/cppcheck.tar.gz \
    && mkdir -p /tmp/cppcheck-src \
    && tar -xzf /tmp/cppcheck.tar.gz --strip-components=1 -C /tmp/cppcheck-src \
    && cmake -S /tmp/cppcheck-src -B /tmp/cppcheck-build -G Ninja \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX=/usr/local \
        -DFILESDIR=/usr/local/share/cppcheck \
        -DHAVE_RULES=ON \
        -DUSE_MATCHCOMPILER=ON \
        -DBUILD_TESTING=OFF \
    && cmake --build /tmp/cppcheck-build \
    && cmake --install /tmp/cppcheck-build \
    && rm -rf /tmp/cppcheck.tar.gz /tmp/cppcheck-src /tmp/cppcheck-build \
    && openocd --version 2>&1 | grep -Fq "0.12.0" \
    && dpkg --compare-versions "$(ninja --version)" ge "1.1" \
    && cmake --version | grep -Fq "${CMAKE_VERSION}" \
    && clangd --version | grep -Fq "version ${LLVM_VERSION}." \
    && clang-tidy --version | grep -Fq "version ${LLVM_VERSION}." \
    && clang-format --version | grep -Fq "version ${LLVM_VERSION}." \
    && gcc --version \
    && g++ --version \
    && git --version \
    && ccache --version \
    && cppcheck --version | grep -Fq "Cppcheck ${CPPCHECK_VERSION}" \
    && doxygen --version | grep -Fq "${DOXYGEN_VERSION}" \
    && gdb-multiarch --version \
    && ninja --version \
    && python3 --version \
    && "${ARM_TOOLCHAIN_DIR}/bin/arm-none-eabi-gcc" --version | grep -Fq "15.3.1" \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# Rename Ubuntu 26.04's built-in UID/GID 1000 user ("ubuntu") to a neutral "dev" user.
# sudo is intentionally not installed; image keeps default USER root for GitHub Actions CI
# compatibility, while DevContainers ("remoteUser": "dev") and local runs ("--user dev") drop privileges.
RUN usermod -l dev -d /home/dev -m ubuntu \
    && groupmod -n dev ubuntu \
    && chsh -s /bin/bash dev \
    && mkdir -p /home/dev/.cache/ccache /dev/bus/usb \
    && chown -R dev:dev /home/dev

# Optional boot-time ownership fix for fresh Docker named volumes when FIX_UID_DIRS
# (colon-separated paths) is provided via containerEnv or `docker run -e`. No-op when unset.
RUN printf '%s\n' \
    '#!/bin/sh' \
    'set -eu' \
    'if [ "$(id -u)" = "0" ] && [ -n "${FIX_UID_DIRS:-}" ]; then' \
    '    target_owner="${FIX_UID:-dev:dev}"' \
    '    (' \
    '        set -f' \
    '        IFS=:' \
    '        for dir in $FIX_UID_DIRS; do' \
    '            if [ -d "$dir" ] && [ "$(stat -c %u "$dir")" = "0" ]; then' \
    '                chown "$target_owner" "$dir"' \
    '            fi' \
    '        done' \
    '    )' \
    'fi' \
    'if [ "$#" -gt 0 ]; then' \
    '    exec "$@"' \
    'fi' \
    > /usr/local/bin/entrypoint.sh \
    && chmod 0755 /usr/local/bin/entrypoint.sh

LABEL devcontainer.metadata='[{"entrypoint":"/usr/local/bin/entrypoint.sh"}]'
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["bash"]

ENV DEBIAN_FRONTEND=dialog
