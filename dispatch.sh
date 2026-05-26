#!/bin/sh
set -eu
. "${VENV}/bin/activate"
if [ x"${1:-}" = xstarred ]; then
    shift
    exec python -m starred.starred "$@"
fi
exec "$@"
