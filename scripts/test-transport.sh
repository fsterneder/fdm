#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
transport_binary="$(mktemp -t fdm-transport.XXXXXX)"
trap 'rm -f "$transport_binary"' EXIT
case "${1:-}" in
  "") flags=(-O1) ;;
  thread|address,undefined) flags=(-O1 -g -fno-omit-frame-pointer "-fsanitize=$1" -fno-sanitize-recover=all) ;;
  *) echo "Usage: $0 [thread|address,undefined]" >&2; exit 2 ;;
esac
"${CC:-cc}" "${flags[@]}" -std=c11 -Wall -Wextra -Werror \
  -I Sources/RealtimeAudio/include \
  Sources/RealtimeAudio/RealtimeAudio.c Tests/RealtimeAudioTests/transport_test.c \
  -lm -pthread -o "$transport_binary"
"$transport_binary"

