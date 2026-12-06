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
- **Customizable layout** — Adjusts the relative sizes of the header, body and footer.
- **Customizable fonts** — Supports separate fonts and font scaling for different display areas.
- **Power management** — Uses RTC wake alarms and memory suspend when available to reduce power consumption between screen updates.
- **Configurable refresh** — Supports periodic screen flashing to help maintain e-ink display quality.
- **Wireless management** — Controls wireless connectivity for network tasks and can restore its original state on exit.
- **Custom wakeup checker** — Allows specifying an external checker to verify whether the device woke up as expected, using device-specific indicators such as power button IRQ activity.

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

4. If you use a wakeup checker, ensure that the script has executable permission:

   ```sh
   chmod +x /path/to/wakeup_checker.sh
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
| `--wakeup-checker` | *(empty)* | Empty or path to an executable regular file | Optional external script for verifying whether the device woke up as expected. If empty, it is verified whether the device woke up at the expected time. |
| `--flash-interval` | `30` | Integer ≥ 1 | Flash the screen on the first display cycle and every N refreshes thereafter. |
| `--display-mode` | `system` | `light`, `dark`, or `system` | Display mode. `system` follows the Kindle system setting. |
| `--framebuffer` | `fb0` | Non-empty string | Framebuffer device used for display operations. |
| `--rotation-offset` | `3` | `0`, `1`, `2`, or `3` | Rotation offset applied to the framebuffer's default orientation. |
| `--orientation` | `up` | `up`, `down`, `left`, or `right` | Desired clock display orientation. |
| `--timezone` | `UTC-0` | Non-empty string | Time zone used for displaying the clock. |
| `--use-24-hour` | `1` | `0` or `1` | Use the 24-hour clock format (`0` to use the 12-hour format). |
| `--header-font` | `fonts/Inter_24pt-Regular.ttf` | Path to an existing regular file | Font used in the header. |
| `--body-font` | `fonts/digital-7 (mono).ttf` | Path to an existing regular file | Font used in the body. |
| `--footer-font` | `fonts/NotoSans-Regular.ttf` | Path to an existing regular file | Font used in the footer. |
| `--header-size-factor` | `1` | Integer ≥ 1 | Relative size factor of the header. |
| `--body-size-factor` | `18` | Integer ≥ 1 | Relative size factor of the body. |
| `--footer-size-factor` | `1` | Integer ≥ 1 | Relative size factor of the footer. |
| `--battery-icon-size-ratio` | `75` | Integer from 0 to 100 | Battery icon size as a percentage of the header size. |
| `--battery-font-size-ratio` | `60` | Integer from 0 to 100 | Battery text size as a percentage of the header size. |
| `--hour-display-area-size-ratio` | `66` | Integer from -100 to 100 | Hour display area size as a percentage of the body size in portrait orientation or the viewport width in landscape orientation. A negative value anchors the display area to the opposite side. |
| `--hour-font-size-ratio` | `90` | Integer from 0 to 100 | Hour font size as a percentage of the body size. |
| `--minute-display-area-size-ratio` | `-66` | Integer from -100 to 100 | Minute display area size as a percentage of the body size in portrait orientation or the viewport width in landscape orientation. A negative value anchors the display area to the opposite side. |
| `--minute-font-size-ratio` | `90` | Integer from 0 to 100 | Minute font size as a percentage of the body size. |
| `--info-display-area-size-ratio` | `-66` | Integer from -100 to 100 | Info display area size as a percentage of the footer size. A negative value anchors the display area to the opposite side. |
| `--info-font-size-ratio` | `90` | Integer from 0 to 100 | Info font size as a percentage of the footer size. |
| `--show-battery` | `1` | `0` or `1` | Enable battery status display (`0` to disable). |
| `--battery-icon-unknown` | `images/battery-unknown.png` | Path to an existing regular file | Battery icon used when the battery state is unknown. |
| `--battery-icon-charging` | `images/battery-charging.png` | Path to an existing regular file | Battery icon used while charging. |
| `--battery-icon-full` | `images/battery-full.png` | Path to an existing regular file | Battery icon used for a high battery level. |
| `--battery-icon-medium` | `images/battery-medium.png` | Path to an existing regular file | Battery icon used for a medium battery level. |
| `--battery-icon-low` | `images/battery-low.png` | Path to an existing regular file | Battery icon used for a low battery level. |
| `--battery-icon-warning` | `images/battery-warning.png` | Path to an existing regular file | Battery icon used for a critically low or unknown battery level. |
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

To stop Kindle Clock, press the power button. If no wakeup checker is specified, it is verified whether the device woke up at the expected time. In most cases, pressing the power button will cause the device to wake up earlier than expected, causing Kindle Clock to exit. However, other operations, such as connecting the charger or connecting the Kindle to a PC, may also cause an early wakeup. If you want Kindle Clock to exit only when the power button is pressed, you can implement and specify a custom wakeup checker to distinguish power button events from other wakeup events.

## Wakeup Checker

The wakeup checker verifies whether Kindle Clock woke up as expected. 

An optional external script can be specified through `--wakeup-checker` to provide an alternative checking mechanism based on device-specific indicators.

For example, on some Kindle models, a power button press during memory suspend can be detected by monitoring the power management chip's IRQ counters. If the counters increase, the wakeup is considered unexpected, and Kindle Clock stops running.

This design allows different Kindle models to use hardware-specific wakeup detection without introducing device-dependent logic into `main.sh`.

### Execution Protocol

For each suspend cycle, `main.sh` invokes the wakeup checker to capture snapshots before and after suspend, then evaluate whether the wakeup was expected.

The checker supports two commands: `capture` and `evaluate`.

**1. Before suspend: capture the before snapshot**

The checker is invoked with the `capture` command:

```sh
/path/to/wakeup_checker.sh capture
```

It must:

- Capture the current snapshot to be used as a checkpoint.
- Print the captured snapshot to standard output.
- Return `0` if the snapshot was obtained successfully.
- Return `1` if the operation failed.

The output is saved by `main.sh` as the before snapshot.

**2. After wakeup: capture and evaluate the after snapshot**

The checker is first invoked with the `capture` command again, and the output is saved by `main.sh` as the after snapshot.

`main.sh` then invokes the checker with the `evaluate` command, passing the before and after snapshots as arguments:

```sh
/path/to/wakeup_checker.sh evaluate "$before_snapshot" "$after_snapshot"
```

It must:

- Evaluate the two supplied snapshots.
- Print `1` if the wakeup was expected, or `0` if it was unexpected.
- Return `0` if the evaluation was completed successfully.
- Return `1` if the evaluation failed.

**Exit Status**

For both commands, the exit status indicates whether the operation was performed successfully.

| Exit status | Meaning |
|---|---|
| `0` | Operation completed successfully. |
| `1` | Operation failed. |

**Standard Output**

- `capture` must print the captured snapshot to standard output.
- `evaluate` must print `1` for an expected wakeup or `0` for an unexpected wakeup.

No specific format is required for the captured snapshot, as it is treated as an opaque value by `main.sh` and interpreted only by the checker.

### Example: Kindle 7 Power Button Detection

The following example demonstrates a wakeup checker for the Kindle 7 (WP63GW).

On this device, power button press and release events can be detected by monitoring the corresponding IRQ counters in `/proc/interrupts`.

Before suspend, the checker captures both counters as a snapshot. After wakeup, it captures another snapshot and evaluates the two snapshots. If either counter has increased, the wakeup is considered unexpected.

The checker outputs the captured snapshot during each `capture` operation. During `evaluate`, it prints the evaluation result to standard output:

- `1` if neither counter has increased, indicating an expected wakeup.
- `0` if either counter has increased, indicating an unexpected wakeup.

For both commands, the checker returns:

- `0` if the operation completed successfully.
- `1` if the operation failed.

```sh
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