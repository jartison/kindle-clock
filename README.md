# Kindle Clock

A customizable e-ink clock for jailbroken Kindle devices.

Kindle Clock uses FBInk to render a digital clock directly on the Kindle display. The application runs entirely locally on the Kindle — it does not rely on a remote service or web page to render the clock. It can also display the date, weather, and battery status, periodically synchronize system time, and use RTC wake alarms to reduce power consumption between screen updates.

The project is currently developed and tested primarily on the Kindle 7 (WP63GW). Other Kindle models may also be compatible, depending on their hardware, firmware, and available system components.

<p align="center">
  <img src="demo.jpg" alt="Kindle Clock Demo" width="600">
</p>

## Features

- **12/24-hour format** — Supports both 12-hour and 24-hour clock formats.
- **Display mode** — Supports light mode, dark mode, and following the Kindle system display mode.
- **Weather** — Retrieves current weather information from [wttr.in](https://wttr.in/).
- **Battery status** — Displays battery level and charging status with customizable icons.
- **Time synchronization** — Synchronizes system time using NTP.
- **Customizable layout** — Adjusts the relative sizes of the status, main, and secondary areas.
- **Customizable fonts** — Supports separate fonts and font scaling for different display areas.
- **Power management** — Uses RTC wake alarms and memory suspend when available to reduce power consumption between screen updates.
- **Configurable refresh** — Supports periodic screen flashing to help maintain e-ink display quality.
- **Wireless management** — Controls wireless connectivity for network tasks and can restore its original state on exit.
- **Custom exit criterion** — Supports an external exit criterion checker for detecting device-specific events, such as a power button press during suspend.

## Installation

1. Copy the project directory to the Kindle:

   ```text
   /mnt/us/extensions/kindle-clock
   ```

2. Ensure that `main.sh` and the FBInk executable are accessible.

3. Configure a KUAL menu entry to launch the script:

   ```sh
   sh /mnt/us/extensions/kindle-clock/main.sh
   ```

4. If you use an exit criterion checker, ensure that the script has executable permission:

   ```sh
   chmod +x /path/to/exit_criterion_checker.sh
   ```

5. Launch Kindle Clock from KUAL.

## Usage

Kindle Clock accepts command-line arguments for configuring its behavior and appearance.

Example:

```sh
sh /mnt/us/extensions/kindle-clock/main.sh \
    --language zh-Hans \
    --timezone UTC-8 \
    --weather-location Beijing
```

Arguments use the `--option value` format. Each option and its value must be supplied as separate command-line arguments.

### Command-line Options

The following table describes the default values and validation rules for each option.

| Option | Default | Valid values / rules | Description |
|---|---|---|---|
| `--verbose` | `0` | `0` or `1` | Enable debug logging (`1` to enable). |
| `--delay` | `0` | Integer ≥ 0 | Delay before starting the main loop, in seconds. |
| `--language` | `en` | Non-empty string | Localization language identifier. |
| `--max-cycles` | `-1` | Integer | Maximum number of display cycles. Values less than or equal to zero mean unlimited cycles. |
| `--suspend-seconds` | `60` | Integer ≥ 10 | Base suspend interval, in seconds. |
| `--exit-criterion-checker` | *(empty)* | Empty or path to an executable regular file | External script used to detect device-specific exit criterion. Empty disables exit criterion checking. |
| `--flash-interval` | `30` | Integer ≥ 1 | Flash the screen on the first display cycle and every N refreshes thereafter. |
| `--display-mode` | `system` | `light`, `dark`, or `system` | Display mode. `system` follows the Kindle system setting. |
| `--timezone` | `UTC-0` | Non-empty string | Time zone used for displaying the clock. |
| `--use-24-hour` | `1` | `0` or `1` | Use the 24-hour clock format (`0` to use the 12-hour format). |
| `--status-font` | `fonts/Inter_24pt-Regular.ttf` | Path to an existing regular file | Font used in the status area. |
| `--main-font` | `fonts/digital-7 (mono).ttf` | Path to an existing regular file | Font used in the main area. |
| `--secondary-font` | `fonts/NotoSans-Regular.ttf` | Path to an existing regular file | Font used in the secondary area. |
| `--status-size-factor` | `1` | Integer ≥ 1 | Relative size factor of the status area. |
| `--main-size-factor` | `9` | Integer ≥ 1 | Relative size factor of the main area. |
| `--secondary-size-factor` | `1` | Integer ≥ 1 | Relative size factor of the secondary area. |
| `--main-layout-density` | `66` | Integer from 0 to 100 | Controls the internal layout density of the main area. |
| `--status-image-size-scale` | `75` | Integer from 0 to 100 | Battery icon size as a percentage of the status area size. |
| `--status-font-size-scale` | `60` | Integer from 0 to 100 | Status font size as a percentage of the status area size. |
| `--main-font-size-scale` | `90` | Integer from 0 to 100 | Main font size as a percentage of the main area size. |
| `--secondary-font-size-scale` | `90` | Integer from 0 to 100 | Secondary font size as a percentage of the secondary area size. |
| `--show-battery` | `1` | `0` or `1` | Enable battery status display (`0` to disable). |
| `--battery-image-unknown` | `images/battery-unknown.png` | Path to an existing regular file | Battery icon used when the battery state is unknown. |
| `--battery-image-charging` | `images/battery-charging.png` | Path to an existing regular file | Battery icon used while charging. |
| `--battery-image-full` | `images/battery-full.png` | Path to an existing regular file | Battery icon used for a high battery level. |
| `--battery-image-medium` | `images/battery-medium.png` | Path to an existing regular file | Battery icon used for a medium battery level. |
| `--battery-image-low` | `images/battery-low.png` | Path to an existing regular file | Battery icon used for a low battery level. |
| `--battery-image-warning` | `images/battery-warning.png` | Path to an existing regular file | Battery icon used for a critically low or unknown battery level. |
| `--keep-wireless-enabled` | `1` | `0` or `1` | Keep wireless enabled after network tasks (`0` to restore the disabled state). |
| `--wireless-connect-timeout` | `30` | Integer ≥ 1 | Connection wait interval, in seconds. |
| `--wireless-reconnect-count` | `2` | Integer ≥ 0 | Maximum number of wireless reconnect attempts. |
| `--enable-time-update` | `1` | `0` or `1` | Enable periodic NTP synchronization (`0` to disable). |
| `--time-update-interval` | `86400` | Integer ≥ 1 | Time synchronization interval, in seconds. Used when time synchronization is enabled. |
| `--ntp-server` | `pool.ntp.org` | Non-empty string | NTP server hostname. Used when time synchronization is enabled. |
| `--enable-weather` | `1` | `0` or `1` | Enable the weather feature (`0` to disable). |
| `--weather-update-interval` | `3600` | Integer ≥ 1 | Weather update interval, in seconds. Used when weather is enabled. |
| `--weather-update-timeout` | `30` | Integer ≥ 1 | Weather request timeout, in seconds. Used when weather is enabled. |
| `--weather-location` | *(empty)* | Any string, including empty | Location used for weather queries. If empty, wttr.in attempts to determine the location automatically based on the request IP address. |

**Notes:**
- Time update settings are validated only when time update is enabled.
- Weather update settings are validated only when weather is enabled.
- The default font and battery image paths are located under the Kindle Clock project directory.

## Exit Criterion Checker

The exit criterion checker is an optional external script used to detect device-specific events that should cause Kindle Clock to stop running.

For example, on a Kindle device, a power button press during memory suspend may need to terminate the clock instead of allowing it to resume its normal update loop.

Because hardware and firmware behavior can differ between Kindle models, this detection logic is kept outside `main.sh`. A device-specific checker can be supplied through `--exit-criterion-checker`, while the main application remains independent of the underlying hardware implementation.

### Execution Protocol

When an exit criterion checker is configured, `main.sh` invokes it twice for each suspend cycle.

**1. Before suspend: obtain a checkpoint**

The checker is called without arguments:

```sh
/path/to/exit_criterion_checker.sh
```

It must:

- Obtain the current state that will be used as a checkpoint.
- Print that state to standard output.
- Return `0` if the checkpoint was obtained successfully.
- Return a non-zero status if the check could not be performed.

The output is saved by `main.sh` and passed to the next invocation.

**2. After resume: check for an exit criterion**

The checker is called with the previously obtained checkpoint as its only argument:

```sh
/path/to/exit_criterion_checker.sh "$previous_state"
```

It must:

- Obtain the current state.
- Compare it with the checkpoint supplied by `main.sh`.
- Return `0` if no exit criterion is detected.
- Return `2` if an exit criterion is detected.
- Return any other non-zero status if the check could not be performed.

The second invocation does not need to print a result. `main.sh` determines the outcome from the exit status.

| Exit status | Meaning |
|---|---|
| `0` | No exit criterion detected; continue running. |
| `2` | Exit criterion detected; stop Kindle Clock. |
| Any other non-zero value | Checker execution failed; treat it as an error. |

### Example: Kindle 7 Power Button Detection

The following example illustrates an exit criterion checker for the Kindle 7 (WP63GW).

On this device, the power button press and release events can be observed through the IRQ counters in `/proc/interrupts`. The checker records both counters before suspend and compares them after resume. If either counter has increased, it reports an exit criterion

```sh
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

    if ! state=$(get_irq_state); then
        state=""
        return 1
    fi

    press_count=${state%%,*}
    rel_count=${state#*,}

    if [ "$#" -ge 1 ]; then
        prev_state="$1"
        prev_press_count=${prev_state%%,*}
        prev_rel_count=${prev_state#*,}

        if [ "$press_count" -gt "$prev_press_count" ] || [ "$rel_count" -gt "$prev_rel_count" ]; then
            return 2
        else
            printf "%s\n" "$state"
        fi
    else
        printf "%s\n" "$state"
    fi

    return 0
}

main "$@"
exit $?
```

This example is specific to the observed IRQ names and `/proc/interrupts` format on the Kindle 7 (WP63GW). Other Kindle models may require a different implementation.

## Localization

Kindle Clock uses its own localization files instead of relying on system locale settings.

Localization files are stored in the `languages/` directory and use key-value pairs.

The weather service has a separate language mapping file:

```text
config/wttr-languages.txt
```

This maps the application's language identifier to a language code supported by wttr.in.

## Network Tasks

Network tasks are performed after each screen update when their respective update intervals have elapsed.

### Time Synchronization

System time is synchronized using `ntpdate` and the configured NTP server.

Default interval: **24 hours**.

### Weather Updates

Weather information is retrieved from wttr.in using `curl`.

If a weather request fails, the last successfully retrieved weather information is retained.

Wireless connectivity is checked before network tasks are performed. If the connection is not established, Kindle Clock can attempt to reconnect.