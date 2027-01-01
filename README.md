# Larks

A phone and desktop shell for Linux: a Wayland compositor written in Rust, with
an interface written in Flutter.

On a phone it aims to look and work like Android. Plug in a monitor and it adds
a desktop with a taskbar, a launcher and windows, while the phone stays usable.

> [!NOTE]
> This README is a placeholder. Larks is early work by one person and is
> developed and tested on a single device, the RedMagic 11 Pro. Expect rough
> edges, and expect things to change.

## What's in it

- **Phone:** home screen with widgets, app drawer, notifications and quick
  settings, lock screen, gesture navigation, and an on-screen keyboard.
- **Desktop:** movable and resizable windows, a taskbar with several layouts,
  and the phone as touchpad and keyboard.
- **Games:** a side menu with performance profiles, a stats overlay and an
  on-screen controller that is set up per game.
- **Apps:** Wayland apps, X11 apps through Xwayland, and Android apps through
  [LarksDroid](https://github.com/Reixo0/larks-droid).

## Install

Packages for the RedMagic 11 Pro come from
[nx809j-mainline](https://github.com/Reixo0/nx809j-mainline), which has the
kernel, the install guide and the list of what works.

Other devices are untested. To try anyway, [build Larks from source](docs/BUILDING.md).

## Related repositories

| Repository | Contents |
|---|---|
| [nx809j-mainline](https://github.com/Reixo0/nx809j-mainline) | Linux for the RedMagic 11 Pro: kernel, device files, packages |
| [larks-apps](https://github.com/Reixo0/larks-apps) | Settings, Files, Gallery, Camera, Calls, Messages and more |
| [larks-droid](https://github.com/Reixo0/larks-droid) | Runs Android apps as Linux windows |
| [larks-phone](https://github.com/Reixo0/larks-phone) | Modem, call audio and other phone services |

## Documentation

[All guides](docs/README.md) · [Architecture](docs/architecture.md) ·
[Building](docs/BUILDING.md) · [Control and recovery](docs/LARKSCTL.md)

Some guides date from before the fork and still describe Denial.

## Credits

Larks started as a fork of [Denial](https://github.com/denialwm/denial) by
Doctor Logix, and much of its foundation is their work. Larks is now developed
separately: please report problems with Larks to
[nx809j-mainline](https://github.com/Reixo0/nx809j-mainline/issues),
not to Denial.

## License

[GPL-3.0-or-later](LICENSE), the same as Denial. Bundled third-party components
and media keep their own licenses and attribution notices.
