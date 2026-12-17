#!/usr/bin/env bash

set -euo pipefail

# Pull latest version from VERSION file if not set.
if [ -z "${VERSION:-}" ]; then
    VERSION=$(cat "$(dirname "$0")"/VERSION)
fi

# tar.gz release archives are available starting with CLI v0.244.0.
version_has_tar() {
    major=${1%%.*}
    rest=${1#*.}
    minor=${rest%%.*}
    case "$major:$minor" in
    *[!0-9:]* | :* | *:) return 1 ;;
    esac
    [ "$major" -gt 0 ] || [ "$minor" -ge 244 ]
}

FILE="databricks_cli_$VERSION"

# Include operating system in file name.
case $RUNNER_OS in
Linux)
    FILE="${FILE}_linux"
    ;;
Windows)
    FILE="${FILE}_windows"
    ;;
macOS)
    FILE="${FILE}_darwin"
    ;;
esac

# Include architecture in file name.
case $RUNNER_ARCH in
X86)
    FILE="${FILE}_386"
;;
X64)
    FILE="${FILE}_amd64"
;;
ARM)
    FILE="${FILE}_arm"
;;
ARM64)
    FILE="${FILE}_arm64"
;;
esac

# Use a unique directory per invocation so repeated calls in the same job (and
# other tools using $RUNNER_TEMP) don't collide. $RUNNER_TEMP is emptied at the
# beginning and end of each job, so it needs no manual cleanup; see
# https://docs.github.com/en/actions/reference/workflows-and-actions/variables
dir="$(mktemp -d "$RUNNER_TEMP/databricks.XXXXXX")"
cd "$dir"

# Download release archive.
if version_has_tar "$VERSION"; then
    ext=tar.gz
else
    ext=zip
fi
curl -fsSL -O "https://github.com/databricks/cli/releases/download/v${VERSION}/${FILE}.${ext}"

# Extract the release archive. Git for Windows may not include unzip.
if [ "$ext" = tar.gz ]; then
    tar -xzf "${FILE}.tar.gz"
elif command -v unzip >/dev/null 2>&1; then
    unzip -q "${FILE}.zip"
else
    windows_tar=/c/Windows/System32/tar.exe
    if [ "$RUNNER_OS" = Windows ] && command -v cygpath >/dev/null 2>&1; then
        windows_root=$(cygpath -u "${SYSTEMROOT:-${WINDIR:-C:\\Windows}}") && windows_tar="$windows_root/System32/tar.exe"
    fi
    if [ "$RUNNER_OS" = Windows ] && [ -x "$windows_tar" ]; then
        "$windows_tar" -xf "${FILE}.zip"
    else
        echo "Error: unzip is required for CLI versions older than 0.244.0." >&2
        exit 1
    fi
fi

# Add databricks to path.
chmod +x "${dir}/databricks"
echo "$dir" >> "$GITHUB_PATH"
