#!/bin/bash
# Boundary Lab install / update / repair for macOS.
# Double-clickable from Finder; mirrors 01_install_update_boundary-lab.bat.
set -u

REPO_URL="https://github.com/JWSound/boundary-lab.git"
TARGET_BRANCH="main"
OPTIONAL_SOLVER_WARNING=0

# Finder launches .command scripts from $HOME, so anchor on the script location.
BASE_DIR="$(cd "$(dirname "$0")" && pwd)"

echo "============================================================"
echo "Boundary Lab install / update / repair (macOS)"
echo "============================================================"
echo

HAS_BREW=0
if command -v brew >/dev/null 2>&1; then
    HAS_BREW=1
fi

ask_yn() {
    local response
    read -r -p "$1? [y/N]: " response
    echo
    case "$response" in
        [yY]|[yY][eE][sS]) return 0 ;;
        *) return 1 ;;
    esac
}

fail() {
    echo
    echo "Boundary Lab installation / update did not complete."
    echo "Review the error above, then run this script again."
    echo
    read -r -p "Press Return to close..." _
    exit 1
}

rerun_required() {
    echo
    echo "A prerequisite was installed. Close this window and run this script"
    echo "again so the new command is picked up."
    echo
    read -r -p "Press Return to close..." _
    exit 0
}

ensure_git() {
    if command -v git >/dev/null 2>&1; then
        return 0
    fi
    echo "Git is required to download or update Boundary Lab."
    echo "It is included in Apple's Command Line Tools."
    if ask_yn "Install Apple's Command Line Tools now (opens a system dialog)"; then
        xcode-select --install || true
        rerun_required
    fi
    if [ "$HAS_BREW" = "1" ] && ask_yn "Install Git with Homebrew instead"; then
        brew install git || fail
        rerun_required
    fi
    echo "Install Git (Command Line Tools or Homebrew), then run this script again."
    fail
}

python_ok() {
    "$1" -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 11) else 1)' >/dev/null 2>&1
}

ensure_python() {
    PYTHON_CMD=""
    for candidate in python3.12 python3.11 python3; do
        if command -v "$candidate" >/dev/null 2>&1 && python_ok "$candidate"; then
            PYTHON_CMD="$candidate"
            return 0
        fi
    done
    echo "Python 3.11 or newer was not found."
    if [ "$HAS_BREW" = "1" ]; then
        if ask_yn "Install Python 3.12 with Homebrew"; then
            brew install python@3.12 || fail
            rerun_required
        fi
    fi
    echo "Install Python 3.11 or newer (Homebrew: 'brew install python@3.12',"
    echo "or from https://www.python.org/downloads/), then run this script again."
    fail
}

ensure_julia() {
    if command -v julia >/dev/null 2>&1; then
        julia --version
        return 0
    fi
    echo "Julia was not found."
    if [ "$HAS_BREW" = "1" ]; then
        if ask_yn "Install Julia with Homebrew (juliaup)"; then
            brew install juliaup || return 1
            juliaup default release || return 1
            rerun_required
        fi
    fi
    echo "Install Julia (Homebrew: 'brew install juliaup && juliaup default release',"
    echo "or from https://julialang.org/downloads/), then run this script again."
    return 1
}

# Prefer the checkout containing this script. Standalone copies install into
# a boundary-lab child directory instead.
if [ -f "$BASE_DIR/pyproject.toml" ] && [ -d "$BASE_DIR/src/blab" ]; then
    PROJECT_DIR="$BASE_DIR"
else
    PROJECT_DIR="$BASE_DIR/boundary-lab"
fi

echo "Boundary Lab project folder:"
echo "  $PROJECT_DIR"
echo

if [ -d "$PROJECT_DIR/.git" ]; then
    echo "Existing Git checkout detected."
    if ask_yn "Pull the latest origin/$TARGET_BRANCH update"; then
        ensure_git
        cd "$PROJECT_DIR" || fail
        CURRENT_BRANCH="$(git branch --show-current 2>/dev/null)"
        if [ "$CURRENT_BRANCH" != "$TARGET_BRANCH" ]; then
            echo "ERROR: Automatic updates are only supported on the $TARGET_BRANCH branch."
            echo "Current branch: $CURRENT_BRANCH"
            fail
        fi
        if ! git diff --quiet || ! git diff --cached --quiet; then
            echo "ERROR: Tracked files contain local changes. The update was not attempted."
            fail
        fi
        echo "Pulling the latest origin/$TARGET_BRANCH..."
        git pull --ff-only origin "$TARGET_BRANCH" || fail
        echo
    fi
elif [ -f "$PROJECT_DIR/pyproject.toml" ] && [ -d "$PROJECT_DIR/src/blab" ]; then
    echo "This is a source checkout without Git metadata."
    echo "Update checks are unavailable, but installation and repair can continue."
    echo
elif [ -e "$PROJECT_DIR" ]; then
    echo "ERROR: The target folder exists but is not a Boundary Lab checkout:"
    echo "  $PROJECT_DIR"
    echo
    echo "Move the folder or place this script inside a Boundary Lab checkout."
    fail
else
    echo "No checkout was found. Boundary Lab will be cloned from the latest"
    echo "$TARGET_BRANCH branch."
    echo
    ensure_git
    git clone --branch "$TARGET_BRANCH" --single-branch "$REPO_URL" "$PROJECT_DIR" || fail
fi

if [ ! -f "$PROJECT_DIR/pyproject.toml" ]; then
    echo "ERROR: The Boundary Lab checkout is incomplete. pyproject.toml is missing."
    fail
fi

cd "$PROJECT_DIR" || fail

ensure_python
echo "Using Python:"
echo "  $PYTHON_CMD"
"$PYTHON_CMD" --version
echo

VENV_PY="$PROJECT_DIR/.venv/bin/python"
BLAB_EXE="$PROJECT_DIR/.venv/bin/blab"

if [ -x "$VENV_PY" ]; then
    if ! python_ok "$VENV_PY"; then
        echo "ERROR: The existing .venv uses Python older than 3.11."
        echo "Remove \"$PROJECT_DIR/.venv\" and run this script again."
        fail
    fi
    echo "Existing Python virtual environment found."
else
    echo "Creating Python virtual environment..."
    "$PYTHON_CMD" -m venv "$PROJECT_DIR/.venv" || fail
fi

echo
echo "Updating pip and installing / repairing Boundary Lab..."
"$VENV_PY" -m pip install --upgrade pip || fail
"$VENV_PY" -m pip install -e ".[gui]" || fail
"$VENV_PY" -m pip check || fail

if [ ! -x "$BLAB_EXE" ]; then
    echo "ERROR: The installation did not create \"$BLAB_EXE\"."
    fail
fi
if ! "$BLAB_EXE" --help >/dev/null 2>&1; then
    echo "ERROR: The Boundary Lab command-line entry point did not start correctly."
    fail
fi

echo
echo "Python application setup completed successfully."
echo

# On macOS only the CPU BEAT Engine applies: CUDA and ROCm need hardware that
# Macs do not have, and larger solves can be offloaded to a solve server.
if ask_yn "Install or update the optional Julia-based BEAT Engine CPU solver"; then
    if ensure_julia; then
        echo
        echo "Installing / updating the BEAT Engine CPU environment..."
        if ! julia --project="$PROJECT_DIR/src/blab/solvers/julia_local" -e "using Pkg; Pkg.instantiate(); Pkg.precompile()"; then
            echo "ERROR: The BEAT Engine CPU environment could not be prepared."
            OPTIONAL_SOLVER_WARNING=1
        fi
    else
        OPTIONAL_SOLVER_WARNING=1
        echo
        echo "WARNING: Optional Julia solver setup did not complete."
        echo "The Boundary Lab application is installed and usable."
        echo "Run this script again when you are ready to retry the optional setup."
        echo
    fi
fi

echo
if ! command -v wine >/dev/null 2>&1; then
    echo "NOTE: Wine was not found. Ath waveguide geometry generation runs the"
    echo "bundled Windows Ath executable through Wine and will be unavailable"
    echo "until Wine is installed:"
    echo "  brew install --cask wine-stable"
    echo "On Apple Silicon, Rosetta 2 is required first:"
    echo "  softwareupdate --install-rosetta"
    echo "Mesh import, solving, and plotting work without Wine."
    echo
fi

LAUNCHER="$PROJECT_DIR/02_start_boundary_lab.command"
if [ ! -f "$LAUNCHER" ]; then
    echo "ERROR: The Boundary Lab launcher is missing:"
    echo "  $LAUNCHER"
    fail
fi

echo "============================================================"
if [ "$OPTIONAL_SOLVER_WARNING" = "1" ]; then
    echo "Boundary Lab is ready; optional solver setup needs attention."
else
    echo "Boundary Lab installation / update completed successfully."
fi
echo "============================================================"
echo
echo "Start Boundary Lab with:"
echo "  $LAUNCHER"
echo
read -r -p "Press Return to close..." _
exit 0
