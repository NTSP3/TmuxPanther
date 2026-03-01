#!/usr/bin/env bash

set -e

if [[ -z "$TMUX" ]]; then
  echo "Run inside tmux."
  exit 1
fi

if [[ -z "$1" ]]; then
  echo "Usage: $0 <command>"
  exit 1
fi

CMD="$*"
WINDOW_NAME="tmuxpanther-$RANDOM"

CURRENT_PANE=$(tmux display-message -p '#{pane_id}')
CURRENT_TTY=$(tmux display-message -p -t "$CURRENT_PANE" '#{pane_tty}')

tmux new-window -d -n "$WINDOW_NAME" "$CMD"
HIDDEN_PANE=$(tmux list-panes -t "$WINDOW_NAME" -F '#{pane_id}')

sleep 0.3

overlay_loop() {
  while true; do
    tmux capture-pane -p -e -J -t "$HIDDEN_PANE" \
    | awk '
      {
        if ($0 ~ /[^[:space:]]/) {
          printf "\0337\033[%d;1H%s\0338", NR, $0
        }
      }' \
    > "$CURRENT_TTY"

    sleep 0.05
  done
}

overlay_loop &
PID=$!

cleanup() {
  kill "$PID" 2>/dev/null || true
  tmux kill-window -t "$WINDOW_NAME" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

wait