#!/bin/sh

capture() {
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

evaluate() {
    local before_snapshot
    local before_press_count
    local before_rel_count
    local after_snapshot
    local after_press_count
    local after_rel_count

    before_snapshot="$1"
    after_snapshot="$2"

    before_press_count=${before_snapshot%%,*}
    before_rel_count=${before_snapshot#*,}

    after_press_count=${after_snapshot%%,*}
    after_rel_count=${after_snapshot#*,}

    if [ "$after_press_count" -gt "$before_press_count" ] || [ "$after_rel_count" -gt "$before_rel_count" ]; then
        printf "%s\n" "0"
    else
        printf "%s\n" "1"
    fi

    return 0
}

main() {
    case "$1" in
        capture)
            capture
            ;;

        evaluate)
            evaluate "$2" "$3"
            ;;

        *)
            return 1
            ;;
    esac
}

main "$@"
exit $?