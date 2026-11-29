#!/bin/sh

# ==========================================
# Kindle Clock - Prototype v0.0.1
# Kindle 7 / WP63GW
# ==========================================

KINDLE_CLOCK_HOME=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
DELIMITER=","
MAPPING="="
NEWLINE="
"

log() {
    local level
    local message

    level="$1"
    shift
    message="$*"

    printf '[%s] [%s] %s\n' \
        "$(TZ="$TIMEZONE" date '+%Y-%m-%d %H:%M:%S')" \
        "$level" "$message" >&2
}

debug() {
    [ "$VERBOSE" -eq 1 ] || return 0

    log DEBUG "$@"
}

info() {
    log INFO "$@"
}

warning() {
    log WARNING "$@"
}

error() {
    log ERROR "$@"
}

critical() {
    log CRITICAL "$@"
}

is_integer() {
    local value

    value="$1"

    case "$value" in
        -*)
            value="${value#-}"
            ;;
    esac

    case "$value" in
        ""|*[!0-9]*)
            error "Invalid integer: $1."
            return 1
            ;;
    esac

    return 0
}

is_less_than_or_equal() {
    local value
    local limit

    value="$1"
    limit="$2"

    if [ "$value" -gt "$limit" ]; then
        error "Value must be less than or equal to $limit: $value."
        return 1
    fi

    return 0
}

is_greater_than_or_equal() {
    local value
    local limit

    value="$1"
    limit="$2"

    if [ "$value" -lt "$limit" ]; then
        error "Value must be greater than or equal to $limit: $value."
        return 1
    fi

    return 0
}

is_enum() {
    local value
    local option

    value="$1"
    shift

    for option in "$@"; do
        if [ "$value" = "$option" ]; then
            return 0
        fi
    done

    error "Invalid value: $value."
    return 1
}

is_boolean() {
    is_enum "$1" 0 1
}

is_nonempty() {
    local value

    value="$1"

    if [ -z "$value" ]; then
        error "Value must not be empty."
        return 1
    fi

    return 0
}

is_file() {
    local value

    value="$1"

    if [ ! -f "$value" ]; then
        error "File does not exist or is not a regular file: $value."
        return 1
    fi

    return 0
}

get_screen_size() {
    fbset -s | awk '/geometry/ {printf "%s,%s\n", $2, $3; exit}'
}

get_rtc_wakealarm() {
    local rtc_wakealarm
    local rtc_dir
    local wakeup_file
    local wakeup_state

    rtc_wakealarm=""

    for rtc_dir in /sys/class/rtc/rtc*; do
        [ -d "$rtc_dir" ] || continue

        if [ -e "$rtc_dir/wakealarm" ]; then

            wakeup_file="$rtc_dir/device/power/wakeup"
            wakeup_state="unknown"

            if [ -r "$wakeup_file" ]; then
                wakeup_state=$(cat "$wakeup_file")
            fi

            debug "RTC: $rtc_dir wakeup=$wakeup_state"

            if [ "$wakeup_state" = "enabled" ]; then
                rtc_wakealarm="$rtc_dir/wakealarm"
                break
            fi
        fi
    done

    printf '%s\n' "$rtc_wakealarm"
    return 0
}

get_translations() {
    local translations_file

    translations_file="$KINDLE_CLOCK_HOME/languages/$LANGUAGE.txt"

    if ! cat "$translations_file"; then
        error "Failed to read $translations_file"
        return 1
    fi

    return 0
}

get_wttr_language() {
    local wttr_languages_file

    wttr_languages_file="$KINDLE_CLOCK_HOME/config/wttr-languages.txt"

    awk -F= -v key="$LANGUAGE" '
        $1 == key {
            sub(/^[^=]*=/, "")
            print
            exit
        }
    ' "$wttr_languages_file"
}

get_prevent_screensaver() {
    lipc-get-prop com.lab126.powerd preventScreenSaver
}

set_prevent_screensaver() {
    lipc-set-prop com.lab126.powerd preventScreenSaver "$1"
}

get_wireless_enable() {
    lipc-get-prop com.lab126.cmd wirelessEnable
}

set_wireless_enable() {
    lipc-set-prop com.lab126.cmd wirelessEnable "$1"
}

get_battery_level() {
    lipc-get-prop com.lab126.powerd battLevel
}

get_is_charging() {
    lipc-get-prop com.lab126.powerd isCharging
}

get_epdc_mode() {
    lipc-get-prop com.lab126.winmgr epdcMode
}

update_time() {
    ntpdate -s "$NTP_SERVER"
}

update_weather() {
    local url
    local weather

    url="https://wttr.in/$WEATHER_LOCATION?format=%C$DELIMITER%t"

    if [ -n "$WEATHER_LANGUAGE" ]; then
        url="$url&lang=$WEATHER_LANGUAGE"
    fi

    if ! weather=$(curl -s -f -m "$WEATHER_UPDATE_TIMEOUT" "$url"); then
        error "Failed to get weather."
        return 1
    fi

    WEATHER="$weather"

    return 0
}

ensure_wireless_connection() {
    local reconnect_count
    local connect_at
    local current
    local cm_state

    debug "Ensuring wireless connection (max reconnects: $WIRELESS_RECONNECT_COUNT, connect timeout: $WIRELESS_CONNECT_TIMEOUT)."

    reconnect_count=0

    while :; do
        connect_at=$(date +%s)

        while :; do
            if ! cm_state=$(lipc-get-prop com.lab126.wifid cmState 2>/dev/null); then
                warning "Failed to get prop: cmState. Using UNKNOWN."
                cm_state="UNKNOWN"
            fi

            debug "cm_state=$cm_state"

            if [ "$cm_state" = "CONNECTED" ]; then
                return 0
            fi

            current=$(date +%s)

            if [ "$((current - connect_at))" -ge "$WIRELESS_CONNECT_TIMEOUT" ]; then
                break
            fi

            sleep 1
        done

        if [ "$cm_state" != "PENDING" ]; then
            break
        fi

        if [ "$reconnect_count" -ge "$WIRELESS_RECONNECT_COUNT" ]; then
            break
        fi

        reconnect_count=$((reconnect_count + 1))

        debug "Reconnect attempt: $reconnect_count/$WIRELESS_RECONNECT_COUNT"

        if ! wpa_cli -i wlan0 reconnect >/dev/null 2>&1; then
            warning "Failed to reconnect to wireless."
        fi

    done

    error "Wireless connection not established."
    return 1
}

run_network_tasks() {
    local current
    local time_update_elapsed
    local time_update_due
    local time_update_needed
    local weather_update_elapsed
    local weather_update_due
    local weather_update_needed

    current=$(date +%s)

    time_update_elapsed=$((current - TIME_UPDATE_AT))
    weather_update_elapsed=$((current - WEATHER_UPDATE_AT))

    # debug "Time update interval: $TIME_UPDATE_INTERVAL. Elapsed: $time_update_elapsed."
    # debug "Weather update interval: $WEATHER_UPDATE_INTERVAL. Elapsed: $weather_update_elapsed."

    time_update_due=$((time_update_elapsed >= TIME_UPDATE_INTERVAL))
    weather_update_due=$((weather_update_elapsed >= WEATHER_UPDATE_INTERVAL))

    # debug "Enable time update: $ENABLE_TIME_UPDATE. Time update due: $time_update_due."
    # debug "Enable weather: $ENABLE_WEATHER. Weather update due: $weather_update_due."

    time_update_needed=$((ENABLE_TIME_UPDATE && time_update_due))
    weather_update_needed=$((ENABLE_WEATHER && weather_update_due))

    # debug "Time update needed: $time_update_needed. Weather update needed: $weather_update_needed."

    if [ "$time_update_needed" -eq 1 ] || [ "$weather_update_needed" -eq 1 ]; then 
        if [ "$time_update_needed" -eq 1 ]; then
            TIME_UPDATE_AT="$current"
        fi

        if [ "$weather_update_needed" -eq 1 ]; then
            WEATHER_UPDATE_AT="$current"
        fi

        if ! set_wireless_enable "1"; then
            error "Failed to set wireless enable: 1"
            return 1
        fi

        if ensure_wireless_connection; then
            if [ "$time_update_needed" -eq 1 ]; then
                debug "Time updating."
                if update_time; then
                    debug "Time updated."
                    SKIP_SUSPEND=1
                else
                    warning "Failed to update time."
                fi
            fi

            if [ "$weather_update_needed" -eq 1 ]; then
                debug "Weather updating."
                if update_weather; then
                    debug "Weather updated."
                    SKIP_SUSPEND=1
                else
                    warning "Failed to update weather."
                fi
            fi
        else
            warning "Failed to ensure wireless connection."
        fi

        if [ "$KEEP_WIRELESS_ENABLED" -ne 1 ]; then
            if ! set_wireless_enable "0"; then
                warning "Failed to set wireless enable: 0"
            fi
        fi
    fi

    return 0
}

to_weekday_key() {
    case "$1" in
        "0") printf '%s\n' "SUNDAY" ;;
        "1") printf '%s\n' "MONDAY" ;;
        "2") printf '%s\n' "TUESDAY" ;;
        "3") printf '%s\n' "WEDNESDAY" ;;
        "4") printf '%s\n' "THURSDAY" ;;
        "5") printf '%s\n' "FRIDAY" ;;
        "6") printf '%s\n' "SATURDAY" ;;
        *) return 1 ;;
    esac
}

get_value() {
    local items
    local key
    local default_value
    local item
    local _key
    local _value

    items="$1"
    key="$2"
    default_value="$3"

    while [ -n "$items" ]; do
        case "$items" in
            *"$NEWLINE"*)
                item="${items%%"$NEWLINE"*}"
                items="${items#*"$NEWLINE"}"
                ;;
            *)
                item="$items"
                items=""
                ;;
        esac

        case "$item" in
            *"$MAPPING"*)
                _key="${item%%"$MAPPING"*}"
                _value="${item#*"$MAPPING"}"
                ;;
            *)
                _key="$item"
                _value=""
                ;;
        esac

        if [ "$_key" = "$key" ]; then
            printf '%s\n' "$_value"
            return 0
        fi
    done

    printf '%s\n' "$default_value"
    return 0
}

translate() {
    get_value "$TRANSLATIONS" "$1" "$1"
}

get_hash() {
    local data

    data=""

    for arg in "$@"; do
        data="${data},${arg}"
    done

    printf '%s' "$data" | md5sum | cut -d ' ' -f 1
}

fbink() {
    "$KINDLE_CLOCK_HOME/bin/fbink" "$@" >/dev/null 2>&1
}

render() {
    if ! fbink -b "$@"; then
        error "Failed to update framebuffer."
        return 1
    fi

    DIRTY=1

    return 0
}

present() {
    local epdc_mode
    local flash_option
    local nightmode_option

    if [ "$DIRTY" -ne 1 ]; then
        debug "Not dirty. Skip fresh."
        return 0
    fi

    flash_option=""

    if [ $((REFRESH_COUNT % FLASH_INTERVAL)) -eq 0 ]; then
        flash_option="-f"
    fi

    nightmode_option=""

    case "$DISPLAY_MODE" in
        "light")
            ;;
        "dark")
            nightmode_option="-H"
            ;;
        "system")
            if ! epdc_mode=$(get_epdc_mode); then
                warning "Failed to get epdc mode."
            elif [ "$epdc_mode" = "Y8INV" ]; then
                nightmode_option="-H"
            fi
            ;;
    esac

    # debug "flash_option=$flash_option, nightmode_option=$nightmode_option"

    if ! fbink $flash_option $nightmode_option -w -s; then
        error "Failed to refresh screen from framebuffer."
        return 1
    fi

    DIRTY=0
    REFRESH_COUNT=$((REFRESH_COUNT + 1))

    return 0
}

before_update() {
    :
}

update() {
    local render_hash
    local render_status
    local is_charging
    local battery_level
    local battery_image
    local hour_format
    local time
    local hour
    local minute
    local weekday
    local day
    local weather_condition
    local temperature
    local info
    local status_size
    local main_size
    local secondary_size
    local status_image_size_max
    local status_image_size
    local status_font_size_max
    local status_font_size
    local main_font_size_max
    local main_font_size
    local secondary_font_size_max
    local secondary_font_size
    local battery_image_x
    local battery_image_y

    # 1. Prepare data
    render_hash=""

    if [ "$SHOW_BATTERY" -eq 1 ]; then
        if ! is_charging=$(get_is_charging); then
            warning "Failed to get is_charging."
            is_charging=""
        fi

        if ! battery_level=$(get_battery_level); then
            warning "Failed to get battery level."
            battery_level=""
        fi

        debug "is_charging=$is_charging, battery_level=$battery_level"
        render_hash=$(get_hash "$render_hash" "$is_charging" "$battery_level")
    fi

    if [ "$USE_24_HOUR" -eq 1 ]; then
        hour_format='%H'
    else
        hour_format='%I'
    fi

    time=$(TZ="$TIMEZONE" date "+$hour_format,%M,%w,%-d")

    hour="${time%%"$DELIMITER"*}"
    time="${time#*"$DELIMITER"}"

    minute="${time%%"$DELIMITER"*}"
    time="${time#*"$DELIMITER"}"

    weekday="${time%%"$DELIMITER"*}"
    day="${time#*"$DELIMITER"}"

    debug "hour=$hour, minute=$minute, weekday=$weekday, day=$day"
    render_hash=$(get_hash "$render_hash" "$hour" "$minute" "$weekday" "$day")

    if [ "$ENABLE_WEATHER" -eq 1 ]; then
        weather_condition="${WEATHER%%"$DELIMITER"*}"
        temperature="${WEATHER#*"$DELIMITER"}"

        debug "weather_condition=$weather_condition, temperature=$temperature"
        render_hash=$(get_hash "$render_hash" "$weather_condition" "$temperature")
    fi

    # debug "Render hash: old=$RENDER_HASH, new=$render_hash"
    if [ "$render_hash" = "$RENDER_HASH" ]; then
        return 0
    fi

    # 2. Process data
    if [ "$SHOW_BATTERY" -eq 1 ]; then
        battery_image="$BATTERY_IMAGE_UNKNOWN"

        if [ "$is_charging" = "1" ]; then
            battery_image="$BATTERY_IMAGE_CHARGING"
        elif [ "$is_charging" = "0" ]; then
            if [ -n "$battery_level" ]; then
                if [ "$battery_level" -le 10 ]; then
                    battery_image="$BATTERY_IMAGE_WARNING"
                elif [ "$battery_level" -le 33 ]; then
                    battery_image="$BATTERY_IMAGE_LOW"
                elif [ "$battery_level" -le 66 ]; then
                    battery_image="$BATTERY_IMAGE_MEDIUM"
                else
                    battery_image="$BATTERY_IMAGE_FULL"
                fi
            fi
        fi
    fi

    info="$(translate "$(to_weekday_key "$weekday")") $day"
    if [ "$ENABLE_WEATHER" -eq 1 ]; then
        info="$info${weather_condition:+" $weather_condition"}${temperature:+" $temperature"}"
    fi

    # 3. Layout
    status_size=$((SCREEN_HEIGHT * STATUS_SIZE_FACTOR / (STATUS_SIZE_FACTOR + 2 * MAIN_SIZE_FACTOR + SECONDARY_SIZE_FACTOR)))
    main_size=$((SCREEN_HEIGHT * MAIN_SIZE_FACTOR / (STATUS_SIZE_FACTOR + 2 * MAIN_SIZE_FACTOR + SECONDARY_SIZE_FACTOR)))
    secondary_size=$((SCREEN_HEIGHT * SECONDARY_SIZE_FACTOR / (STATUS_SIZE_FACTOR + 2 * MAIN_SIZE_FACTOR + SECONDARY_SIZE_FACTOR)))

    # debug "status_size=$status_size, main_size=$main_size, secondary_size=$secondary_size"

    status_image_size_max="$status_size"
    status_image_size=$((status_image_size_max * STATUS_IMAGE_SIZE_SCALE / 100))

    # debug "status_image_size_max=$status_image_size_max, status_image_size=$status_image_size"

    status_font_size_max="$status_size"
    status_font_size=$((status_font_size_max * STATUS_FONT_SIZE_SCALE / 100))

    # debug "status_font_size_max=$status_font_size_max, status_font_size=$status_font_size"

    main_font_size_max="$main_size"
    main_font_size=$((main_font_size_max * MAIN_FONT_SIZE_SCALE / 100))

    # debug "main_font_size_max=$main_font_size_max, main_font_size=$main_font_size"

    secondary_font_size_max="$secondary_size"
    secondary_font_size=$((secondary_font_size_max * SECONDARY_FONT_SIZE_SCALE / 100))

    # debug "secondary_font_size_max=$secondary_font_size_max, secondary_font_size=$secondary_font_size"

    # 4. Render
    render_status=0

    if ! render -c; then
        warning "Failed to clear."
        render_status=1
    fi

    if [ "$SHOW_BATTERY" -eq 1 ]; then
        if ! render \
            -g "file=$battery_image,x=$(((status_size - status_image_size) / 2)),y=$(((status_size - status_image_size) / 2)),w=$status_image_size,h=$status_image_size" ; then
            warning "Failed to render battery icon."
            render_status=1
        fi

        if ! render \
            -t "regular=$STATUS_FONT,px=$status_font_size,bottom=$((SCREEN_HEIGHT - status_size)),left=$status_size" \
            -M "${battery_level:+"$battery_level%"}"; then
            warning "Failed to render battery level."
            render_status=1
        fi
    fi

    # debug "Hour: top=$status_size, bottom=$((SCREEN_HEIGHT- (status_size + main_size * 2 * MAIN_LAYOUT_DENSITY / 100 + main_font_size * (100 - 2 * MAIN_LAYOUT_DENSITY) / 100)))"

    if ! render \
        -t "regular=$MAIN_FONT,px=$main_font_size,top=$status_size,bottom=$((SCREEN_HEIGHT - (status_size + main_size * 2 * MAIN_LAYOUT_DENSITY / 100 + main_font_size * (100 - 2 * MAIN_LAYOUT_DENSITY) / 100)))" \
        -mM "$hour"; then
        warning "Failed to render hour."
        render_status=1
    fi

    # debug "Minute: top=$((SCREEN_HEIGHT - (secondary_size + main_size * 2 * MAIN_LAYOUT_DENSITY / 100 + main_font_size * (100 - 2 * MAIN_LAYOUT_DENSITY) / 100))), bottom=$secondary_size"

    if ! render \
        -t "regular=$MAIN_FONT,px=$main_font_size,top=$((SCREEN_HEIGHT - (secondary_size + main_size * 2 * MAIN_LAYOUT_DENSITY / 100 + main_font_size * (100 - 2 * MAIN_LAYOUT_DENSITY) / 100))),bottom=$secondary_size" \
        -mM "$minute"; then
        warning "Failed to render minute."
        render_status=1
    fi

    if ! render \
        -t "regular=$SECONDARY_FONT,px=$secondary_font_size,top=$((SCREEN_HEIGHT - secondary_size))" \
        -mM "$info"; then
        warning "Failed to render info."
        render_status=1
    fi

    if [ "$render_status" -eq 0 ]; then
        RENDER_HASH="$render_hash"
    fi

    return 0
}

after_update() {
    if ! run_network_tasks; then
        warning "Failed to run network tasks."
    fi
}

suspend() {
    local current
    local suspend_seconds
    local expected_resume_at
    local resume_at

    current=$(date +%s)
    suspend_seconds=$((SUSPEND_SECONDS - current % SUSPEND_SECONDS))

    if [ "$suspend_seconds" -lt 5 ]; then
        suspend_seconds=$((suspend_seconds + SUSPEND_SECONDS))
    fi

    expected_resume_at=$((current + suspend_seconds))

    # debug "Resume in $suspend_seconds seconds."

    if [ -n "$RTC_WAKEALARM" ]; then
        if ! echo 0 > "$RTC_WAKEALARM"; then
            error "Failed to clear RTC alarm."
            return 1
        fi

        if ! echo "+$suspend_seconds" > "$RTC_WAKEALARM"; then
            error "Failed to setup RTC alarm."
            return 1
        fi

        if ! echo mem > /sys/power/state; then
            error "Failed to suspend memory."
            return 1
        fi
    else
        sleep "$suspend_seconds"
    fi

    resume_at=$(date +%s)
    debug "Resumed at $resume_at. Expected resume at $expected_resume_at."

    if [ "$resume_at" -lt "$((expected_resume_at - RESUME_TOLERANCE))" ]; then
        warning "Unexpected early resume detected."
        return 2
    fi

    return 0
}

run() {
    local cycle
    local suspend_status

    cycle=0

    while [ "$MAX_CYCLES" -le 0 ] || [ "$cycle" -lt "$MAX_CYCLES" ]; do
        debug "========== Cycle $cycle =========="

        if ! before_update; then
            warning "Failed to call before_update."
        fi

        if ! update; then
            warning "Failed to update."
        fi

        if ! present; then
            warning "Failed to present."
        fi

        if ! after_update; then
            warning "Failed to call after_update."
        fi

        cycle=$((cycle + 1))

        if [ "$SKIP_SUSPEND" -eq 1 ]; then
            debug "Skip suspend."
            SKIP_SUSPEND=0
        elif [ "$MAX_CYCLES" -le 0 ] || [ "$cycle" -lt "$MAX_CYCLES" ]; then
            debug "Suspending."
            suspend
            suspend_status=$?

            if [ "$suspend_status" -eq 2 ]; then
                break
            elif [ "$suspend_status" -ne 0 ]; then
                return 1
            fi
        fi
    done

    return 0
}

parse_arg() {
    local name
    local default_value
    local value

    name="$1"
    default_value="$2"
    shift 2

    value="$default_value"

    while [ "$#" -gt 0 ]; do
        if [ "$1" = "$name" ]; then
            if [ "$#" -lt 2 ]; then
                error "Missing value for argument: $name"
                return 1
            fi

            value="$2"
            break
        fi

        shift
    done

    printf '%s\n' "$value"
    return 0
}

parse_args() {
    local configs
    local config
    local arg
    local default
    local value
    local validator_configs
    local validator_config
    local validator
    local validator_args
    local parsed

    configs="$1"
    shift

    parsed=""

    while [ -n "$configs" ]; do
        case "$configs" in
            *"$NEWLINE"*)
                config="${configs%%"$NEWLINE"*}"
                configs="${configs#*"$NEWLINE"}"
                ;;
            *)
                config="$configs"
                configs=""
                ;;
        esac

        if [ -z "$config" ]; then
            continue
        fi

        case "$config" in
            *"$DELIMITER"*)
                arg="${config%%"$DELIMITER"*}"
                config="${config#*"$DELIMITER"}"
                ;;
            *)
                error "Invalid arg format."
                return 1
                ;;
        esac

        case "$config" in
            *"$DELIMITER"*)
                default="${config%%"$DELIMITER"*}"
                validator_configs="${config#*"$DELIMITER"}"
                ;;
            *)
                default="$config"
                validator_configs=""
                ;;
        esac

        if ! value=$(parse_arg "$arg" "$default" "$@"); then
            error "Failed to parse argument: $arg."
            return 1
        fi

        while [ -n "$validator_configs" ]; do
            case "$validator_configs" in
                *"$DELIMITER"*)
                    validator_config="${validator_configs%%"$DELIMITER"*}"
                    validator_configs="${validator_configs#*"$DELIMITER"}"
                    ;;
                *)
                    validator_config="$validator_configs"
                    validator_configs=""
                    ;;
            esac

            if [ -z "$validator_config" ]; then
                continue
            fi

            case "$validator_config" in
                *"$MAPPING"*)
                    validator="${validator_config%%"$MAPPING"*}"
                    validator_args="${validator_config#*"$MAPPING"}"
                    ;;
                *)
                    validator="$validator_config"
                    validator_args=""
                    ;;
            esac

            if [ -z "$validator" ]; then
                error "Validator not found."
                return 1
            fi

            if ! "$validator" "$value" $validator_args; then
                error "Failed to validate argument: $arg."
                return 1
            fi
        done

        info "Arg: $arg=$value"
        parsed="$parsed$arg$MAPPING$value$NEWLINE"

    done

    printf '%s' "$parsed"
    return 0
}

setup() {
    local screen_size

    RENDER_HASH=""
    DIRTY=0
    REFRESH_COUNT=0
    SKIP_SUSPEND=0

    TIME_UPDATE_AT=0
    WEATHER_UPDATE_AT=0
    WEATHER=""

    if ! TRANSLATIONS=$(get_translations); then
        warning "Failed to get translations."
        TRANSLATIONS=""
    fi

    if ! WEATHER_LANGUAGE=$(get_wttr_language); then
        warning "Failed to get WTTR language."
        WEATHER_LANGUAGE=""
    fi
    debug "Weather language: $WEATHER_LANGUAGE"

    if ! RTC_WAKEALARM=$(get_rtc_wakealarm); then
        warning "Failed to get RTC wakealarm."
        RTC_WAKEALARM=""
    fi 
    debug "RTC wakealarm: $RTC_WAKEALARM"

    # Save prevent screensaver
    if ! PREVENT_SCREENSAVER=$(get_prevent_screensaver); then
        warning "Failed to get prevent screensaver."
        PREVENT_SCREENSAVER=""
    fi
    debug "Prevent screensaver: $PREVENT_SCREENSAVER"

    if ! set_prevent_screensaver "1"; then
        warning "Failed to set prevent screensaver: 1"
    fi

    # Save wireless enable
    if ! WIRELESS_ENABLE=$(get_wireless_enable); then
        warning "Failed to get wireless enable."
        WIRELESS_ENABLE=""
    fi
    debug "Wireless enable: $WIRELESS_ENABLE"

    if ! screen_size=$(get_screen_size); then
        error "Failed to get screen size."
        screen_size=""
        return 1
    fi

    SCREEN_WIDTH="${screen_size%%"$DELIMITER"*}"
    SCREEN_HEIGHT="${screen_size#*"$DELIMITER"}"
    debug "Screen size: $SCREEN_HEIGHT * $SCREEN_WIDTH"

    return 0
}

on_exit() {
    # Clear RTC wakealarm
    if [ -n "$RTC_WAKEALARM" ]; then
        if ! echo 0 > "$RTC_WAKEALARM"; then
            warning "Failed to clear RTC alarm."
        fi
    fi

    # Restore prevent screenersaver
    if [ -n "$PREVENT_SCREENSAVER" ]; then
        if ! set_prevent_screensaver "$PREVENT_SCREENSAVER"; then
            warning "Failed to set prevent screensaver: $PREVENT_SCREENSAVER."
        fi
    fi

    # Retore wireless enable
    if [ -n "$WIRELESS_ENABLE" ]; then
        if ! set_wireless_enable "$WIRELESS_ENABLE"; then
            warning "Failed to set wireless enable: $WIRELESS_ENABLE."
        fi
    fi
}

main () {
    local arg_configs
    local parsed

    arg_configs="--verbose${DELIMITER}0${DELIMITER}is_boolean$NEWLINE"
    arg_configs="$arg_configs--delay${DELIMITER}0${DELIMITER}is_integer${DELIMITER}is_greater_than_or_equal${MAPPING}0$NEWLINE"
    arg_configs="$arg_configs--language${DELIMITER}en${DELIMITER}is_nonempty$NEWLINE"
    arg_configs="$arg_configs--max-cycles${DELIMITER}-1${DELIMITER}is_integer$NEWLINE"
    arg_configs="$arg_configs--suspend-seconds${DELIMITER}60${DELIMITER}is_integer${DELIMITER}is_greater_than_or_equal${MAPPING}1$NEWLINE"
    arg_configs="$arg_configs--resume-tolerance${DELIMITER}1${DELIMITER}is_integer${DELIMITER}is_greater_than_or_equal${MAPPING}0$NEWLINE"
    arg_configs="$arg_configs--flash-interval${DELIMITER}30${DELIMITER}is_integer${DELIMITER}is_greater_than_or_equal${MAPPING}1$NEWLINE"
    arg_configs="$arg_configs--display-mode${DELIMITER}system${DELIMITER}is_enum${MAPPING}light dark system$NEWLINE"
    arg_configs="$arg_configs--timezone${DELIMITER}UTC-0${DELIMITER}is_nonempty$NEWLINE"
    arg_configs="$arg_configs--use-24-hour${DELIMITER}1${DELIMITER}is_boolean$NEWLINE"
    arg_configs="$arg_configs--status-font${DELIMITER}$KINDLE_CLOCK_HOME/fonts/Inter_24pt-Regular.ttf${DELIMITER}is_file$NEWLINE"
    arg_configs="$arg_configs--main-font${DELIMITER}$KINDLE_CLOCK_HOME/fonts/digital-7 (mono).ttf${DELIMITER}is_file$NEWLINE"
    arg_configs="$arg_configs--secondary-font${DELIMITER}$KINDLE_CLOCK_HOME/fonts/NotoSans-Regular.ttf${DELIMITER}is_file$NEWLINE"
    arg_configs="$arg_configs--status-size-factor${DELIMITER}1${DELIMITER}is_integer${DELIMITER}is_greater_than_or_equal${MAPPING}1$NEWLINE"
    arg_configs="$arg_configs--main-size-factor${DELIMITER}9${DELIMITER}is_integer${DELIMITER}is_greater_than_or_equal${MAPPING}1$NEWLINE"
    arg_configs="$arg_configs--secondary-size-factor${DELIMITER}1${DELIMITER}is_integer${DELIMITER}is_greater_than_or_equal${MAPPING}1$NEWLINE"
    arg_configs="$arg_configs--main-layout-density${DELIMITER}66${DELIMITER}is_integer${DELIMITER}is_greater_than_or_equal${MAPPING}0${DELIMITER}is_less_than_or_equal${MAPPING}100$NEWLINE"
    arg_configs="$arg_configs--status-image-size-scale${DELIMITER}75${DELIMITER}is_integer${DELIMITER}is_greater_than_or_equal${MAPPING}0${DELIMITER}is_less_than_or_equal${MAPPING}100$NEWLINE"
    arg_configs="$arg_configs--status-font-size-scale${DELIMITER}60${DELIMITER}is_integer${DELIMITER}is_greater_than_or_equal${MAPPING}0${DELIMITER}is_less_than_or_equal${MAPPING}100$NEWLINE"
    arg_configs="$arg_configs--main-font-size-scale${DELIMITER}90${DELIMITER}is_integer${DELIMITER}is_greater_than_or_equal${MAPPING}0${DELIMITER}is_less_than_or_equal${MAPPING}100$NEWLINE"
    arg_configs="$arg_configs--secondary-font-size-scale${DELIMITER}90${DELIMITER}is_integer${DELIMITER}is_greater_than_or_equal${MAPPING}0${DELIMITER}is_less_than_or_equal${MAPPING}100$NEWLINE"
    arg_configs="$arg_configs--show-battery${DELIMITER}1${DELIMITER}is_boolean$NEWLINE"
    arg_configs="$arg_configs--battery-image-unknown${DELIMITER}$KINDLE_CLOCK_HOME/images/battery-unknown.png${DELIMITER}is_file$NEWLINE"
    arg_configs="$arg_configs--battery-image-charging${DELIMITER}$KINDLE_CLOCK_HOME/images/battery-charging.png${DELIMITER}is_file$NEWLINE"
    arg_configs="$arg_configs--battery-image-full${DELIMITER}$KINDLE_CLOCK_HOME/images/battery-full.png${DELIMITER}is_file$NEWLINE"
    arg_configs="$arg_configs--battery-image-medium${DELIMITER}$KINDLE_CLOCK_HOME/images/battery-medium.png${DELIMITER}is_file$NEWLINE"
    arg_configs="$arg_configs--battery-image-low${DELIMITER}$KINDLE_CLOCK_HOME/images/battery-low.png${DELIMITER}is_file$NEWLINE"
    arg_configs="$arg_configs--battery-image-warning${DELIMITER}$KINDLE_CLOCK_HOME/images/battery-warning.png${DELIMITER}is_file$NEWLINE"
    arg_configs="$arg_configs--keep-wireless-enabled${DELIMITER}1${DELIMITER}is_boolean$NEWLINE"
    arg_configs="$arg_configs--wireless-connect-timeout${DELIMITER}30${DELIMITER}is_integer${DELIMITER}is_greater_than_or_equal${MAPPING}1$NEWLINE"
    arg_configs="$arg_configs--wireless-reconnect-count${DELIMITER}2${DELIMITER}is_integer${DELIMITER}is_greater_than_or_equal${MAPPING}0$NEWLINE"
    arg_configs="$arg_configs--enable-time-update${DELIMITER}1${DELIMITER}is_boolean$NEWLINE"
    arg_configs="$arg_configs--time-update-interval${DELIMITER}86400${DELIMITER}is_integer${DELIMITER}is_greater_than_or_equal${MAPPING}1$NEWLINE"
    arg_configs="$arg_configs--ntp-server${DELIMITER}pool.ntp.org${DELIMITER}is_nonempty$NEWLINE"
    arg_configs="$arg_configs--enable-weather${DELIMITER}1${DELIMITER}is_boolean$NEWLINE"
    arg_configs="$arg_configs--weather-update-interval${DELIMITER}3600${DELIMITER}is_integer${DELIMITER}is_greater_than_or_equal${MAPPING}1$NEWLINE"
    arg_configs="$arg_configs--weather-update-timeout${DELIMITER}30${DELIMITER}is_integer${DELIMITER}is_greater_than_or_equal${MAPPING}1$NEWLINE"
    arg_configs="$arg_configs--weather-location${DELIMITER}$NEWLINE"

    if ! parsed=$(parse_args "$arg_configs" "$@"); then
        error "Failed to parse args."
        return 1
    fi

    VERBOSE=$(get_value "$parsed" "--verbose")
    DELAY=$(get_value "$parsed" "--delay")
    LANGUAGE=$(get_value "$parsed" "--language")
    MAX_CYCLES=$(get_value "$parsed" "--max-cycles")
    SUSPEND_SECONDS=$(get_value "$parsed" "--suspend-seconds")
    RESUME_TOLERANCE=$(get_value "$parsed" "--resume-tolerance")
    FLASH_INTERVAL=$(get_value "$parsed" "--flash-interval")
    DISPLAY_MODE=$(get_value "$parsed" "--display-mode")
    TIMEZONE=$(get_value "$parsed" "--timezone")
    USE_24_HOUR=$(get_value "$parsed" "--use-24-hour")
    STATUS_FONT=$(get_value "$parsed" "--status-font")
    MAIN_FONT=$(get_value "$parsed" "--main-font")
    SECONDARY_FONT=$(get_value "$parsed" "--secondary-font")
    STATUS_SIZE_FACTOR=$(get_value "$parsed" "--status-size-factor")
    MAIN_SIZE_FACTOR=$(get_value "$parsed" "--main-size-factor")
    SECONDARY_SIZE_FACTOR=$(get_value "$parsed" "--secondary-size-factor")
    MAIN_LAYOUT_DENSITY=$(get_value "$parsed" "--main-layout-density")
    STATUS_IMAGE_SIZE_SCALE=$(get_value "$parsed" "--status-image-size-scale")
    STATUS_FONT_SIZE_SCALE=$(get_value "$parsed" "--status-font-size-scale")
    MAIN_FONT_SIZE_SCALE=$(get_value "$parsed" "--main-font-size-scale")
    SECONDARY_FONT_SIZE_SCALE=$(get_value "$parsed" "--secondary-font-size-scale")
    SHOW_BATTERY=$(get_value "$parsed" "--show-battery")
    BATTERY_IMAGE_UNKNOWN=$(get_value "$parsed" "--battery-image-unknown")
    BATTERY_IMAGE_CHARGING=$(get_value "$parsed" "--battery-image-charging")
    BATTERY_IMAGE_FULL=$(get_value "$parsed" "--battery-image-full")
    BATTERY_IMAGE_MEDIUM=$(get_value "$parsed" "--battery-image-medium")
    BATTERY_IMAGE_LOW=$(get_value "$parsed" "--battery-image-low")
    BATTERY_IMAGE_WARNING=$(get_value "$parsed" "--battery-image-warning")
    KEEP_WIRELESS_ENABLED=$(get_value "$parsed" "--keep-wireless-enabled")
    WIRELESS_CONNECT_TIMEOUT=$(get_value "$parsed" "--wireless-connect-timeout")
    WIRELESS_RECONNECT_COUNT=$(get_value "$parsed" "--wireless-reconnect-count")
    ENABLE_TIME_UPDATE=$(get_value "$parsed" "--enable-time-update")
    TIME_UPDATE_INTERVAL=$(get_value "$parsed" "--time-update-interval")
    NTP_SERVER=$(get_value "$parsed" "--ntp-server")
    ENABLE_WEATHER=$(get_value "$parsed" "--enable-weather")
    WEATHER_UPDATE_INTERVAL=$(get_value "$parsed" "--weather-update-interval")
    WEATHER_UPDATE_TIMEOUT=$(get_value "$parsed" "--weather-update-timeout")
    WEATHER_LOCATION=$(get_value "$parsed" "--weather-location")

    trap 'on_exit' EXIT

    if ! setup; then
        error "Failed to setup."
        return 1
    fi

    sleep "$DELAY"

    if ! run; then
        error "Failed to run."
        return 1
    fi
}

main "$@"
exit $?