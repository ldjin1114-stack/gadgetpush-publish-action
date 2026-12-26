# Publish ESP32 firmware over Wi-Fi

[![Test](https://github.com/ldjin1114-stack/gadgetpush-publish-action/actions/workflows/test.yml/badge.svg)](https://github.com/ldjin1114-stack/gadgetpush-publish-action/actions/workflows/test.yml)

A GitHub Action that hands the `.bin` your workflow just built to your ESP32 and ESP8266 boards. Every board fetches it by itself at its next check, also behind a router you cannot touch. No cable, no port forwarding, no server to run.

It publishes to [GadgetPush](https://gadgetpush.app/?utm_source=github&utm_medium=readme&utm_campaign=publish-action), which is free for 5 boards, no credit card.

```yaml
- uses: ldjin1114-stack/gadgetpush-publish-action@v1
  with:
    token: ${{ secrets.GADGETPUSH_TOKEN }}
    project: "12"
    version: ${{ github.ref_name }}
    file: .pio/build/esp32dev/firmware.bin
```

## Before the first run

1. Your boards already check GadgetPush for updates. If not, start with the [quickstart](https://gadgetpush.app/docs): a few lines in your sketch and one last flash over USB.
2. Make an API token on your [account page](https://gadgetpush.app/app/account). In the repository add it under **Settings > Secrets and variables > Actions** with the name `GADGETPUSH_TOKEN`.
3. Take the number of the project from the address of its page: `gadgetpush.app/app/p/12` is project `12`. Write it into the workflow, or keep it in a repository variable named `GADGETPUSH_PROJECT` as in the workflow below.

## A whole workflow: push a tag, update the boards

This one is for PlatformIO. It runs when you push a tag like `v1.2.0`, builds with that text as the version, and gives the new firmware to 10% of the boards first.

```yaml
name: Release firmware
on:
  push:
    tags: ["v*"]

permissions:
  contents: read

jobs:
  release:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
      - uses: actions/setup-python@v7
        with:
          python-version: "3.12"
      - run: pip install platformio
      - run: pio run -e esp32dev
        env:
          PLATFORMIO_BUILD_FLAGS: '-D FW_VERSION=\"${{ github.ref_name }}\"'
      - uses: ldjin1114-stack/gadgetpush-publish-action@v1
        with:
          token: ${{ secrets.GADGETPUSH_TOKEN }}
          project: ${{ vars.GADGETPUSH_PROJECT }}
          version: ${{ github.ref_name }}
          file: .pio/build/esp32dev/firmware.bin
          rollout: "10"
```

With the Arduino CLI, build with `--output-dir build` and publish `build/YourSketch.ino.bin`. Not the file that ends in `.merged.bin`: that one is for USB.

If your code keeps the update address in a file outside git, the build on GitHub misses that file. [Give the build the update address](https://gadgetpush.app/docs/ci#once-per-repository-give-the-build-the-update-url) shows how to write it from a secret.

## Inputs

| Input | Default | What it is |
| --- | --- | --- |
| `token` | required | API token of your account, from a repository secret. |
| `project` | required | Number of the project. |
| `version` | required | The version text the firmware reports. Compile exactly the same text into the file. |
| `file` | required | The firmware file. A pattern like `build/*.ino.bin` works when it matches one file. |
| `channel` | `stable` | `stable` reaches every board on the stable channel, `beta` only the boards you moved to beta. |
| `rollout` | `100` | Percent of the boards that get this version, 1 to 100. Raise it later on the project page. |
| `notes` | empty | A short note next to the release. |

Outputs: `release-id` and `sha256`.

## What it checks for you

- **The version is really in the file.** A board that reports another version than the release would download it again and again. The run shows a warning when the text is missing.
- **It is the right kind of file.** The server refuses bootloader and merged images, and a file for another chip than the releases before it.
- **The version is new.** A version that exists on the channel is refused, so a second run of the same tag cannot replace a release.
- **The token stays out of the log** and out of the list of processes.

It runs on Linux, macOS and Windows runners and needs nothing but `bash` and `curl`.

## When an update goes wrong

A board that fetched a release three times and still runs the old version is not sent it again. A release that fails on two boards stops by itself. With [rollback](https://gadgetpush.app/guides/esp32-ota-rollback-arduino) in your sketch the board also goes back to the firmware before.

## Help

[Publishing from CI](https://gadgetpush.app/docs/ci) · [When a board does not update](https://gadgetpush.app/docs/troubleshooting) · support@gadgetpush.app

MIT license. Made by the people who run GadgetPush.
