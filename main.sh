#!/bin/sh

# ==========================================
# Kindle Clock - Prototype v0.0.2
# Kindle 7 / WP63GW
# ==========================================

KINDLE_CLOCK_HOME=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
SUSPEND_DURATION_MIN=5
CR=$(printf '\r')

log() {
    local level
    local message

    level="$1"
    shift
    message="$*"

    printf '[%s] [%s] %s\n' \
        "$(TZ="$TIMEZONE" date '+%Y-%m-%d %H:%M:%S')" \
        "$level" "$message" >&2
    return 0
}

debug() {
    [ "${VERBOSE:-0}" -eq 1 ] || return 0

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

validate_int() {
    local value

    value="$1"

    case "$value" in
        -*)
            value="${value#-}"
            ;;
    esac

    case "$value" in
        ""|*[!0-9]*)
            return 1
            ;;
        0[0-9]*)
            return 1
            ;;
    esac

    return 0
}

validate_lte() {
    local value
    local limit

    value="$1"
    limit="$2"

    if ! validate_int "$value"; then
        error "Failed to validate integer: $value"
        return 1
    fi

    if [ "$value" -gt "$limit" ]; then
        return 1
    fi

    return 0
}

validate_gte() {
    local value
    local limit

    value="$1"
    limit="$2"

    if ! validate_int "$value"; then
        error "Failed to validate integer: $value"
        return 1
    fi

    if [ "$value" -lt "$limit" ]; then
        return 1
    fi

    return 0
}

validate_enum() {
    local value
    local option

    value="$1"
    shift

    for option in "$@"; do
        if [ "$value" = "$option" ]; then
            return 0
        fi
    done

    return 1
}

validate_boolean() {
    validate_enum "$1" 0 1
}

validate_nonempty() {
    local value

    value="$1"

    if [ -z "$value" ]; then
        return 1
    fi

    return 0
}

validate_file() {
    local value

    value="$1"

    [ -f "$value" ]
}

validate_exec() {
    local value

    value="$1"

    [ -f "$value" ] && [ -x "$value" ]
}

get_screen_size() {
    local fbset_output
    local screen_size

    if ! fbset_output=$(fbset -s); then
        error "Failed to call fbset."
        return 1
    fi

    if ! screen_size=$(printf '%s\n' "$fbset_output" |
        awk '/geometry/ && NF >= 4 {
            printf "%s,%s\n", $2, $3
            found = 1
            exit
        }
        END {
            if (!found) {
                exit 1
            }
        }'); then
        error "Screen size not found"
        return 1
    fi

    printf '%s\n' "$screen_size"
}

get_rtc_dir() {
    local rtc_dir
    local wakeup_file
    local wakeup_state

    rtc_dir=""

    for rtc_dir in /sys/class/rtc/rtc*; do
        [ -d "$rtc_dir" ] || continue

        if [ -e "$rtc_dir/wakealarm" ]; then

            wakeup_file="$rtc_dir/device/power/wakeup"
            wakeup_state="unknown"

            if [ -r "$wakeup_file" ]; then
                wakeup_state=$(cat "$wakeup_file")
            fi

            if [ "$wakeup_state" = "enabled" ]; then
                break
            fi
        fi
    done

    printf '%s\n' "$rtc_dir"
    return 0
}

reset_rtc_wakealarm() {
    echo 0 > "$RTC_DIR"/wakealarm
}

set_rtc_wakealarm() {
    echo "+$1" > "$RTC_DIR"/wakealarm
}

get_rtc_wakealarm() {
    cat "$RTC_DIR"/wakealarm
}

get_rtc_since_epoch() {
    cat "$RTC_DIR"/since_epoch
}

suspend_memory() {
    echo mem > /sys/power/state
}

get_translations() {
    local translations_file

    translations_file="$KINDLE_CLOCK_HOME/languages/$LANGUAGE.txt"

    if ! cat "$translations_file"; then
        error "Failed to read $translations_file."
        return 1
    fi

    return 0
}

get_wttr_language() {
    local wttr_languages_file
    local wttr_languages

    wttr_languages_file="$KINDLE_CLOCK_HOME/config/wttr-languages.txt"

    if ! wttr_languages=$(cat "$wttr_languages_file"); then
        error "Failed to read $wttr_languages_file."
    fi

    get_value "$wttr_languages" "$LANGUAGE" ""
}

get_prevent_screen_saver() {
    lipc-get-prop com.lab126.powerd preventScreenSaver
}

set_prevent_screen_saver() {
    lipc-set-prop com.lab126.powerd preventScreenSaver "$1"
}

get_is_time_auto_update_enabled() {
    lipc-get-prop com.lab126.system isTimeAutoUpdateEnabled
}

set_enable_time_auto_update() {
    lipc-set-prop com.lab126.system enableTimeAutoUpdate ""
}

set_disable_time_auto_update() {
    lipc-set-prop com.lab126.system disableTimeAutoUpdate ""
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

    url="https://wttr.in/$WEATHER_LOCATION?format=%C,%t"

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

        warning "Reconnect attempt: $reconnect_count/$WIRELESS_RECONNECT_COUNT"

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
                if update_time; then
                    info "Time updated."
                    SKIP_SUSPEND=1
                else
                    warning "Failed to update time."
                fi
            fi

            if [ "$weather_update_needed" -eq 1 ]; then
                if update_weather; then
                    info "Weather updated."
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

    return 0
}

get_value() {
    local items
    local key
    local has_default
    local default_value
    local item
    local _key
    local _value

    items="$1"
    key="$2"

    has_default=0
    if [ "$#" -ge 3 ]; then
        has_default=1
        default_value="$3"
    fi

    #region
    while IFS= read -r item || [ -n "$item" ]; do
        item=${item%"$CR"}

        if [ -z "$item" ]; then
            continue
        fi

        case "$item" in
            *"="*)
                _key="${item%%"="*}"
                _value="${item#*"="}"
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
    done <<EOF
$items
EOF
    #endregion

    if [ "$has_default" -eq 1 ]; then
        printf '%s\n' "$default_value"
        return 0
    fi

    return 1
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
    return 0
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
    local primary_size
    local secondary_size
    local status_image_size_max
    local status_image_size
    local status_font_size_max
    local status_font_size
    local primary_font_size_max
    local primary_font_size
    local secondary_font_size_max
    local secondary_font_size
    local battery_image_x
    local battery_image_y

    # 1. Prepare data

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
    fi

    if [ "$USE_24_HOUR" -eq 1 ]; then
        hour_format='%H'
    else
        hour_format='%I'
    fi

    time=$(TZ="$TIMEZONE" date "+$hour_format,%M,%w,%-d")

    hour="${time%%","*}"
    time="${time#*","}"

    minute="${time%%","*}"
    time="${time#*","}"

    weekday="${time%%","*}"
    day="${time#*","}"

    debug "hour=$hour, minute=$minute, weekday=$weekday, day=$day"

    if [ "$ENABLE_WEATHER" -eq 1 ]; then
        weather_condition="${WEATHER%%","*}"
        temperature="${WEATHER#*","}"

        debug "weather_condition=$weather_condition, temperature=$temperature"
    fi

    render_hash=$(get_hash "$SHOW_BATTERY" "$is_charging" "$battery_level" \
        "$hour" "$minute" "$weekday" "$day" \
        "$ENABLE_WEATHER" "$weather_condition" "$temperature"
    )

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
    status_size=$((SCREEN_HEIGHT * STATUS_SIZE_FACTOR / (STATUS_SIZE_FACTOR + 2 * PRIMARY_SIZE_FACTOR + SECONDARY_SIZE_FACTOR)))
    primary_size=$((SCREEN_HEIGHT * PRIMARY_SIZE_FACTOR / (STATUS_SIZE_FACTOR + 2 * PRIMARY_SIZE_FACTOR + SECONDARY_SIZE_FACTOR)))
    secondary_size=$((SCREEN_HEIGHT * SECONDARY_SIZE_FACTOR / (STATUS_SIZE_FACTOR + 2 * PRIMARY_SIZE_FACTOR + SECONDARY_SIZE_FACTOR)))

    # debug "status_size=$status_size, primary_size=$primary_size, secondary_size=$secondary_size"

    status_image_size_max="$status_size"
    status_image_size=$((status_image_size_max * STATUS_IMAGE_SIZE_SCALE / 100))

    # debug "status_image_size_max=$status_image_size_max, status_image_size=$status_image_size"

    status_font_size_max="$status_size"
    status_font_size=$((status_font_size_max * STATUS_FONT_SIZE_SCALE / 100))

    # debug "status_font_size_max=$status_font_size_max, status_font_size=$status_font_size"

    primary_font_size_max="$primary_size"
    primary_font_size=$((primary_font_size_max * PRIMARY_FONT_SIZE_SCALE / 100))

    # debug "primary_font_size_max=$primary_font_size_max, primary_font_size=$primary_font_size"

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

    # debug "Hour: top=$status_size, bottom=$((SCREEN_HEIGHT- (status_size + primary_size * 2 * PRIMARY_LAYOUT_DENSITY / 100 + primary_font_size * (100 - 2 * PRIMARY_LAYOUT_DENSITY) / 100)))"

    if ! render \
        -t "regular=$PRIMARY_FONT,px=$primary_font_size,top=$status_size,bottom=$((SCREEN_HEIGHT - (status_size + primary_size * 2 * PRIMARY_LAYOUT_DENSITY / 100 + primary_font_size * (100 - 2 * PRIMARY_LAYOUT_DENSITY) / 100)))" \
        -mM "$hour"; then
        warning "Failed to render hour."
        render_status=1
    fi

    # debug "Minute: top=$((SCREEN_HEIGHT - (secondary_size + primary_size * 2 * PRIMARY_LAYOUT_DENSITY / 100 + primary_font_size * (100 - 2 * PRIMARY_LAYOUT_DENSITY) / 100))), bottom=$secondary_size"

    if ! render \
        -t "regular=$PRIMARY_FONT,px=$primary_font_size,top=$((SCREEN_HEIGHT - (secondary_size + primary_size * 2 * PRIMARY_LAYOUT_DENSITY / 100 + primary_font_size * (100 - 2 * PRIMARY_LAYOUT_DENSITY) / 100))),bottom=$secondary_size" \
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
    local suspend_duration
    local expected_rtc_wake_at
    local rtc_wake_at
    local expected_wakeup_checker_status
    local expected_wakeup_checker_state

    current=$(date +%s)
    suspend_duration=$((SUSPEND_SECONDS - current % SUSPEND_SECONDS))

    while [ "$suspend_duration" -lt "$SUSPEND_DURATION_MIN" ]; do
        suspend_duration=$((suspend_duration + SUSPEND_SECONDS))
    done

    # debug " in $suspend_duration seconds."

    if ! reset_rtc_wakealarm; then
        error "Failed to reset RTC alarm."
        return 1
    fi

    if ! set_rtc_wakealarm "$suspend_duration"; then
        error "Failed to setup RTC alarm."
        return 1
    fi

    if [ -n "$EXPECTED_WAKEUP_CHECKER" ]; then
        expected_wakeup_checker_state=$("$EXPECTED_WAKEUP_CHECKER")
        expected_wakeup_checker_status=$?

        if [ "$expected_wakeup_checker_status" -ne 0 ]; then
            error "Failed to call expected wakeup checker."
            expected_wakeup_checker_state=""
            return 1
        fi
        debug "Expected wakeup checker state: $expected_wakeup_checker_state."
    else
        if ! expected_rtc_wake_at=$(get_rtc_wakealarm); then
            error "Failed to get rtc wakealarm."
            expected_rtc_wake_at=""
            return 1
        fi
        debug "Expected RTC wake at $expected_rtc_wake_at."
    fi

    if ! suspend_memory; then
        error "Failed to suspend memory."
        return 1
    fi

    if [ -n "$EXPECTED_WAKEUP_CHECKER" ]; then
        expected_wakeup_checker_state=$("$EXPECTED_WAKEUP_CHECKER" "$expected_wakeup_checker_state")
        expected_wakeup_checker_status=$?

        if [ "$expected_wakeup_checker_status" -eq 0 ] || [ "$expected_wakeup_checker_status" -eq 2 ]; then
            debug "Expected wakeup checker state: $expected_wakeup_checker_state."

            if [ "$expected_wakeup_checker_status" -eq 2 ]; then
                warning "Unexpecetd wakeup detected."
                return 2
            fi
        else
            error "Failed to call expected wakeup checker."
            return 1
        fi
    else
        if ! rtc_wake_at=$(get_rtc_since_epoch); then
            error "Failed to get rtc since epoch."
            return 1
        fi

        debug "RTC wake at: $rtc_wake_at"

        if [ "$rtc_wake_at" -lt "$expected_rtc_wake_at" ]; then
            warning "Early wake detected."
            return 2
        fi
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
            info "Skip suspend."
            SKIP_SUSPEND=0
        elif [ "$MAX_CYCLES" -le 0 ] || [ "$cycle" -lt "$MAX_CYCLES" ]; then
            debug "Suspending."
            suspend
            suspend_status=$?
            if [ "$suspend_status" -ne 0 ]; then
                if [ "$suspend_status" -eq 2 ]; then
                    warning "Suspend was unexpectedly interrupted."
                    break
                else
                    error "Failed to suspend."
                    return 1
                fi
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

    #region
    while IFS= read -r config || [ -n "$config" ]; do
        config=${config%"$CR"}

        if [ -z "$config" ]; then
            continue
        fi

        case "$config" in
            *","*)
                arg="${config%%","*}"
                config="${config#*","}"
                ;;
            *)
                arg="$config"
                config=""
                ;;
        esac

        case "$config" in
            *","*)
                default="${config%%","*}"
                validator_configs="${config#*","}"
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
                *","*)
                    validator_config="${validator_configs%%","*}"
                    validator_configs="${validator_configs#*","}"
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
                *"="*)
                    validator="${validator_config%%"="*}"
                    validator_args="${validator_config#*"="}"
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
        parsed="$parsed$arg=$value
"

    done <<EOF
$configs
EOF
    #endregion

    printf '%s' "$parsed"
    return 0
}

init() {
    local arg_configs
    local parsed
    local expected_wakeup_checker
    local battery_image_unknown
    local battery_image_charging
    local battery_image_full
    local battery_image_medium
    local battery_image_low
    local battery_image_warning
    local time_update_interval
    local ntp_server
    local weather_update_interval
    local weather_update_timeout
    local weather_location
    local screen_size

    # 1. Parse and validate arguments

    #region
    arg_configs="--verbose,0,validate_boolean
--delay,0,validate_gte=0
--language,en,validate_nonempty
--max-cycles,-1,validate_int
--suspend-seconds,60,validate_gte=10
--expected-wakeup-checker
--flash-interval,30,validate_gte=1
--display-mode,system,validate_enum=light dark system
--timezone,UTC-0,validate_nonempty
--use-24-hour,1,validate_boolean
--status-font,$KINDLE_CLOCK_HOME/fonts/Inter_24pt-Regular.ttf,validate_file
--primary-font,$KINDLE_CLOCK_HOME/fonts/digital-7 (mono).ttf,validate_file
--secondary-font,$KINDLE_CLOCK_HOME/fonts/NotoSans-Regular.ttf,validate_file
--status-size-factor,1,validate_gte=1
--primary-size-factor,9,validate_gte=1
--secondary-size-factor,1,validate_gte=1
--primary-layout-density,66,validate_gte=0,validate_lte=100
--status-image-size-scale,75,validate_gte=0,validate_lte=100
--status-font-size-scale,60,validate_gte=0,validate_lte=100
--primary-font-size-scale,90,validate_gte=0,validate_lte=100
--secondary-font-size-scale,90,validate_gte=0,validate_lte=100
--show-battery,1,validate_boolean
--battery-image-unknown,$KINDLE_CLOCK_HOME/images/battery-unknown.png
--battery-image-charging,$KINDLE_CLOCK_HOME/images/battery-charging.png
--battery-image-full,$KINDLE_CLOCK_HOME/images/battery-full.png
--battery-image-medium,$KINDLE_CLOCK_HOME/images/battery-medium.png
--battery-image-low,$KINDLE_CLOCK_HOME/images/battery-low.png
--battery-image-warning,$KINDLE_CLOCK_HOME/images/battery-warning.png
--keep-wireless-enabled,1,validate_boolean
--wireless-connect-timeout,30,validate_gte=1
--wireless-reconnect-count,2,validate_gte=0
--enable-time-update,1,validate_boolean
--time-update-interval,86400
--ntp-server,pool.ntp.org
--enable-weather,1,validate_boolean
--weather-update-interval,3600
--weather-update-timeout,30
--weather-location"
    #endregion

    if ! parsed=$(parse_args "$arg_configs" "$@"); then
        error "Failed to parse args."
        return 1
    fi

    VERBOSE=$(get_value "$parsed" "--verbose") || return 1
    DELAY=$(get_value "$parsed" "--delay") || return 1
    LANGUAGE=$(get_value "$parsed" "--language") || return 1
    MAX_CYCLES=$(get_value "$parsed" "--max-cycles") || return 1
    SUSPEND_SECONDS=$(get_value "$parsed" "--suspend-seconds") || return 1

    expected_wakeup_checker=$(get_value "$parsed" "--expected-wakeup-checker") || return 1
    if [ -n "$expected_wakeup_checker" ]; then
        if ! validate_exec "$expected_wakeup_checker"; then
            error "Failed to validate argument: --expected-wakeup-checker."
            return 1
        fi
        EXPECTED_WAKEUP_CHECKER="$expected_wakeup_checker"
    fi

    FLASH_INTERVAL=$(get_value "$parsed" "--flash-interval") || return 1
    DISPLAY_MODE=$(get_value "$parsed" "--display-mode") || return 1
    TIMEZONE=$(get_value "$parsed" "--timezone") || return 1
    USE_24_HOUR=$(get_value "$parsed" "--use-24-hour") || return 1
    STATUS_FONT=$(get_value "$parsed" "--status-font") || return 1
    PRIMARY_FONT=$(get_value "$parsed" "--primary-font") || return 1
    SECONDARY_FONT=$(get_value "$parsed" "--secondary-font") || return 1
    STATUS_SIZE_FACTOR=$(get_value "$parsed" "--status-size-factor") || return 1
    PRIMARY_SIZE_FACTOR=$(get_value "$parsed" "--primary-size-factor") || return 1
    SECONDARY_SIZE_FACTOR=$(get_value "$parsed" "--secondary-size-factor") || return 1
    PRIMARY_LAYOUT_DENSITY=$(get_value "$parsed" "--primary-layout-density") || return 1
    STATUS_IMAGE_SIZE_SCALE=$(get_value "$parsed" "--status-image-size-scale") || return 1
    STATUS_FONT_SIZE_SCALE=$(get_value "$parsed" "--status-font-size-scale") || return 1
    PRIMARY_FONT_SIZE_SCALE=$(get_value "$parsed" "--primary-font-size-scale") || return 1
    SECONDARY_FONT_SIZE_SCALE=$(get_value "$parsed" "--secondary-font-size-scale") || return 1

    SHOW_BATTERY=$(get_value "$parsed" "--show-battery") || return 1
    battery_image_unknown=$(get_value "$parsed" "--battery-image-unknown") || return 1
    battery_image_charging=$(get_value "$parsed" "--battery-image-charging") || return 1
    battery_image_full=$(get_value "$parsed" "--battery-image-full") || return 1
    battery_image_medium=$(get_value "$parsed" "--battery-image-medium") || return 1
    battery_image_low=$(get_value "$parsed" "--battery-image-low") || return 1
    battery_image_warning=$(get_value "$parsed" "--battery-image-warning") || return 1

    if [ "$SHOW_BATTERY" -eq 1 ]; then
        if ! validate_file "$battery_image_unknown"; then
            error "Failed to validate argument: --battery-image-unknown."
            return 1
        fi
        BATTERY_IMAGE_UNKNOWN="$battery_image_unknown"

        if ! validate_file "$battery_image_charging"; then
            error "Failed to validate argument: --battery-image-charging."
            return 1
        fi
        BATTERY_IMAGE_CHARGING="$battery_image_charging"

        if ! validate_file "$battery_image_full"; then
            error "Failed to validate argument: --battery-image-full."
            return 1
        fi
        BATTERY_IMAGE_FULL="$battery_image_full"

        if ! validate_file "$battery_image_medium"; then
            error "Failed to validate argument: --battery-image-medium."
            return 1
        fi
        BATTERY_IMAGE_MEDIUM="$battery_image_medium"

        if ! validate_file "$battery_image_low"; then
            error "Failed to validate argument: --battery-image-low."
            return 1
        fi
        BATTERY_IMAGE_LOW="$battery_image_low"

        if ! validate_file "$battery_image_warning"; then
            error "Failed to validate argument: --battery-image-warning."
            return 1
        fi
        BATTERY_IMAGE_WARNING="$battery_image_warning"
    fi

    KEEP_WIRELESS_ENABLED=$(get_value "$parsed" "--keep-wireless-enabled") || return 1
    WIRELESS_CONNECT_TIMEOUT=$(get_value "$parsed" "--wireless-connect-timeout") || return 1
    WIRELESS_RECONNECT_COUNT=$(get_value "$parsed" "--wireless-reconnect-count") || return 1

    ENABLE_TIME_UPDATE=$(get_value "$parsed" "--enable-time-update") || return 1
    time_update_interval=$(get_value "$parsed" "--time-update-interval") || return 1
    ntp_server=$(get_value "$parsed" "--ntp-server") || return 1

    if [ "$ENABLE_TIME_UPDATE" -eq 1 ]; then
        if ! validate_gte "$time_update_interval" 1; then
            error "Failed to validate argument: --time-update-interval."
            return 1
        fi
        TIME_UPDATE_INTERVAL="$time_update_interval"

        if ! validate_nonempty "$ntp_server"; then
            error "Failed to validate argument: --ntp-server."
            return 1
        fi
        NTP_SERVER="$ntp_server"
    fi

    ENABLE_WEATHER=$(get_value "$parsed" "--enable-weather") || return 1
    weather_update_interval=$(get_value "$parsed" "--weather-update-interval") || return 1
    weather_update_timeout=$(get_value "$parsed" "--weather-update-timeout") || return 1
    weather_location=$(get_value "$parsed" "--weather-location") || return 1

    if [ "$ENABLE_WEATHER" -eq 1 ]; then
        if ! validate_gte "$weather_update_interval" 1; then
            error "Failed to validate argument: --weather-update-interval."
            return 1
        fi
        WEATHER_UPDATE_INTERVAL="$weather_update_interval"

        if ! validate_gte "$weather_update_timeout" 1; then
            error "Failed to validate argument: --weather-update-timeout."
            return 1
        fi
        WEATHER_UPDATE_TIMEOUT="$weather_update_timeout"

        WEATHER_LOCATION="$weather_location"
    fi

    # 2. Retrieve system information
    if ! RTC_DIR=$(get_rtc_dir); then
        error "Failed to get RTC dir."
        RTC_DIR=""
        return 1
    fi 
    info "RTC dir: $RTC_DIR"

    if [ -z "$RTC_DIR" ]; then
        error "RTC wakealarm not found."
        return 1
    fi

    if ! TRANSLATIONS=$(get_translations); then
        warning "Failed to get translations."
        TRANSLATIONS=""
    fi

    if ! WEATHER_LANGUAGE=$(get_wttr_language); then
        warning "Failed to get WTTR language."
        WEATHER_LANGUAGE=""
    fi
    info "Weather language: $WEATHER_LANGUAGE"

    if ! PREVENT_SCREEN_SAVER=$(get_prevent_screen_saver); then
        warning "Failed to get prevent screen saver."
        PREVENT_SCREEN_SAVER=""
    fi
    info "Prevent screen saver: $PREVENT_SCREEN_SAVER"

    if ! IS_TIME_AUTO_UPDATE_ENABLED=$(get_is_time_auto_update_enabled); then
        warning "Failed to get is time auto update enabled."
        IS_TIME_AUTO_UPDATE_ENABLED=""
    fi
    info "Is time auto update enabled: $IS_TIME_AUTO_UPDATE_ENABLED"

    if ! WIRELESS_ENABLE=$(get_wireless_enable); then
        warning "Failed to get wireless enable."
        WIRELESS_ENABLE=""
    fi
    info "Wireless enable: $WIRELESS_ENABLE"

    if ! screen_size=$(get_screen_size); then
        error "Failed to get screen size."
        screen_size=""
        return 1
    fi

    SCREEN_WIDTH="${screen_size%%","*}"
    SCREEN_HEIGHT="${screen_size#*","}"
    info "Screen size: $SCREEN_HEIGHT * $SCREEN_WIDTH"

    # 3. Initialize internal stat
    RENDER_HASH=""
    DIRTY=0
    REFRESH_COUNT=0
    SKIP_SUSPEND=0
    TIME_UPDATE_AT=0
    WEATHER_UPDATE_AT=0
    WEATHER=""

    return 0
}

setup() {
    if ! set_prevent_screen_saver "1"; then
        warning "Failed to set prevent screen saver: 1"
    fi

    if ! set_disable_time_auto_update; then
        warning "Failed to set disable time auto update."
    fi

    return 0
}

on_exit() {
    debug "Exiting."

    if [ -n "$RTC_DIR" ]; then
        if ! reset_rtc_wakealarm; then
            warning "Failed to reset RTC alarm."
        fi
    fi

    if [ -n "$PREVENT_SCREEN_SAVER" ]; then
        if ! set_prevent_screen_saver "$PREVENT_SCREEN_SAVER"; then
            warning "Failed to set prevent screen saver: $PREVENT_SCREEN_SAVER."
        fi
    fi

    if [ -n "$WIRELESS_ENABLE" ]; then
        if ! set_wireless_enable "$WIRELESS_ENABLE"; then
            warning "Failed to set wireless enable: $WIRELESS_ENABLE."
        fi
    fi

    if [ -n "$IS_TIME_AUTO_UPDATE_ENABLED" ]; then
        case "$IS_TIME_AUTO_UPDATE_ENABLED" in
            "true")
                if ! set_enable_time_auto_update; then
                    warning "Faild to set enabled time auto update."
                fi
                ;;
            "false")
                if ! set_disable_time_auto_update; then
                    warning "Faild to set enabled time auto update."
                fi
                ;;
            *)
                warning "Unknown is time auto update enabled value: $IS_TIME_AUTO_UPDATE_ENABLED"
                ;;
        esac
    fi
}

main () {
    local lock_file

    lock_file="$KINDLE_CLOCK_HOME/kindle-clock.lock"
    exec 9>"$lock_file"

    if ! flock -n 9; then
        error "Kindle Clock is already running."
        return 1
    fi

    trap 'on_exit' EXIT

    if ! init "$@"; then
        error "Failed to init."
        return 1
    fi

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