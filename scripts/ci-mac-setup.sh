#!/usr/bin/env bash
# ci-mac-setup.sh [formula ...]: a Mac job's toolchain, on the laptop's runners or a fork's
# GitHub-hosted Mac alike. Every Mac job of this repository's own branches runs on the laptop
# (laptop-sweep, Corey's login, and laptop-sweep-2, label laptop-ci, its own macOS user); only a
# fork's pull request still gets GitHub's macos-15, so outside code never runs on the laptop.
#
#  - Each Homebrew formula named (binaryen, brotli, cairo...) is installed only when its command
#    or its pkg-config module is missing: the laptop-ci runner's user can neither list Homebrew's
#    prefix as installed nor write to it, but finds the tools on PATH.
#  - swiftly, then Swift $SWIFT_VERSION through it (or unpacked, for a user with no login session,
#    where Apple's installer that swiftly runs exits 1).
#  - On a self-hosted runner: the swiftly toolchain has no macOS SDK of its own, so the builds
#    take the selected Xcode's (Swift 6.4.4 reads Xcode 27's macOS 27 SDK) through SDKROOT, with
#    Xcode's toolchain bin first on PATH for its linker (an older ld on PATH rejects
#    -no_warn_duplicate_libraries). GitHub's macos-15 needs none of this.
set -euo pipefail
: "${SWIFT_VERSION:?SWIFT_VERSION is not set}"
export HOMEBREW_NO_AUTO_UPDATE=1
here="$(cd "$(dirname "$0")" && pwd)"

have() {
  case "$1" in
    binaryen) command -v wasm-opt >/dev/null ;;
    cairo) pkg-config --exists cairo 2>/dev/null ;;
    *) command -v "$1" >/dev/null ;;
  esac
}
for f in swiftly "$@"; do
  have "$f" || brew list --formula "$f" >/dev/null 2>&1 || brew install "$f"
done

[ -f ~/.swiftly/env.sh ] || swiftly init --assume-yes --skip-install --no-modify-profile
. ~/.swiftly/env.sh
swiftly install "$SWIFT_VERSION" --use --assume-yes || "$here/swiftly-install-unpacked.sh" "$SWIFT_VERSION"
swiftly link >/dev/null 2>&1 || true   # a swiftly set up with --skip-install starts unlinked

if [ "${RUNNER_ENVIRONMENT:-}" = self-hosted ]; then
  echo "runner: ${RUNNER_NAME:-?} ($(whoami))"
  XT="$(xcode-select -p)/Toolchains/XcodeDefault.xctoolchain/usr/bin"
  if [ -x "$XT/ld" ]; then echo "$XT" >> "${GITHUB_PATH:-/dev/null}"; fi
  s="$(xcrun --sdk macosx --show-sdk-path 2>/dev/null)"
  if [ -d "$s" ]; then echo "SDKROOT=$s" >> "${GITHUB_ENV:-/dev/null}"; echo "Using $s"; exit 0; fi
  echo "::error::xcrun finds no macOS SDK on this Mac. Install Xcode or the Command Line Tools."
  exit 1
fi
