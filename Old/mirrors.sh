#!/usr/bin/env bash
set -e

[[ -z "$TMUX" ]] && { echo "Run inside tmux."; exit 1; }
[[ -z "$1" ]] && { echo "Usage: $0 <command>"; exit 1; }

CMD="$*"
WINDOW_NAME="tmuxpanther-$RANDOM"

CURRENT_PANE=$(tmux display-message -p '#{pane_id}')
CURRENT_TTY=$(tmux display-message -p -t "$CURRENT_PANE" '#{pane_tty}')

tmux new-window -d -n "$WINDOW_NAME" "$CMD"
HIDDEN_PANE=$(tmux list-panes -t "$WINDOW_NAME" -F '#{pane_id}')

############################################################
# NEW REQUIRED FUNCTIONS
############################################################

show_spaces() {
  # show_spaces <pane>
  # Prints coordinates of visible space characters in format: (row,col)
  # Row/Col are 0-based.

  local pane="$1"
  tmux capture-pane -p -J -t "$pane" |
  awk '{
      row=NR-1
      for (i=1;i<=length($0);i++) {
          if (substr($0,i,1)==" ")
              printf("(%d,%d)\n", row, i-1)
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

  local line
  line=$(tmux capture-pane -p -e -J -t "$pane" | sed -n "$((row+1))p")

  local i=1
  local visible_col=0
  local style=""
  local ch

  while (( i <= ${#line} )); do
      ch="${line:i-1:1}"

      if [[ "$ch" == $'\033' ]]; then
          seq="$ch"
          ((i++))
          while (( i <= ${#line} )); do
              c="${line:i-1:1}"
              seq+="$c"
              [[ "$c" =~ [A-Za-z] ]] && break
              ((i++))
          done
          style="$seq"
          ((i++))
          continue
      fi

      if (( visible_col == col )); then
          printf "%s%s" "$style" "$ch"
          return 0
      fi

      ((visible_col++))
      ((i++))
  done
}

update_char() {
  # update_char <pane> <row> <col> <char>
  # Writes character at position without affecting the pane's cursor.
  # Row/Col are 0-based.

  local pane="$1"
  local row="$2"
  local col="$3"
  local char="$4"

  local tty
  tty=$(tmux display-message -p -t "$pane" '#{pane_tty}')

  # Convert to 1-based terminal coordinates
  printf "\0337\033[%d;%dH%s\0338" \
      "$((row+1))" "$((col+1))" "$char" > "$tty"
}

############################################################

overlay_loop() {

    declare -A BASE
    declare -A MASK
    declare -A OVERLAY

    capture_base() {
        BASE=()
        MASK=()

        while IFS= read -r coord; do
            coord="${coord#(}"
            coord="${coord%)}"
            IFS=',' read -r r c <<< "$coord"
            MASK[$((r+1)),$((c+1))]=1
        done < <(show_spaces "$CURRENT_PANE")

        tmux capture-pane -p -J -t "$CURRENT_PANE" > /tmp/base.$$
        y=1
        while IFS= read -r line; do
            for ((x=1; x<=${#line}; x++)); do
                BASE[$y,$x]="${line:x-1:1}"
                [[ -z "${MASK[$y,$x]}" ]] && MASK[$y,$x]=0
            done
            ((y++))
        done < /tmp/base.$$
    }

    clear_overlay() {
        for key in "${!OVERLAY[@]}"; do
            IFS=',' read -r y x <<< "$key"
            update_char "$CURRENT_PANE" $((y-1)) $((x-1)) " "
        done
        OVERLAY=()
    }

    subtract_overlay_and_compare() {
        tmux capture-pane -p -J -t "$CURRENT_PANE" > /tmp/current.$$
        y=1
        while IFS= read -r line; do
            for ((x=1; x<=${#line}; x++)); do
                key="$y,$x"
                char="${line:x-1:1}"

                if [[ -n "${OVERLAY[$key]}" ]]; then
                    char=" "
                fi

                if [[ "${BASE[$key]}" != "$char" ]]; then
                    return 1
                fi
            done
            ((y++))
        done < /tmp/current.$$
        return 0
    }

    capture_base

    while true; do

        if subtract_overlay_and_compare; then
            clear_overlay
        else
            clear_overlay
            capture_base
        fi

        tmux capture-pane -p -e -J -t "$HIDDEN_PANE" > /tmp/hidden.$$

        y=1
        while IFS= read -r line; do
            col=1
            i=1
            style=""

            while (( i <= ${#line} )); do
                ch="${line:i-1:1}"

                if [[ "$ch" == $'\033' ]]; then
                    seq="$ch"
                    ((i++))
                    while (( i <= ${#line} )); do
                        c="${line:i-1:1}"
                        seq+="$c"
                        [[ "$c" =~ [A-Za-z] ]] && break
                        ((i++))
                    done
                    style="$seq"
                    ((i++))
                    continue
                fi

                key="$y,$col"

                if [[ "${MASK[$key]}" == 1 && "$ch" != " " ]]; then
                    update_char "$CURRENT_PANE" $((y-1)) $((col-1)) "${style}${ch}"
                    OVERLAY[$key]=1
                fi

                ((col++))
                ((i++))
            done
            ((y++))
        done < /tmp/hidden.$$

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