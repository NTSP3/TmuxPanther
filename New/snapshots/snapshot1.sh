#!/usr/bin/env bash

# ---[ Logic ]--- #
# Check if running in TMUX
if [[ -z "$TMUX" ]]; then
    echo "This script must be run inside tmux."
    exit 1
fi

# Session initialization
SESSION=$(tmux display-message -p '#{session_name}')
WINDOW_NAME="tmuxpanther-$1"
CMD="$1"

# Check if window already exists
if tmux list-windows -F '#{window_name}' | grep -qx "$WINDOW_NAME"; then
    read -p "Window '$WINDOW_NAME' exists. Kill it? (y/N): " confirm
    [[ "$confirm" =~ ^[Yy]$ ]] || exit 1
    tmux kill-window -t "$WINDOW_NAME"
fi

# Create window and switch to it
tmux new-window -d -n "$WINDOW_NAME" "$CMD"

# Print the characters from the 2nd window
# Get current pane (the visible one)
CURRENT_PANE=$(tmux display-message -p '#{pane_id}')

# Get pane from new window
HIDDEN_PANE=$(tmux list-panes -t "$WINDOW_NAME" -F '#{pane_id}')

# Small delay to allow command to draw
sleep 0.2

# Keep printing the terminal stuff
# Capture overlay ONCE
OVERLAY_CONTENT=$(tmux capture-pane -e -p -t "$CURRENT_PANE")

CURRENT_TTY=$(tmux display-message -p -t "$CURRENT_PANE" '#{pane_tty}')

PREV_SIZE=""

while true; do
    SIZE=$(tmux display-message -p -t "$CURRENT_PANE" '#{pane_width}x#{pane_height}')

    if [[ "$SIZE" != "$PREV_SIZE" ]]; then
        WIDTH=${SIZE%x*}
        HEIGHT=${SIZE#*x}
        tmux resize-pane -t "$HIDDEN_PANE" -x "$WIDTH" -y "$HEIGHT" 2>/dev/null
        PREV_SIZE="$SIZE"
    fi

    # Capture hidden pane only
    HIDDEN_CONTENT=$(tmux capture-pane -e -p -t "$HIDDEN_PANE")

    {
        printf '\0337'          # save cursor
        printf '\033[H'         # go home (NO CLEAR)
        printf "%s" "$HIDDEN_CONTENT"
        printf '\033[H'
        printf "%s" "$OVERLAY_CONTENT"
        printf '\0338'          # restore cursor
    } > "$CURRENT_TTY"

    sleep 0.016   # ~60 FPS
done