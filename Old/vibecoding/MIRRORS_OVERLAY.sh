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

    # Capture visible pane (plain text only)
    tmux capture-pane -p -J -t "$CURRENT_PANE" > /tmp/visible.$$

    # Capture hidden pane with ANSI
    tmux capture-pane -p -e -J -t "$HIDDEN_PANE" > /tmp/hidden.$$

    awk '
    NR==FNR {
        visible[NR]=$0
        next
    }
    {
        hidden=$0
        vis=visible[FNR]

        len=length(hidden)
        for(i=1;i<=len;i++){
            h=substr(hidden,i,1)
            v=(i<=length(vis)?substr(vis,i,1):" ")

            if(h!=" " && v==" "){
                printf "\0337\033[%d;%dH%s\0338", FNR, i, h
            }
        }
    }' /tmp/visible.$$ /tmp/hidden.$$ > "$CURRENT_TTY"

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