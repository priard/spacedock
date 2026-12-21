#!/bin/bash
# Keep the empty-wallpaper path cheap. The helper owns all cache I/O.
[[ -e $HOME/.local/state/omarchy/current/background ]] || exit 0
exec /usr/bin/python3 -BIS "$(/usr/bin/dirname -- "$0")/backdrop.py" "$@"
