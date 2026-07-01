#!/usr/bin/env bash
# TorchCode local launcher — activates venv, syncs templates/solutions
# into ./notebooks/, then launches JupyterLab.
#
# Usage:
#   ./run.sh                # start on 127.0.0.1:8888
#   PORT=8899 ./run.sh      # override port
#   ./run.sh --reset        # overwrite templates in notebooks/ (nukes WIP)
#   ./run.sh --host         # bind 0.0.0.0 (access from LAN / port-forward)

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$REPO_DIR"

VENV="${VENV:-$HOME/.venvs/torch-code-study}"
if [[ ! -f "$VENV/bin/activate" ]]; then
    echo "ERROR: venv not found at $VENV" >&2
    echo "  Recreate with: python3 -m venv --system-site-packages $VENV && \\" >&2
    echo "                 source $VENV/bin/activate && \\" >&2
    echo "                 pip install 'jupyterlab>=4.0' && pip install -e $REPO_DIR" >&2
    exit 1
fi
# shellcheck disable=SC1091
source "$VENV/bin/activate"

KERNEL_NAME="torch-code-study"
KERNEL_DISPLAY="Python (torch-code-study)"

if ! jupyter kernelspec list 2>/dev/null | grep -q "^  $KERNEL_NAME "; then
    echo "Registering Jupyter kernel: $KERNEL_NAME"
    python -m ipykernel install --user \
        --name "$KERNEL_NAME" \
        --display-name "$KERNEL_DISPLAY" >/dev/null
fi

RESET=0
BIND_IP="127.0.0.1"
for arg in "$@"; do
    case "$arg" in
        --reset) RESET=1 ;;
        --host)  BIND_IP="0.0.0.0" ;;
        -h|--help)
            sed -n '2,10p' "$0"
            exit 0
            ;;
        *)
            echo "Unknown arg: $arg" >&2
            exit 2
            ;;
    esac
done

NOTEBOOKS_DIR="$REPO_DIR/notebooks"
mkdir -p "$NOTEBOOKS_DIR"

echo "Syncing templates -> notebooks/ (reset=$RESET)"
for f in templates/*.ipynb; do
    [[ -f "$f" ]] || continue
    name="$(basename "$f")"
    dest="$NOTEBOOKS_DIR/$name"
    if [[ "$RESET" -eq 1 || ! -f "$dest" ]]; then
        cp -f "$f" "$dest"
    fi
done

echo "Syncing solutions -> notebooks/ (always overwrite)"
for f in solutions/*.ipynb; do
    [[ -f "$f" ]] || continue
    cp -f "$f" "$NOTEBOOKS_DIR/$(basename "$f")"
done

echo "Rewriting notebook kernelspec -> $KERNEL_NAME"
python - <<PY
import json, sys
from pathlib import Path
target_name = "$KERNEL_NAME"
target_disp = "$KERNEL_DISPLAY"
count = 0
for p in Path("$NOTEBOOKS_DIR").glob("*.ipynb"):
    with p.open() as f:
        nb = json.load(f)
    ks = nb.setdefault("metadata", {}).setdefault("kernelspec", {})
    if ks.get("name") != target_name:
        ks["name"] = target_name
        ks["display_name"] = target_disp
        ks["language"] = "python"
        with p.open("w") as f:
            json.dump(nb, f, indent=1, ensure_ascii=False)
            f.write("\n")
        count += 1
print(f"  patched {count} notebook(s)")
PY

PORT="${PORT:-8888}"
echo "Launching JupyterLab at http://$BIND_IP:$PORT (progress -> data/progress.json)"
exec jupyter lab \
    --ip="$BIND_IP" \
    --port="$PORT" \
    --no-browser \
    --ServerApp.token='' \
    --ServerApp.password='' \
    --ServerApp.disable_check_xsrf=True \
    --MultiKernelManager.default_kernel_name="$KERNEL_NAME" \
    --LabApp.default_url='/lab/tree/00_welcome.ipynb' \
    --notebook-dir="$NOTEBOOKS_DIR"
