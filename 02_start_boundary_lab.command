#!/bin/bash
# Boundary Lab launcher for macOS. Double-clickable from Finder; mirrors
# 02_start_boundary_lab.bat. No GPU selection: on macOS the selectable
# solve backends are BEAT Engine (CPU) and Server.
set -u

BASE_DIR="$(cd "$(dirname "$0")" && pwd)"

echo "============================================================"
echo "Boundary Lab launcher"
echo "============================================================"
echo

if [ -f "$BASE_DIR/pyproject.toml" ] && [ -d "$BASE_DIR/src/blab" ]; then
    PROJECT_DIR="$BASE_DIR"
elif [ -f "$BASE_DIR/boundary-lab/pyproject.toml" ] && [ -d "$BASE_DIR/boundary-lab/src/blab" ]; then
    PROJECT_DIR="$BASE_DIR/boundary-lab"
else
    echo "ERROR: Could not find the Boundary Lab project folder."
    echo "Place this launcher inside the repository or directly above it."
    echo
    read -r -p "Press Return to close..." _
    exit 1
fi

cd "$PROJECT_DIR" || exit 1

echo "Using Boundary Lab project folder:"
echo "  $PROJECT_DIR"
echo

BLAB_EXE="$PROJECT_DIR/.venv/bin/blab"
if [ ! -x "$BLAB_EXE" ]; then
    echo "ERROR: Boundary Lab is not installed in this checkout."
    echo "Run 01_install_update_boundary-lab.command first."
    echo
    read -r -p "Press Return to close..." _
    exit 1
fi

echo "Starting Boundary Lab..."
"$BLAB_EXE" gui
STATUS=$?
if [ "$STATUS" -ne 0 ]; then
    echo
    echo "Boundary Lab exited with status $STATUS."
    read -r -p "Press Return to close..." _
fi
exit "$STATUS"
