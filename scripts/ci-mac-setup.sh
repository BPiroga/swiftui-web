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
#  - On a self-hosted runner: Swift 6.3.3 crashes compiling package manifests against Xcode 27's
#    macOS 27 SDK, so the swiftly builds read an older macOS SDK (26 or 15, from the Command Line
#    Tools or another Xcode) through SDKROOT, with Xcode's toolchain bin on PATH for its linker
#    (an older ld on PATH rejects -no_warn_duplicate_libraries). Native tests, which import
#    AppKit and SwiftUI, use the Apple compiler beside that SDK ($NATIVE_SWIFT). GitHub's macos-15
#    needs none of this.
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
  for s in /Library/Developer/CommandLineTools/SDKs/MacOSX26*.sdk /Library/Developer/CommandLineTools/SDKs/MacOSX15*.sdk \
           /Applications/Xcode*.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX26*.sdk \
           /Applications/Xcode*.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX15*.sdk; do
    if [ -d "$s" ]; then
      echo "SDKROOT=$s" >> "${GITHUB_ENV:-/dev/null}"; echo "Using $s"
      # Swift.org's compiler can't import SwiftUI or AppKit from an SDK that Apple's compiler
      # built ("this SDK is not supported by the compiler"), so tests that import them run on
      # the Apple compiler that ships beside the SDK.
      apple="${s%%/SDKs/*}/usr/bin/swift"
      case "$s" in
        /Applications/*) apple="${s%%/Platforms/*}/Toolchains/XcodeDefault.xctoolchain/usr/bin/swift" ;;
      esac
      if [ -x "$apple" ]; then
        echo "NATIVE_SWIFT=$apple" >> "${GITHUB_ENV:-/dev/null}"; echo "Native tests: $("$apple" --version 2>&1 | head -1)"
      fi
      exit 0
    fi
  done
  ls -d /Library/Developer/CommandLineTools/SDKs/*.sdk /Applications/Xcode*.app 2>/dev/null || true
  echo "::error::No macOS 15 or 26 SDK on the laptop; Swift $SWIFT_VERSION crashes on the macOS 27 SDK. Install the Command Line Tools for Xcode 26."
  exit 1
fi
