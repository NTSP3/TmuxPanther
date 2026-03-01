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

sleep 0.3

overlay_loop() {

    declare -A BASE
    declare -A MASK
    declare -A OVERLAY

    capture_base() {
        tmux capture-pane -p -J -t "$CURRENT_PANE" > /tmp/base.$$
        y=1
        while IFS= read -r line; do
            for ((x=1; x<=${#line}; x++)); do
                char="${line:x-1:1}"
                BASE[$y,$x]="$char"
                if [[ "$char" == " " ]]; then
                    MASK[$y,$x]=1
                else
                    MASK[$y,$x]=0
                fi
            done
            ((y++))
        done < /tmp/base.$$
    }

    clear_overlay() {
        for key in "${!OVERLAY[@]}"; do
            IFS=',' read -r y x <<< "$key"
            printf "\0337\033[%d;%dH \0338" "$y" "$x" > "$CURRENT_TTY"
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
            BASE=()
            MASK=()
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
                    printf "\0337\033[%d;%dH%s%s\0338" \
                        "$y" "$col" "$style" "$ch" > "$CURRENT_TTY"
                    OVERLAY[$key]=1
                fi

                ((col++))
                ((i++))
            done
            ((y++))
        done < /tmp/hidden.$$

        sleep 0.02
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