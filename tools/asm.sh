#!/bin/sh
# quick rebuild of the program only, as a test build; the data in gen must be up to date.
# asm.sh [LEVEL] [NAME]   -> build/NAME.prg (test.py --prog NAME). TASS64: where 64tass is, if not in the PATH
cd "$(dirname "$0")/.." && n=${2:-ddm65} && "${TASS64:-64tass}" -q -C -B -D TEST=1 -D TRYLEVEL=${1:-0} --vice-labels -l build/$n.lbl -L build/$n.lst -o build/$n.prg src/main.asm
