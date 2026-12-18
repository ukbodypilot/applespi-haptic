# applespi-haptic: the Force Touch click on Intel MacBooks, on Linux

On Linux, the Force Touch trackpad of the 12-inch MacBook registers a press but
gives no click: the trackpad never moves, and nothing tells its little motor to
tap back. This is the kernel's own `applespi` driver with one addition: when you
press, it plays a click on the trackpad's actuator, and when you let go, a
lighter tick, the way macOS does.

**Tested on:** MacBook8,1 (12-inch, Early 2015), Ubuntu 26.04 (Xubuntu), kernel
7.0.0-48. Other Intel Macs with an SPI trackpad (MacBook9,1 and 10,1, MacBook Pro
2016 and 2017) may have the same actuator but are untested. The driver asks
before it plays anything (see below), so on a Mac without it, the click simply
stays off and the keyboard and trackpad work as before.

**On Windows (Boot Camp)?** The same click, with an installer, is in
[applespi-haptic-windows](https://github.com/ukbodypilot/applespi-haptic-windows).

## Install

You need DKMS and the headers for your running kernel:

```bash
sudo apt install dkms linux-headers-$(uname -r)
git clone https://github.com/ukbodypilot/applespi-haptic
cd applespi-haptic
sudo ./install.sh
```

The installer builds the driver, replaces the kernel's `applespi` with it (DKMS
rebuilds it on every kernel upgrade), rebuilds the initramfs (some distributions,
Ubuntu 26.04 among them, load `applespi` from there at boot), reloads it, and
checks that the actuator was found. The keyboard and trackpad pause for about a second while it reloads.
Then press the trackpad.

To go back to the kernel's own driver: `sudo ./install.sh -r`.

## Settings

| Parameter | Default | Meaning |
|---|---|---|
| `haptic` | `1` | Click on press (`0` turns it off) |
| `haptic_strength` | `150` | 0 to 255 |
| `haptic_softness` | `32` | 0 to 255, higher is softer |
| `haptic_release` | `1` | Lighter tick on release (`0` turns it off) |

Try them live, no reload needed:

```bash
echo 200 | sudo tee /sys/module/applespi/parameters/haptic_strength
```

To keep a setting, put it in `/etc/modprobe.d/applespi-haptic.conf`, for example:

```
options applespi haptic_strength=200 haptic_softness=32
```

The defaults were picked by ear and by finger on one MacBook8,1. If yours feels
different, tell us what you settled on.

## Known problem on the MacBook8,1: keyboard and trackpad dead after a reboot

This is not caused by the haptic click, and it happens with the kernel's own
driver too: after a warm reboot, the keyboard and trackpad often stay dead, and
`dmesg` fills with `applespi ... SPI transfer timed out` / `Error reading from
device: -110`. The SPI controller is racing its DMA engine (see the July 2026
"Input: applespi - force PIO mode" threads on the kernel lists; the fix is not
merged yet). Without the DMA driver, the controller falls back to PIO, which is
reliable at the trackpad's data rate:

```bash
sudo cp mb81-spi-pio.conf /etc/modprobe.d/
sudo update-initramfs -u
```

`dmesg` then shows `pxa2xx_spi_pci ...: no DMA channels available, using PIO`.
The serial port that Bluetooth uses shares that DMA engine and falls back to PIO
the same way.

## Known problem on the MacBook8,1: no keyboard or trackpad after sleep

On our MacBook8,1, after a suspend and resume the keyboard and trackpad stay
dead (`SPI transfer timed out` again), and reloading the drivers does not bring
them back; only a reboot does. This is below `applespi`: the July 2026 kernel
list threads above report that the LPSS SPI controller loses its state across
S3. Until that is fixed in the kernel, the reliable answer is to turn sleep off:

```bash
sudo systemctl mask sleep.target suspend.target hibernate.target hybrid-sleep.target suspend-then-hibernate.target
```

(The driver does put the actuator back into host-controlled mode on resume, but
because of this we have not been able to test that path.)

## How it works

The SPI link to the keyboard and trackpad carries HID reports wrapped in Apple's
own packet format: the keyboard is device 1 and the trackpad device 2. The
Force Touch actuator turns out to be **device 3** on the same link. Asked to
describe itself (info request `0x1020` for interface 3), the MacBook8,1 answers
with a HID descriptor: vendor page `0xff00`, usage `0x0d`, an input report
`0x3f`, and an output report **`0x53`**. That is the same actuator, with the
same play report, as on Apple Silicon trackpads, where the Asahi Linux project
worked out the waveform commands.

So the driver:

1. at startup, asks interface 3 to describe itself, and turns the click on only
   if the answer is that actuator;
2. switches the actuator to host-controlled mode (feature report `0x21` = 1).
   After a reboot it refuses play reports (status `0x02` in its reply) until it
   is in that mode. The mode is set again on resume, and if a click is still
   refused, the driver re-sends it and replays the click;
3. watches the trackpad's own "clicked" bit, which it already reports, and on
   each change queues an output report `0x53` to device 3, through the same
   command queue the driver uses for the caps-lock light and the keyboard
   backlight.

The click waveform is the one Asahi captured on an M2 MacBook Pro. It feels right
on the 2015 MacBook too.

`haptic.patch` is the whole change against the `applespi.c` of Linux 7.0 (also
in `upstream/`), about 200 lines.

## Credits

- **Ronald Tschalär**, and before him Federico Lorenzi (cb22) and roadrunner2,
  for `applespi` itself and for working out the SPI protocol.
- **hex-64**, for reverse engineering the actuator's commands and click
  waveforms on Apple Silicon:
  [AsahiLinux/linux#573](https://github.com/AsahiLinux/linux/pull/573).
- **Chromatischer**, whose Apple SPI HID haptics branch showed how the actuator
  sits on the SPI link as interface 3:
  [Chromatischer/linux#1](https://github.com/Chromatischer/linux/pull/1).

Found and written by Robin (WA6NKR) with Claude.

## Licence

GPL-2.0, like the kernel driver it extends. See `LICENSE`.
