#!/bin/sh

# Note: we cannot assume we're running bash and use the set -euo pipefail approach.
set -e

VERSION="1.32.0"
FILE="databricks_cli_$VERSION"

# Include operating system in file name.
OS="$(uname -s | cut -d '-' -f 1)"
case "$OS" in
Linux)
    FILE="${FILE}_linux"
    TARGET="/usr/local/bin"
    ;;
Darwin)
    FILE="${FILE}_darwin"
    TARGET="/usr/local/bin"
    ;;
MINGW64_NT)
    FILE="${FILE}_windows"
    TARGET="/c/Windows"
    ;;
*)
    echo "Unknown operating system: $OS"
    exit 1
    ;;
esac

# Set target to ~/bin if DATABRICKS_RUNTIME_VERSION environment variable is set.
if [ -n "$DATABRICKS_RUNTIME_VERSION" ]; then
    # Set the installation target to ~/bin when run on DBR
    TARGET="$HOME/bin"

    # Create the target directory if it does not exist
    mkdir -p "$TARGET"
fi

# Include architecture in file name.
ARCH="$(uname -m)"
case "$ARCH" in
i386)
    FILE="${FILE}_386"
    ;;
x86_64)
    FILE="${FILE}_amd64"
    ;;
arm)
    FILE="${FILE}_arm"
    ;;
arm64|aarch64)
    FILE="${FILE}_arm64"
    ;;
*)
    echo "Unknown architecture: $ARCH"
    exit 1
    ;;
esac

# Make sure the target directory is writable.
if [ ! -w "$TARGET" ]; then
    echo "Target directory $TARGET is not writable."
    echo "Please run this script through 'sudo' to allow writing to $TARGET."
    echo
    echo "If you're running this script from a terminal, you can do so using"
    echo "  curl -fsSL https://raw.githubusercontent.com/databricks/setup-cli/v${VERSION}/install.sh | sudo sh"
    exit 1
fi

# Make sure we don't overwrite an existing installation.
if [ -f "$TARGET/databricks" ]; then
    echo "Target path $TARGET/databricks already exists."
    echo "If you have an existing Databricks CLI installation, please first remove it using"
    echo "  sudo rm '$TARGET/databricks'"
    exit 1
fi

# Change into temporary directory.
tmpdir="$(mktemp -d)"
cd "$tmpdir"

# Download release archive.
curl -fsSL -O "https://github.com/databricks/cli/releases/download/v${VERSION}/${FILE}.zip"

# Extract the release archive. Git for Windows may not include unzip.
if command -v unzip >/dev/null 2>&1; then
    unzip -q "${FILE}.zip"
else
    windows_tar=/c/Windows/System32/tar.exe
    if [ "$OS" = MINGW64_NT ] && command -v cygpath >/dev/null 2>&1; then
        windows_root=$(cygpath -u "${SYSTEMROOT:-${WINDIR:-C:\\Windows}}") && windows_tar="$windows_root/System32/tar.exe"
    fi
    if [ "$OS" = MINGW64_NT ] && [ -x "$windows_tar" ]; then
        "$windows_tar" -xf "${FILE}.zip"
    elif command -v bsdtar >/dev/null 2>&1; then
        bsdtar -xf "${FILE}.zip"
    elif command -v python3 >/dev/null 2>&1; then
        python3 -I -m zipfile -e "${FILE}.zip" .
    else
        echo "Error: unzip is required to extract the archive (or install bsdtar or python3)." >&2
        exit 1
    fi
fi

# Add databricks to path.
chmod +x ./databricks
cp ./databricks "$TARGET"
echo "Installed $("$TARGET/databricks" -v) at $TARGET/databricks."

# Clean up temporary directory.
cd "$OLDPWD"
rm -rf "$tmpdir" || true

# Reports whether $1 is a value the CLI reads as true: 1, t, T, true, TRUE,
# True, or yes or on in any case.
is_true() {
    case "$1" in
    1 | t | T | true | TRUE | True) return 0 ;;
    esac
    case "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')" in
    yes | on) return 0 ;;
    esac
    return 1
}

# Point the user to Databricks AI tools for their coding agents, after the
# cleanup so that output that stops early can't skip the cleanup. Skip it
# where nobody reads it: when stdout isn't a terminal (Docker builds,
# provisioning), on Databricks Runtime and in CI. Also skip it when
# DATABRICKS_CLI_DISABLE_AGENT_FEATURES or DATABRICKS_NOT_AN_AGENT is true,
# as the CLI hides its own pointers then. sudo drops these variables unless
# it keeps the environment (sudo -E).
if [ -t 1 ] && [ -z "$DATABRICKS_RUNTIME_VERSION" ] && [ -z "$CI" ] &&
    ! is_true "$DATABRICKS_CLI_DISABLE_AGENT_FEATURES" &&
    ! is_true "$DATABRICKS_NOT_AN_AGENT"; then
    echo
    echo "✦ Make your coding agents work better with Databricks"
    echo
    echo "Install Databricks AI tools for Claude Code, Cursor, Codex and more:"
    echo "  databricks aitools install"
    echo
    echo "Skills update automatically with each new CLI version. To update plugins, run:"
    echo "  databricks aitools update"
fi
