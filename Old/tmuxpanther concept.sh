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
  # update_char <pane> <row> <col> <char>
  # Writes character at position without affecting the pane's cursor.
  # Row/Col are 0-based.

  local pane="$1"
  local row="$2"
  local col="$3"
  local char="$4"

  tmux send-keys -t "$pane" \
    "$(printf '\033[s\033[%d;%dH%s\033[u' \
      "$((row+1))" "$((col+1))" "$char")"
}

# Logic
target=$(tmux display-message -p '#{pane_id}')
cols=$(tmux display-message -p '#{pane_width}')
rows=$(tmux display-message -p '#{pane_height}')

cmid=$(tmux new-window -d -P -F '#{pane_id}' "cmatrix -b")
tmux resize-pane -t "$cmid" -x "$cols" -y "$rows"

while true; do
  pane=$(tmux capture-pane -p -J -t "$target")
  cm=$(tmux capture-pane -p -e -J -t "$cmid")

  paste <(printf "%s\n" "$pane") <(printf "%s\n" "$cm") |
  awk -v w="$cols" '
  {
    split($0,a,"\t")
    p=a[1]; c=a[2]
    lp=length(p)

    for(i=1;i<=w;i++){
      if(i>lp || substr(p,i,1)==" "){
        ch=substr(c,i,1)
        if(ch!="")
          printf "\0337\033[%d;%dH%s\0338", NR, i, ch
      }
    }
  }' | tmux send-keys -t "$target" -l

  sleep 0.05
done
