#!/usr/bin/env bash
set -euo pipefail

if [[ -z "${TMUX:-}" ]]; then
    echo "Run inside tmux."
    exit 1
fi

CMD="${1:-}"
if [[ -z "$CMD" ]]; then
    echo "Usage: $0 <command>"
    exit 1
fi

ORIGINAL_PANE=$(tmux display-message -p '#{pane_id}')
ORIGINAL_TTY=$(tmux display-message -p '#{pane_tty}')

HIDDEN_WIN="overlay-hidden-$RANDOM"
VIEWER_WIN="overlay-viewer-$RANDOM"

# Hidden command window
tmux new-window -d -n "$HIDDEN_WIN" "$CMD"
HIDDEN_PANE=$(tmux list-panes -t "$HIDDEN_WIN" -F '#{pane_id}')

sleep 0.1

# Dummy viewer (no shell prompt, no job control)
tmux new-window -n "$VIEWER_WIN" "stty -echo -icanon min 1 time 0; cat"
VIEWER_PANE=$(tmux display-message -p '#{pane_id}')
VIEWER_TTY=$(tmux display-message -p '#{pane_tty}')

tmux select-window -t "$VIEWER_WIN"

# Use alternate screen to reduce flicker
printf '\033[?1049h' > "$VIEWER_TTY"

resize_all() {
    SIZE=$(tmux display-message -p -t "$VIEWER_PANE" '#{pane_width}x#{pane_height}')
    WIDTH=${SIZE%x*}
    HEIGHT=${SIZE#*x}
    tmux resize-pane -t "$HIDDEN_PANE" -x "$WIDTH" -y "$HEIGHT" 2>/dev/null || true
    tmux resize-pane -t "$ORIGINAL_PANE" -x "$WIDTH" -y "$HEIGHT" 2>/dev/null || true
}

resize_all
PREV_SIZE=""

# Input forwarder (raw byte forwarding)
{
    while IFS= read -rsn1 key; do
        tmux send-keys -t "$ORIGINAL_PANE" "$key"
    done
} < "$VIEWER_TTY" &

# Render loop
while true; do
    SIZE=$(tmux display-message -p -t "$VIEWER_PANE" '#{pane_width}x#{pane_height}')
    if [[ "$SIZE" != "$PREV_SIZE" ]]; then
        resize_all
        PREV_SIZE="$SIZE"
    fi

    HIDDEN_CONTENT=$(tmux capture-pane -e -p -t "$HIDDEN_PANE")
    ORIGINAL_CONTENT=$(tmux capture-pane -e -p -t "$ORIGINAL_PANE")

    printf -v FRAME '\033[?25l\033[H%s\033[H%s\033[?25h' \
        "$HIDDEN_CONTENT" \
        "$ORIGINAL_CONTENT"
    printf "%s" "$FRAME" > "$VIEWER_TTY"

    #sleep 0.05
done