#!/usr/bin/env bash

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
  # update_char <pane> <row> <col> <char>
  # Writes character at position without affecting cursor.
  # Uses literal mode so escape sequences are respected.

  local pane="$1"
  local row="$2"
  local col="$3"
  local char="$4"

  tmux send-keys -t "$pane" -l \
    "$(printf '\033[s\033[%d;%dH%s\033[u' \
      "$((row+1))" "$((col+1))" "$char")"
}

# Requires: show_spaces, get_char, update_char

tmuxpanther() {

  local program="$*"
  [[ -z "$program" ]] && {
    echo "Usage: tmuxpanther <program>"
    return 1
  }

  local main_pane
  main_pane="$(tmux display-message -p '#{pane_id}')"

  # Create hidden window (never shown)
  local hidden_win hidden_pane
  hidden_win="$(tmux new-window -d -P -F '#{window_id}' "$program")"
  hidden_pane="$(tmux list-panes -t "$hidden_win" -F '#{pane_id}')"

  cleanup() {
    tmux kill-window -t "$hidden_win" 2>/dev/null
    exit
  }
  trap cleanup INT TERM

  while :; do

    local width height
    width="$(tmux display-message -p -t "$main_pane" '#{pane_width}')"
    height="$(tmux display-message -p -t "$main_pane" '#{pane_height}')"

    # Capture both once
    main_buf="$(tmux capture-pane -p -J -e -t "$main_pane")"
    hidden_buf="$(tmux capture-pane -p -J -e -t "$hidden_pane")"

    # Compose overlay entirely in awk
    overlay="$(
      awk -v w="$width" '
        NR==FNR { main[NR]=$0; next }
        { hidden[NR]=$0 }
        END {
          for (r=1; r<=length(main); r++) {

            m = main[r]
            h = hidden[r]

            for (c=1; c<=w; c++) {

              mc = (c<=length(m)) ? substr(m,c,1) : " "
              hc = (c<=length(h)) ? substr(h,c,1) : " "

              if (mc==" " && hc!=" ") {
                printf "\033[%d;%dH%s", r, c, hc
              }
            }
          }
        }
      ' <(printf "%s\n" "$main_buf") <(printf "%s\n" "$hidden_buf")
    )"

    # Inject raw ANSI directly into pane (NOT send-keys)
    [[ -n "$overlay" ]] && \
      printf "%b" "$overlay" | tmux display-message -I -t "$main_pane"

    sleep 0.03
  done
}

tmuxpanther "$@"