#!/usr/bin/env bash
###############################################################################
# Nightingale: build newrelic/rusty-hog secret scanners from source.
# Usage: build-rusty-hog.sh [install-root]   (binaries land in <root>/bin)
#
# Built from a pinned commit instead of the v1.0.11 release zips: those date
# from 2021, ship x86_64 musl only (no arm64), and carry old crate versions.
# Build inside the programming image so the binaries link the same glibc and
# OpenSSL as the final image.
###############################################################################
set -euo pipefail

readonly RUSTY_HOG_REPO="${RUSTY_HOG_REPO:-https://github.com/newrelic/rusty-hog}"
readonly RUSTY_HOG_REV="${RUSTY_HOG_REV:-9da595ad204f017cff576ffac5bce7f2bed1be2f}"
readonly INSTALL_ROOT="${1:-/opt/rusty-hog}"

# CLI scanners only (berkshire_hog_lambda is the AWS Lambda entry point).
readonly HOGS=(
    ankamali_hog    # Google Drive / Docs
    berkshire_hog   # S3 buckets
    choctaw_hog     # Git repositories
    duroc_hog       # Directories, files, archives
    essex_hog       # Confluence pages
    gottingen_hog   # JIRA issues
    hante_hog       # Slack channels
)

export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y --no-install-recommends \
    ca-certificates curl git build-essential cmake pkg-config libssl-dev zlib1g-dev
rm -rf /var/lib/apt/lists/*

export RUSTUP_HOME=/tmp/rustup CARGO_HOME=/tmp/cargo
export PATH="${CARGO_HOME}/bin:${PATH}"
curl --proto '=https' --tlsv1.2 -fsSL https://sh.rustup.rs \
    | sh -s -- -y --profile minimal --default-toolchain stable --no-modify-path
rustc --version
cargo --version

# Upstream sets lto=true / codegen-units=1, which is very slow under QEMU (arm64 CI).
export CARGO_PROFILE_RELEASE_LTO=false
export CARGO_PROFILE_RELEASE_CODEGEN_UNITS=16
export CARGO_PROFILE_RELEASE_STRIP=symbols
export CARGO_NET_GIT_FETCH_WITH_CLI=true

bin_args=()
for hog in "${HOGS[@]}"; do
    bin_args+=(--bin "${hog}")
done

echo "Building rusty-hog ${RUSTY_HOG_REV} into ${INSTALL_ROOT}/bin..."
cargo install --git "${RUSTY_HOG_REPO}" --rev "${RUSTY_HOG_REV}" \
    --root "${INSTALL_ROOT}" "${bin_args[@]}"

for hog in "${HOGS[@]}"; do
    test -x "${INSTALL_ROOT}/bin/${hog}" || { echo "ERROR: ${hog} missing" >&2; exit 1; }
    "${INSTALL_ROOT}/bin/${hog}" --version
done

rm -rf "${RUSTUP_HOME}" "${CARGO_HOME}" "${INSTALL_ROOT}/.crates.toml" "${INSTALL_ROOT}/.crates2.json"
