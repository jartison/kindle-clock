#!/bin/sh

# ==========================================
# Kindle Clock - Prototype v0.0.3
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

    log "DEBUG" "$@"
}

info() {
    log "INFO" "$@"
}

warning() {
    log "WARNING" "$@"
}

error() {
    log "ERROR" "$@"
}

critical() {
    log "CRITICAL" "$@"
}

abs() {
    if [ "$1" -lt 0 ]; then
        printf '%s\n' "$((-1 * $1))"
    else
        printf '%s\n' "$1"
    fi

    return 0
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
            return 2
            ;;
        0[0-9]*)
            return 2
            ;;
    esac

    return 0
}

validate_lte() {
    local value
    local limit
    local validator_status

    value="$1"
    limit="$2"

    validate_int "$value"
    validator_status=$?

    if [ "$validator_status" -ne 0 ]; then
        if [ "$validator_status" -eq 2 ]; then
            error "Invalid integer: $value"
            return 2
        fi
        error "Failed to validate integer: $value."
        return 1
    fi

    if [ "$value" -gt "$limit" ]; then
        return 2
    fi

    return 0
}

validate_gte() {
    local value
    local limit
    local validator_status

    value="$1"
    limit="$2"

    validate_int "$value"
    validator_status=$?

    if [ "$validator_status" -ne 0 ]; then
        if [ "$validator_status" -eq 2 ]; then
            error "Invalid integer: $value"
            return 2
        fi
        error "Failed to validate integer: $value."
        return 1
    fi

    if [ "$value" -lt "$limit" ]; then
        return 2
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

    return 2
}

validate_boolean() {
    validate_enum "$1" 0 1
}

validate_nonempty() {
    local value

    value="$1"

    if [ -z "$value" ]; then
        return 2
    fi

    return 0
}

validate_file() {
    local value

    value="$1"

    if [ ! -f "$value" ]; then
        return 2
    fi

    return 0
}

validate_exec() {
    local value

    value="$1"

    if [ ! -f "$value" ] || [ ! -x "$value" ]; then
        return 2
    fi

    return 0
}

get_framebuffer_size() {
    local fbset_output
    local awk_status
    local framebuffer_size

    if ! fbset_output=$(fbset -fb "/dev/$FRAMEBUFFER" -s); then
        error "Failed to execute fbset."
        return 1
    fi

    framebuffer_size=$(printf '%s\n' "$fbset_output" |
        awk '/geometry/ && NF >= 4 {
            printf "%s,%s\n", $2, $3
            found = 1
            exit
        }
        END {
            if (!found) {
                exit 2
            }
        }')

    awk_status=$?

    if [ "$awk_status" -ne 0 ]; then
        if [ "$awk_status" -eq 2 ]; then
            error "Framebuffer size not found."
            return 2
        fi
        error "Failed to execute awk."
        return 1
    fi

    printf '%s\n' "$framebuffer_size"
    return 0
}

get_rotation() {
    cat "/sys/class/graphics/$FRAMEBUFFER/rotate"
}

set_rotation() {
    echo "$1" > "/sys/class/graphics/$FRAMEBUFFER/rotate"
}

get_rtc_dir() {
    local rtc_dir
    local wakeup_file
    local wakeup_state

    for rtc_dir in /sys/class/rtc/rtc*; do
        [ -d "$rtc_dir" ] || continue

        if [ -e "$rtc_dir/wakealarm" ]; then

            wakeup_file="$rtc_dir/device/power/wakeup"
            wakeup_state="unknown"

            if [ -r "$wakeup_file" ]; then
                wakeup_state=$(cat "$wakeup_file")
            fi

            if [ "$wakeup_state" = "enabled" ]; then
                printf '%s\n' "$rtc_dir"
                return 0
            fi
        fi
    done

    error "RTC dir not found."
    return 2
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
    local translations

    translations_file="$KINDLE_CLOCK_HOME/languages/$LANGUAGE.txt"

    if ! translations=$(cat "$translations_file"); then
        error "Failed to read $translations_file."
        return 1
    fi

    printf '%s\n' "$translations"
    return 0
}

get_wttr_language() {
    local wttr_languages_file
    local wttr_languages
    local wttr_language

    wttr_languages_file="$KINDLE_CLOCK_HOME/config/wttr-languages.txt"

    if ! wttr_languages=$(cat "$wttr_languages_file"); then
        error "Failed to read $wttr_languages_file."
        return 1
    fi

    if ! wttr_language=$(get_value "$wttr_languages" "$LANGUAGE" ""); then
        error "Failed to get value: $LANGUAGE."
        return 1
    fi

    printf '%s\n' "$wttr_language"
    return 0
}

get_prevent_screen_saver() {
    lipc-get-prop com.lab126.powerd preventScreenSaver
}

set_prevent_screen_saver() {
    lipc-set-prop com.lab126.powerd preventScreenSaver "$1"
}

get_wireless_enable() {
    lipc-get-prop com.lab126.cmd wirelessEnable
}

set_wireless_enable() {
    lipc-set-prop com.lab126.cmd wirelessEnable "$1"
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

get_cm_state() {
    lipc-get-prop com.lab126.wifid cmState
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

    if [ -n "$WTTR_LANGUAGE" ]; then
        url="$url&lang=$WTTR_LANGUAGE"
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
            if ! cm_state=$(get_cm_state); then
                warning "Failed to get cmState. Using UNKNOWN."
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
        0) printf '%s\n' "SUNDAY" ;;
        1) printf '%s\n' "MONDAY" ;;
        2) printf '%s\n' "TUESDAY" ;;
        3) printf '%s\n' "WEDNESDAY" ;;
        4) printf '%s\n' "THURSDAY" ;;
        5) printf '%s\n' "FRIDAY" ;;
        6) printf '%s\n' "SATURDAY" ;;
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
            *=*)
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

    error "Value not found."
    return 2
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
        light)
            ;;
        dark)
            nightmode_option="-H"
            ;;
        system)
            if ! epdc_mode=$(get_epdc_mode); then
                warning "Failed to get epdc mode."
                epdc_mode=""
            fi

            if [ "$epdc_mode" = "Y8INV" ]; then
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
    local battery_icon
    local hour_format
    local time
    local hour
    local minute
    local weekday
    local day
    local weather_condition
    local temperature
    local info
    local vp_width
    local vp_height
    local header_size
    local body_size
    local footer_size
    local battery_icon_size
    local battery_icon_x
    local battery_icon_y
    local battery_font_size
    local battery_bottom
    local battery_left
    local hour_font_size
    local hour_display_area_size
    local hour_top
    local hour_bottom
    local hour_left
    local hour_right
    local minute_font_size
    local minute_display_area_size
    local minute_top
    local minute_bottom
    local minute_left
    local minute_right
    local info_font_size
    local info_display_area_size
    local info_top
    local info_bottom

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
        battery_icon="$BATTERY_ICON_UNKNOWN"

        if [ "$is_charging" = "1" ]; then
            battery_icon="$BATTERY_ICON_CHARGING"
        elif [ "$is_charging" = "0" ]; then
            if [ -n "$battery_level" ]; then
                if [ "$battery_level" -le 10 ]; then
                    battery_icon="$BATTERY_ICON_WARNING"
                elif [ "$battery_level" -le 33 ]; then
                    battery_icon="$BATTERY_ICON_LOW"
                elif [ "$battery_level" -le 66 ]; then
                    battery_icon="$BATTERY_ICON_MEDIUM"
                else
                    battery_icon="$BATTERY_ICON_FULL"
                fi
            fi
        fi
    fi

    info="$(translate "$(to_weekday_key "$weekday")") $day"
    if [ "$ENABLE_WEATHER" -eq 1 ]; then
        info="$info${weather_condition:+" $weather_condition"}${temperature:+" $temperature"}"
    fi

    # 3. Layout

    case "$ORIENTATION" in
        up|down)
            vp_width="${FRAMEBUFFER_SIZE%%","*}"
            vp_height="${FRAMEBUFFER_SIZE#*","}"
            ;;
        left|right)
            vp_height="${FRAMEBUFFER_SIZE%%","*}"
            vp_width="${FRAMEBUFFER_SIZE#*","}"
            ;;
        *)
            warning "Unsupported orientation: $ORIENTATION."
            return 1
            ;;
    esac

    # debug "vp_width=$vp_width, vp_height=$vp_height"

    header_size=$((vp_height * HEADER_SIZE_FACTOR / (HEADER_SIZE_FACTOR + BODY_SIZE_FACTOR + FOOTER_SIZE_FACTOR)))
    body_size=$((vp_height * BODY_SIZE_FACTOR / (HEADER_SIZE_FACTOR + BODY_SIZE_FACTOR + FOOTER_SIZE_FACTOR)))
    footer_size=$((vp_height * FOOTER_SIZE_FACTOR / (HEADER_SIZE_FACTOR + BODY_SIZE_FACTOR + FOOTER_SIZE_FACTOR)))

    # debug "header_size=$header_size, body_size=$body_size, footer_size=$footer_size"

    if [ "$SHOW_BATTERY" -eq 1 ]; then
        battery_icon_size=$((header_size * BATTERY_ICON_SIZE_RATIO / 100))
        battery_icon_x=$(((header_size - battery_icon_size) / 2))
        battery_icon_y=$(((header_size - battery_icon_size) / 2))

        # debug "battery_icon_size=$battery_icon_size, battery_icon_x=$battery_icon_x, battery_icon_y=$battery_icon_y"

        battery_font_size=$((header_size * BATTERY_FONT_SIZE_RATIO / 100))
        battery_bottom=$((vp_height - header_size))
        battery_left="$header_size"

        # debug "battery_font_size=$battery_font_size, battery_bottom=$battery_bottom, battery_left=$battery_left"
    fi

    hour_font_size=$((body_size * HOUR_FONT_SIZE_RATIO / 100))
    minute_font_size=$((body_size * MINUTE_FONT_SIZE_RATIO / 100))

    case "$ORIENTATION" in
        up|down)
            hour_display_area_size=$((body_size * $(abs "$HOUR_DISPLAY_AREA_SIZE_RATIO") / 100))
            hour_top=$((header_size + (HOUR_DISPLAY_AREA_SIZE_RATIO >= 0 ? 0 : body_size - hour_display_area_size)))
            hour_bottom=$((vp_height - (header_size + (HOUR_DISPLAY_AREA_SIZE_RATIO >= 0 ? hour_display_area_size : body_size))))
            hour_left=0
            hour_right=0

            minute_display_area_size=$((body_size * $(abs "$MINUTE_DISPLAY_AREA_SIZE_RATIO") / 100))
            minute_top=$((header_size + (MINUTE_DISPLAY_AREA_SIZE_RATIO >= 0 ? 0 : body_size - minute_display_area_size)))
            minute_bottom=$((vp_height - (header_size + (MINUTE_DISPLAY_AREA_SIZE_RATIO >= 0 ? minute_display_area_size : body_size))))
            minute_left=0
            minute_right=0
            ;;
        left|right)
            hour_display_area_size=$((vp_width * $(abs "$HOUR_DISPLAY_AREA_SIZE_RATIO") / 100))
            hour_top="$header_size"
            hour_bottom="$footer_size"
            hour_left=$((HOUR_DISPLAY_AREA_SIZE_RATIO >= 0 ? 0 : vp_width - hour_display_area_size))
            hour_right=$((vp_width - (HOUR_DISPLAY_AREA_SIZE_RATIO >= 0 ? hour_display_area_size : vp_width)))

            minute_display_area_size=$((vp_width * $(abs "$MINUTE_DISPLAY_AREA_SIZE_RATIO") / 100))
            minute_top="$header_size"
            minute_bottom="$footer_size"
            minute_left=$((MINUTE_DISPLAY_AREA_SIZE_RATIO >= 0 ? 0 : vp_width - minute_display_area_size))
            minute_right=$((vp_width - (MINUTE_DISPLAY_AREA_SIZE_RATIO >= 0 ? minute_display_area_size : vp_width)))
            ;;
        *)
            warning "Unsupported orientation: $ORIENTATION."
            return 1
            ;;
    esac

    # debug "hour_font_size=$hour_font_size, hour_display_area_size=$hour_display_area_size, hour_top=$hour_top, hour_bottom=$hour_bottom, hour_left=$hour_left, hour_right=$hour_right"

    # debug "minute_font_size=$minute_font_size, minute_display_area_size=$minute_display_area_size, minute_top=$minute_top, minute_bottom=$minute_bottom, minute_left=$minute_left, minute_right=$minute_right"

    info_font_size=$((footer_size * INFO_FONT_SIZE_RATIO / 100))
    info_display_area_size=$((footer_size * $(abs "$INFO_DISPLAY_AREA_SIZE_RATIO") / 100))
    info_top=$((header_size + body_size + (INFO_DISPLAY_AREA_SIZE_RATIO >= 0 ? 0 : footer_size - info_display_area_size)))
    info_bottom=$((vp_height - (header_size + body_size + (INFO_DISPLAY_AREA_SIZE_RATIO >= 0 ? info_display_area_size : footer_size))))

    # debug "info_font_size=$info_font_size, info_display_area_size=$info_display_area_size, info_top=$info_top, info_bottom=$info_bottom"

    # 4. Render
    render_status=0

    if ! render -c; then
        warning "Failed to clear."
        render_status=1
    fi

    if [ "$SHOW_BATTERY" -eq 1 ]; then
        if ! render \
            -g "file=$battery_icon,x=$battery_icon_x,y=$battery_icon_y,w=$battery_icon_size,h=$battery_icon_size" ; then
            warning "Failed to render battery icon."
            render_status=1
        fi

        if ! render \
            -t "regular=$HEADER_FONT,px=$battery_font_size,bottom=$battery_bottom,left=$battery_left" \
            -M "${battery_level:+"$battery_level%"}"; then
            warning "Failed to render battery level."
            render_status=1
        fi
    fi

    if ! render \
        -t "regular=$BODY_FONT,px=$hour_font_size,top=$hour_top,bottom=$hour_bottom,left=$hour_left,right=$hour_right" \
        -mM "$hour"; then
        warning "Failed to render hour."
        render_status=1
    fi

    if ! render \
        -t "regular=$BODY_FONT,px=$minute_font_size,top=$minute_top,bottom=$minute_bottom,left=$minute_left,right=$minute_right" \
        -mM "$minute"; then
        warning "Failed to render minute."
        render_status=1
    fi

    if ! render \
        -t "regular=$FOOTER_FONT,px=$info_font_size,top=$info_top" \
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
    local before_snapshot
    local after_snapshot
    local wakeup_expected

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

    if [ -n "$WAKEUP_CHECKER" ]; then
        if ! before_snapshot=$("$WAKEUP_CHECKER" "capture"); then
            error "Failed to capture snapshot."
            return 1
        fi

        debug "Before snapshot: $before_snapshot."
    else
        if ! expected_rtc_wake_at=$(get_rtc_wakealarm); then
            error "Failed to get rtc wakealarm."
            return 1
        fi
        debug "Expected RTC wake at $expected_rtc_wake_at."
    fi

    if ! suspend_memory; then
        error "Failed to suspend memory."
        return 1
    fi

    if [ -n "$WAKEUP_CHECKER" ]; then
        if ! after_snapshot=$("$WAKEUP_CHECKER" "capture"); then
            error "Failed to capture snapshot."
            return 1
        fi

        debug "After snapshot: $after_snapshot."

        if ! wakeup_expected=$("$WAKEUP_CHECKER" "evaluate" "$before_snapshot" "$after_snapshot"); then
            error "Failed to evaluate wakeup."
            return 1
        fi
    else
        if ! rtc_wake_at=$(get_rtc_since_epoch); then
            error "Failed to get rtc since epoch."
            return 1
        fi

        debug "RTC wake at: $rtc_wake_at"

        if [ "$rtc_wake_at" -ge "$expected_rtc_wake_at" ]; then
            wakeup_expected="1"
        else
            wakeup_expected="0"
        fi
    fi

    debug "Wakeup expected: $wakeup_expected."
    printf '%s\n' "$wakeup_expected"

    return 0
}

run() {
    local cycle
    local wakeup_expected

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
            if ! wakeup_expected=$(suspend); then
                error "Failed to suspend."
                return 1
            fi

            if [ "$wakeup_expected" -ne 1 ]; then
                warning "Suspend was unexpectedly interrupted."
                break
            fi
        fi
    done

    return 0
}

acquire_lock() {
    local lock_file

    lock_file="$KINDLE_CLOCK_HOME/kindle-clock.lock"

    if ! exec 9>"$lock_file"; then
        error "Failed to open file."
        return 1
    fi

    if ! flock -n 9; then
        error "Failed to lock file."
        return 1
    fi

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

handle_validation() {
    local arg
    local value
    local validator
    local validator_status

    arg="$1"
    value="$2"
    validator="$3"
    shift 3

    "$validator" "$value" "$@"
    validator_status=$?

    if [ "$validator_status" -ne 0 ]; then
        if [ "$validator_status" -eq 2 ]; then
            error "Validation failed for '$arg': $value."
        else
            error "Failed to validate '$arg': $value."
        fi
        return 1
    fi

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
            *,*)
                arg="${config%%","*}"
                config="${config#*","}"
                ;;
            *)
                arg="$config"
                config=""
                ;;
        esac

        case "$config" in
            *,*)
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
                *,*)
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
                *=*)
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

            handle_validation "$arg" "$value" "$validator" $validator_args || return 1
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
    local wakeup_checker
    local battery_icon_unknown
    local battery_icon_charging
    local battery_icon_full
    local battery_icon_medium
    local battery_icon_low
    local battery_icon_warning
    local time_update_interval
    local ntp_server
    local weather_update_interval
    local weather_update_timeout
    local weather_location

    # 1. Parse and validate arguments

    #region
    arg_configs="--verbose,0,validate_boolean
--delay,0,validate_gte=0
--language,en,validate_nonempty
--max-cycles,-1,validate_int
--suspend-seconds,60,validate_gte=10
--wakeup-checker
--flash-interval,30,validate_gte=1
--display-mode,system,validate_enum=light dark system
--framebuffer,fb0,validate_nonempty
--rotation-offset,3,validate_enum=0 1 2 3
--orientation,up,validate_enum=up down left right
--timezone,UTC-0,validate_nonempty
--use-24-hour,1,validate_boolean
--header-font,$KINDLE_CLOCK_HOME/fonts/Inter_24pt-Regular.ttf,validate_file
--body-font,$KINDLE_CLOCK_HOME/fonts/digital-7 (mono).ttf,validate_file
--footer-font,$KINDLE_CLOCK_HOME/fonts/NotoSans-Regular.ttf,validate_file
--header-size-factor,1,validate_gte=1
--body-size-factor,18,validate_gte=1
--footer-size-factor,1,validate_gte=1
--battery-icon-size-ratio,75,validate_gte=0,validate_lte=100
--battery-font-size-ratio,60,validate_gte=0,validate_lte=100
--hour-display-area-size-ratio,66,validate_gte=-100,validate_lte=100
--hour-font-size-ratio,45,validate_gte=0,validate_lte=100
--minute-display-area-size-ratio,-66,validate_gte=-100,validate_lte=100
--minute-font-size-ratio,45,validate_gte=0,validate_lte=100
--info-display-area-size-ratio,100,validate_gte=-100,validate_lte=100
--info-font-size-ratio,90,validate_gte=0,validate_lte=100
--show-battery,1,validate_boolean
--battery-icon-unknown,$KINDLE_CLOCK_HOME/images/battery-unknown.png
--battery-icon-charging,$KINDLE_CLOCK_HOME/images/battery-charging.png
--battery-icon-full,$KINDLE_CLOCK_HOME/images/battery-full.png
--battery-icon-medium,$KINDLE_CLOCK_HOME/images/battery-medium.png
--battery-icon-low,$KINDLE_CLOCK_HOME/images/battery-low.png
--battery-icon-warning,$KINDLE_CLOCK_HOME/images/battery-warning.png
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

    VERBOSE=$(get_value "$parsed" "--verbose") || { VERBOSE=""; return 1; }
    DELAY=$(get_value "$parsed" "--delay") || { DELAY=""; return 1; }
    LANGUAGE=$(get_value "$parsed" "--language") || { LANGUAGE=""; return 1; }
    MAX_CYCLES=$(get_value "$parsed" "--max-cycles") || { MAX_CYCLES=""; return 1; }
    SUSPEND_SECONDS=$(get_value "$parsed" "--suspend-seconds") || { SUSPEND_SECONDS=""; return 1; }

    wakeup_checker=$(get_value "$parsed" "--wakeup-checker") || return 1
    if [ -n "$wakeup_checker" ]; then
        handle_validation "--wakeup-checker" "$wakeup_checker" "validate_exec" || return 1
        WAKEUP_CHECKER="$wakeup_checker"
    fi

    FLASH_INTERVAL=$(get_value "$parsed" "--flash-interval") || { FLASH_INTERVAL=""; return 1; }
    DISPLAY_MODE=$(get_value "$parsed" "--display-mode") || { DISPLAY_MODE=""; return 1; }
    FRAMEBUFFER=$(get_value "$parsed" "--framebuffer") || { FRAMEBUFFER=""; return 1; }
    ROTATION_OFFSET=$(get_value "$parsed" "--rotation-offset") || { ROTATION_OFFSET=""; return 1; }
    ORIENTATION=$(get_value "$parsed" "--orientation") || { ORIENTATION=""; return 1; }
    TIMEZONE=$(get_value "$parsed" "--timezone") || { TIMEZONE=""; return 1; }
    USE_24_HOUR=$(get_value "$parsed" "--use-24-hour") || { USE_24_HOUR=""; return 1; }
    HEADER_FONT=$(get_value "$parsed" "--header-font") || { HEADER_FONT=""; return 1; }
    BODY_FONT=$(get_value "$parsed" "--body-font") || { BODY_FONT=""; return 1; }
    FOOTER_FONT=$(get_value "$parsed" "--footer-font") || { FOOTER_FONT=""; return 1; }
    HEADER_SIZE_FACTOR=$(get_value "$parsed" "--header-size-factor") || { HEADER_SIZE_FACTOR=""; return 1; }
    BODY_SIZE_FACTOR=$(get_value "$parsed" "--body-size-factor") || { BODY_SIZE_FACTOR=""; return 1; }
    FOOTER_SIZE_FACTOR=$(get_value "$parsed" "--footer-size-factor") || { FOOTER_SIZE_FACTOR=""; return 1; }
    BATTERY_ICON_SIZE_RATIO=$(get_value "$parsed" "--battery-icon-size-ratio") || { BATTERY_ICON_SIZE_RATIO=""; return 1; }
    BATTERY_FONT_SIZE_RATIO=$(get_value "$parsed" "--battery-font-size-ratio") || { BATTERY_FONT_SIZE_RATIO=""; return 1; }
    HOUR_DISPLAY_AREA_SIZE_RATIO=$(get_value "$parsed" "--hour-display-area-size-ratio") || { HOUR_DISPLAY_AREA_SIZE_RATIO=""; return 1; }
    HOUR_FONT_SIZE_RATIO=$(get_value "$parsed" "--hour-font-size-ratio") || { HOUR_FONT_SIZE_RATIO=""; return 1; }
    MINUTE_DISPLAY_AREA_SIZE_RATIO=$(get_value "$parsed" "--minute-display-area-size-ratio") || { MINUTE_DISPLAY_AREA_SIZE_RATIO=""; return 1; }
    MINUTE_FONT_SIZE_RATIO=$(get_value "$parsed" "--minute-font-size-ratio") || { MINUTE_FONT_SIZE_RATIO=""; return 1; }
    INFO_DISPLAY_AREA_SIZE_RATIO=$(get_value "$parsed" "--info-display-area-size-ratio") || { INFO_DISPLAY_AREA_SIZE_RATIO=""; return 1; }
    INFO_FONT_SIZE_RATIO=$(get_value "$parsed" "--info-font-size-ratio") || { INFO_FONT_SIZE_RATIO=""; return 1; }

    SHOW_BATTERY=$(get_value "$parsed" "--show-battery") || { SHOW_BATTERY=""; return 1; }
    battery_icon_unknown=$(get_value "$parsed" "--battery-icon-unknown") || return 1
    battery_icon_charging=$(get_value "$parsed" "--battery-icon-charging") || return 1
    battery_icon_full=$(get_value "$parsed" "--battery-icon-full") || return 1
    battery_icon_medium=$(get_value "$parsed" "--battery-icon-medium") || return 1
    battery_icon_low=$(get_value "$parsed" "--battery-icon-low") || return 1
    battery_icon_warning=$(get_value "$parsed" "--battery-icon-warning") || return 1

    if [ "$SHOW_BATTERY" -eq 1 ]; then
        handle_validation "--battery-icon-unknown" "$battery_icon_unknown" "validate_file" || return 1
        BATTERY_ICON_UNKNOWN="$battery_icon_unknown"

        handle_validation "--battery-icon-charging" "$battery_icon_charging" "validate_file" || return 1
        BATTERY_ICON_CHARGING="$battery_icon_charging"

        handle_validation "--battery-icon-full" "$battery_icon_full" "validate_file" || return 1
        BATTERY_ICON_FULL="$battery_icon_full"

        handle_validation "--battery-icon-medium" "$battery_icon_medium" "validate_file" || return 1
        BATTERY_ICON_MEDIUM="$battery_icon_medium"

        handle_validation "--battery-icon-low" "$battery_icon_low" "validate_file" || return 1
        BATTERY_ICON_LOW="$battery_icon_low"

        handle_validation "--battery-icon-warning" "$battery_icon_warning" "validate_file" || return 1
        BATTERY_ICON_WARNING="$battery_icon_warning"
    fi

    KEEP_WIRELESS_ENABLED=$(get_value "$parsed" "--keep-wireless-enabled") || { KEEP_WIRELESS_ENABLED=""; return 1; }
    WIRELESS_CONNECT_TIMEOUT=$(get_value "$parsed" "--wireless-connect-timeout") || { WIRELESS_CONNECT_TIMEOUT=""; return 1; }
    WIRELESS_RECONNECT_COUNT=$(get_value "$parsed" "--wireless-reconnect-count") || { WIRELESS_RECONNECT_COUNT=""; return 1; }

    ENABLE_TIME_UPDATE=$(get_value "$parsed" "--enable-time-update") || { ENABLE_TIME_UPDATE=""; return 1; }
    time_update_interval=$(get_value "$parsed" "--time-update-interval") || return 1
    ntp_server=$(get_value "$parsed" "--ntp-server") || return 1

    if [ "$ENABLE_TIME_UPDATE" -eq 1 ]; then
        handle_validation "--time-update-interval" "$time_update_interval" "validate_gte" 1 || return 1
        TIME_UPDATE_INTERVAL="$time_update_interval"

        handle_validation "--ntp-server" "$ntp_server" "validate_nonempty" || return 1
        NTP_SERVER="$ntp_server"
    fi

    ENABLE_WEATHER=$(get_value "$parsed" "--enable-weather") || { ENABLE_WEATHER=""; return 1; }
    weather_update_interval=$(get_value "$parsed" "--weather-update-interval") || return 1
    weather_update_timeout=$(get_value "$parsed" "--weather-update-timeout") || return 1
    weather_location=$(get_value "$parsed" "--weather-location") || return 1

    if [ "$ENABLE_WEATHER" -eq 1 ]; then
        handle_validation "--weather-update-interval" "$weather_update_interval" "validate_gte" 1 || return 1
        WEATHER_UPDATE_INTERVAL="$weather_update_interval"

        handle_validation "--weather-update-timeout" "$weather_update_timeout" "validate_gte" 1 || return 1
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

    if ! TRANSLATIONS=$(get_translations); then
        warning "Failed to get translations."
        TRANSLATIONS=""
    fi

    if ! WTTR_LANGUAGE=$(get_wttr_language); then
        warning "Failed to get WTTR language."
        WTTR_LANGUAGE=""
    fi
    info "Weather language: $WTTR_LANGUAGE"

    if ! PREVENT_SCREEN_SAVER=$(get_prevent_screen_saver); then
        warning "Failed to get prevent screen saver."
        PREVENT_SCREEN_SAVER=""
    fi
    info "Prevent screen saver: $PREVENT_SCREEN_SAVER"

    if ! WIRELESS_ENABLE=$(get_wireless_enable); then
        warning "Failed to get wireless enable."
        WIRELESS_ENABLE=""
    fi
    info "Wireless enable: $WIRELESS_ENABLE"

    if ! IS_TIME_AUTO_UPDATE_ENABLED=$(get_is_time_auto_update_enabled); then
        warning "Failed to get is time auto update enabled."
        IS_TIME_AUTO_UPDATE_ENABLED=""
    fi
    info "Is time auto update enabled: $IS_TIME_AUTO_UPDATE_ENABLED"

    if ! ROTATION=$(get_rotation); then
        warning "Failed to get rotation."
        ROTATION=""
    fi
    info "Rotation: $ROTATION"

    if ! FRAMEBUFFER_SIZE=$(get_framebuffer_size); then
        error "Failed to get framebuffer size."
        FRAMEBUFFER_SIZE=""
        return 1
    fi
    info "Framebuffer size: $FRAMEBUFFER_SIZE"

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
    local rotation

    if ! set_prevent_screen_saver "1"; then
        warning "Failed to set prevent screen saver: 1"
    fi

    if ! set_disable_time_auto_update; then
        warning "Failed to set disable time auto update."
    fi

    case "$ORIENTATION" in
        up)
            rotation=0
            ;;
        right)
            rotation=1
            ;;
        down)
            rotation=2
            ;;
        left)
            rotation=3
            ;;
        *)
            error "Unsupported orientation: $ORIENTATION."
            return 1
            ;;
    esac

    rotation=$(((rotation + ROTATION_OFFSET) % 4))

    if ! set_rotation "$rotation"; then
        error "Failed to set rotation: $rotation."
        return 1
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
            true)
                if ! set_enable_time_auto_update; then
                    warning "Failed to set enabled time auto update."
                fi
                ;;
            false)
                if ! set_disable_time_auto_update; then
                    warning "Failed to set enabled time auto update."
                fi
                ;;
            *)
                warning "Unsupported is time auto update enabled: $IS_TIME_AUTO_UPDATE_ENABLED."
                ;;
        esac
    fi

    if [ -n "$ROTATION" ]; then
        if ! set_rotation "$ROTATION"; then
            warning "Failed to set rotation: $ROTATION."
        fi
    fi
}

main () {
    if ! init "$@"; then
        error "Failed to init."
        return 1
    fi

    if ! acquire_lock; then
        error "Failed to acquire lock."
        return 1
    fi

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

    return 0
}

main "$@"
exit $?