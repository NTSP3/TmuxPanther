#!/usr/bin/env bash

# Functions
show_spaces() {
  # show_spaces <pane>
  # Prints coordinates of visible space characters in format: (row,col)
  # Row/Col are 0-based.
  #
  # Example:
  #   show_spaces %3
  #   show_spaces my-window.1

  local pane="$1"

  tmux capture-pane -p -J -e -t "$pane" \
    | awk -v w="$(tmux display-message -p -t "$pane" '#{pane_width}')" '
      {
        l = length($0)
        for (i = 1; i <= w; i++) {
          if (i > l || substr($0, i, 1) == " ")
            printf "(%d,%d)\n", NR-1, i-1
        }
      }'
}

get_char() {
  # get_char <pane> <row> <col>
  # Returns the character (with ANSI color codes preserved)
  # Row/Col are 0-based.

  local pane="$1"
  local row="$2"
  local col="$3"

  tmux capture-pane -p -e -t "$pane" -S "$row" -E "$row" \
    | awk -v c="$col" '
      {
        if (length($0) > c)
          print substr($0, c+1, 1)
      }'
}

update_char() {
  local pane="$1"
  local row="$2"
  local col="$3"
  local char="$4"

  local tty
  tty=$(tmux display-message -p -t "$pane" '#{pane_tty}')

  # Generate terminfo sequences for tmux's terminal type
  {
    tput sc
    tput cup "$row" "$col"
    printf '%s' "$char"
    tput rc
  } > "$tty"
}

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

# For each space in current pane
while true; do
    show_spaces "$CURRENT_PANE" | while read coord; do
        row=$(echo "$coord" | cut -d',' -f1 | tr -d '(')
        col=$(echo "$coord" | cut -d',' -f2 | tr -d ')')

        char=$(get_char "$HIDDEN_PANE" "$row" "$col")

        if [[ -n "$char" ]]; then
            update_char "$CURRENT_PANE" "$row" "$col" "$char"
        fi
    done
    sleep 0.05
done