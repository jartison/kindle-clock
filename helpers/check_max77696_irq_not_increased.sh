#!/bin/sh

get_irq_state() {
    awk '
        /max77696-onkey_press/ {
            line = $0
            sub(/^[^:]*:[[:space:]]*/, "", line)
            split(line, fields, /[[:space:]]+/)
            press_count = fields[1]
            press_lines++
        }

        /max77696-onkey_rel/ {
            line = $0
            sub(/^[^:]*:[[:space:]]*/, "", line)
            split(line, fields, /[[:space:]]+/)
            rel_count = fields[1]
            rel_lines++
        }

        END {
            if (press_lines != 1 || rel_lines != 1 ||
                press_count !~ /^[0-9]+$/ ||
                rel_count !~ /^[0-9]+$/) {
                exit 1
            }

            printf "%s,%s\n", press_count, rel_count
        }
    ' /proc/interrupts
}

main() {
    local prev_state
    local prev_press_count
    local prev_rel_count
    local state
    local press_count
    local rel_count

    prev_state="$1"

    if ! state=$(get_irq_state); then
        state=""
        return 1
    fi

    press_count=${state%%,*}
    rel_count=${state#*,}

    if [ -n "$prev_state" ]; then
        prev_press_count=${prev_state%%,*}
        prev_rel_count=${prev_state#*,}

        if [ "$press_count" -gt "$prev_press_count" ] || [ "$rel_count" -gt "$prev_rel_count" ]; then
            printf "%s\n" "$state"
            return 2
        fi
    fi

    printf "%s\n" "$state"
    return 0
}

main "$@"
exit $?
