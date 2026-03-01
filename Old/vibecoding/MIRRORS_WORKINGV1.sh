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

    tmux capture-pane -p -J -t "$CURRENT_PANE" > /tmp/visible.$$
    tmux capture-pane -p -e -J -t "$HIDDEN_PANE" > /tmp/hidden.$$

    awk -v tty="$CURRENT_TTY" '
    NR==FNR {
        visible[FNR]=$0
        next
    }

    {
        line = $0
        vis  = visible[FNR]

        col = 1
        i = 1

        while (i <= length(line)) {

            ch = substr(line, i, 1)

            # ANSI sequence
            if (ch == "\033") {
                seq = ch
                i++
                while (i <= length(line)) {
                    c = substr(line, i, 1)
                    seq = seq c
                    if (c ~ /[A-Za-z]/) break
                    i++
                }
                printf "%s", seq > tty
                i++
                continue
            }

            vis_char = (col <= length(vis) ? substr(vis, col, 1) : " ")

            if (ch != " " && vis_char == " ") {
                printf "\0337\033[%d;%dH%s\0338", FNR, col, ch > tty
            }

            col++
            i++
        }
    }
    ' /tmp/visible.$$ /tmp/hidden.$$

    sleep 0.05
  done
}

overlay_loop &
PID=$!

cleanup() {
  kill "$PID" 2>/dev/null || true
  tmux kill-window -t "$WINDOW_NAME" 2>/dev/null || true
  rm -f /tmp/visible.$$ /tmp/hidden.$$
}
trap cleanup EXIT INT TERM

wait