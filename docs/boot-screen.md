# Boot to a Black Screen (slimski login theme)

## Symptom
At boot the antiX background image appeared for a few seconds, then the
screen switched to black.

## Cause
slimski (the display manager) is set to log in automatically
(`autologin_enabled true` in `/etc/slimski.local.conf`), but it still paints
its theme's `background.jpg` on the root window first. Then desktop-session
starts and runs `desktop-session-wallpaper`. Because
`~/.desktop-session/wallpaper.conf` has `TYPE=color` and `COLOR=000000`, that
script runs `xsetroot -solid "#000000"`. The image was never the desktop
wallpaper. It was slimski's login background, shown just before autologin.

## Fix (lives outside this repo)
A copy of the stock `antiX` slimski theme with a solid black background,
selected in `/etc/slimski.local.conf`. It is a copy, not an edit of the
packaged theme, so a slimski upgrade does not undo it.

To recreate it on a fresh install:
```bash
sudo cp -a /usr/share/slimski/themes/antiX /usr/share/slimski/themes/antiXblack
python3 -I -c 'from PIL import Image; Image.new("RGB",(3840,2160),(0,0,0)).save("/tmp/black.jpg",quality=95)'
sudo install -m 644 /tmp/black.jpg /usr/share/slimski/themes/antiXblack/background.jpg
sudo sed -i 's/^current_theme .*/current_theme     antiXblack/' /etc/slimski.local.conf
```
3840x2160 matches the panel's native resolution (see `known-issues.md`).

### Gotcha: no hyphens in the theme name
slimski rejects theme names containing `-` ("THEMENAME contains one or more
illegal characters"), hence `antiXblack` rather than `antiX-black`. To check a
theme name, run `slimski -p <name>`.

## Undo
Put `current_theme     antiX` back in `/etc/slimski.local.conf`. The
original file was saved as `/etc/slimski.local.conf.bak` when this was set
up on the P73.
