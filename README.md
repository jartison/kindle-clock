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
- **Configurable orientation** — Supports adjusting the screen orientation.
- **Weather** — Retrieves current weather information from [wttr.in](https://wttr.in/).
- **Battery status** — Displays battery level and charging status with customizable icons.
- **Time synchronization** — Synchronizes system time using NTP.
- **Customizable layout** — Adjusts the relative sizes of the status, primary, and secondary areas.
- **Customizable fonts** — Supports separate fonts and font scaling for different display areas.
- **Power management** — Uses RTC wake alarms and memory suspend when available to reduce power consumption between screen updates.
- **Configurable refresh** — Supports periodic screen flashing to help maintain e-ink display quality.
- **Wireless management** — Controls wireless connectivity for network tasks and can restore its original state on exit.
- **Custom expected wakeup checker** — Allows specifying an external checker to verify whether the device woke up as expected, using device-specific indicators such as power button IRQ activity.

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

4. If you use an expected wakeup checker, ensure that the script has executable permission:

   ```sh
   chmod +x /path/to/expected_wakeup_checker.sh
   ```

5. Launch Kindle Clock from KUAL.

## Usage

Kindle Clock accepts command-line arguments for configuring its behavior and appearance.

Arguments use the `--option value` format. Each option and its value must be supplied as separate command-line arguments.

Example:

```sh
sh /mnt/us/extensions/kindle-clock/main.sh \
    --language zh-Hans \
    --timezone UTC-8 \
    --weather-location Beijing
```

### Command-line Options

The following table describes the default values and validation rules for each option.

| Option | Default | Constraints | Description |
|---|---|---|---|
| `--verbose` | `0` | `0` or `1` | Enable debug logging (`1` to enable). |
| `--delay` | `0` | Integer ≥ 0 | Delay before starting the main loop, in seconds. |
| `--language` | `en` | Non-empty string | Localization language identifier. |
| `--max-cycles` | `-1` | Integer | Maximum number of display cycles. Values less than or equal to zero mean unlimited cycles. |
| `--suspend-seconds` | `60` | Integer ≥ 10 | Base suspend interval, in seconds. |
| `--expected-wakeup-checker` | *(empty)* | Empty or path to an executable regular file | Optional external script for verifying whether the device woke up as expected. If empty, it is verified whether the device woke up at the expected time. |
| `--flash-interval` | `30` | Integer ≥ 1 | Flash the screen on the first display cycle and every N refreshes thereafter. |
| `--display-mode` | `system` | `light`, `dark`, or `system` | Display mode. `system` follows the Kindle system setting. |
| `--framebuffer` | `fb0` | Non-empty string | Framebuffer device used for display operations. |
| `--rotation-offset` | `3` | `0`, `1`, `2`, or `3` | Rotation offset applied to the framebuffer's default orientation. |
| `--orientation` | `up` | `up`, `down`, `left`, or `right` | Desired clock display orientation. |
| `--timezone` | `UTC-0` | Non-empty string | Time zone used for displaying the clock. |
| `--use-24-hour` | `1` | `0` or `1` | Use the 24-hour clock format (`0` to use the 12-hour format). |
| `--status-font` | `fonts/Inter_24pt-Regular.ttf` | Path to an existing regular file | Font used in the status area. |
| `--primary-font` | `fonts/digital-7 (mono).ttf` | Path to an existing regular file | Font used in the primary area. |
| `--secondary-font` | `fonts/NotoSans-Regular.ttf` | Path to an existing regular file | Font used in the secondary area. |
| `--status-size-factor` | `1` | Integer ≥ 1 | Relative size factor of the status area. |
| `--primary-size-factor` | `18` | Integer ≥ 1 | Relative size factor of the primary area. |
| `--secondary-size-factor` | `1` | Integer ≥ 1 | Relative size factor of the secondary area. |
| `--battery-image-size-scale` | `75` | Integer from 0 to 100 | Battery icon size as a percentage of the status area size. |
| `--battery-font-size-scale` | `60` | Integer from 0 to 100 | Battery text size as a percentage of the status area size. |
| `--hour-font-size-scale` | `90` | Integer from 0 to 100 | Hour font size scale. |
| `--hour-display-area-size-scale` | `50` | Integer from 0 to 100 | Hour display area size as a percentage of the available primary area dimension. |
| `--minute-font-size-scale` | `90` | Integer from 0 to 100 | Minute font size scale. |
| `--minute-display-area-size-scale` | `50` | Integer from 0 to 100 | Minute display area size as a percentage of the available primary area dimension. |
| `--info-font-size-scale` | `90` | Integer from 0 to 100 | Font size scale for informational text. |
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

### Starting and Stopping

Launch Kindle Clock from KUAL.

To stop Kindle Clock, press the power button. If no expected wakeup checker is specified, it is verified whether the device woke up at the expected time. In most cases, pressing the power button will cause the device to wake up earlier than expected, causing Kindle Clock to exit. However, other operations, such as connecting the charger or connecting the Kindle to a PC, may also cause an early wakeup. If you want Kindle Clock to exit only when the power button is pressed, you can implement and specify a custom expected wakeup checker to distinguish power button events from other wakeup events.

## Expected Wakeup Checker

The expected wakeup checker verifies whether Kindle Clock woke up as expected. 

An optional external script can be specified through `--expected-wakeup-checker` to provide an alternative checking mechanism based on device-specific indicators.

For example, on some Kindle models, a power button press during memory suspend can be detected by monitoring the power management chip's IRQ counters. If the counters increase, the wakeup is considered unexpected, and Kindle Clock stops running.

This design allows different Kindle models to use hardware-specific wakeup detection without introducing device-dependent logic into `main.sh`.

### Execution Protocol

For each suspend cycle, `main.sh` invokes the expected wakeup checker twice, using the same calling convention.

The checker is called with exactly one argument, which contains the previously obtained state. An empty argument indicates that no previous state is available and no comparison is required.

**1. Before suspend: obtain the initial state**

The checker is called with an empty argument:

```sh
/path/to/expected_wakeup_checker.sh ""
```

It must:

- Obtain the current state to be used as a checkpoint.
- Print the current state to standard output.
- Return `0` to indicate that the state was obtained successfully.
- Return any other non-zero status if the operation could not be performed.

Since the argument is empty, no comparison is performed.

The output is saved by `main.sh` and passed to the next invocation.

**2. After wakeup: verify the wakeup**

The checker is called with the previously obtained state as its only argument:

```sh
/path/to/expected_wakeup_checker.sh "$previous_state"
```

It must:

- Obtain the current state.
- Compare the current state with the previously obtained state.
- Print the current state to standard output.
- Return `0` if the wakeup is as expected.
- Return `2` if the wakeup is unexpected.
- Return any other non-zero status if the check could not be performed.

The output is saved by `main.sh` as the latest state.

**Exit Status**

| Exit status | Meaning |
|---|---|
| `0` | Expected wakeup; continue running. |
| `2` | Unexpected wakeup; stop Kindle Clock. |
| Any other non-zero value | Checker execution failed; treat it as an error. |

**Standard Output**

The checker must print the current state to standard output whenever it returns `0` or `2`. This allows `main.sh` to retain the latest state regardless of whether the wakeup was expected.

No specific output format is required, as the state is treated as an opaque value by `main.sh`.

### Example: Kindle 7 Power Button Detection

The following example demonstrates an expected wakeup checker for the Kindle 7 (WP63GW).

On this device, power button press and release events can be detected by monitoring the corresponding IRQ counters in `/proc/interrupts`.

Before suspend, the checker records both counters and outputs them as the current state. After wakeup, it compares the current counters with the previously recorded values. If either counter has increased, the wakeup is considered unexpected.

In both cases, the checker outputs the current counter values to standard output and returns the appropriate exit status:

- `0` if neither counter has increased, indicating an expected wakeup.
- `2` if either counter has increased, indicating an unexpected wakeup.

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

### Weather Updates

Weather information is retrieved from wttr.in using `curl`.

If a weather request fails, the last successfully retrieved weather information is retained.

Wireless connectivity is checked before network tasks are performed. If the connection is not established, Kindle Clock can attempt to reconnect.