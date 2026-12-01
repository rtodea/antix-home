# Cloud backup and data on this laptop

This laptop is the local copy of the cloud: Google Drive, Google Photos, LinkedIn,
and the older archives on the 4 TB disk. This file records what is here, where it
lives, and what keeps it up to date.

Updated: 2026-11-27.

> This repository has a public remote. Keep tokens, passwords, OAuth client IDs,
> account addresses and private file names out of this file.

## At a glance

| What | Where | Size | Kept current by |
|---|---|---|---|
| Google Drive mirror | `~/gdrive` (ext4) | ~52 GB, ~21k files | cron 03:17, `bin/gdrive-sync` |
| Drive files deleted/changed upstream | `~/gdrive-deleted/<date>/` | grows | same script (`--backup-dir`) |
| Google Photos Takeout (raw zips) | `/media/Arxv/takeout/<export-date>/` | ~264 GB (2026-11-26) | `bin/backup-catchup` at boot |
| Immich (photo server) | `~/immich-app/library`, `~/immich-app/postgres` | 155,859 assets (2026-12-01) | Docker, see below |
| Older photo imports | `/media/Arxv/photos/` | ~17 GB | one-off |
| LinkedIn data export | `/media/Arxv/bkps/linkedin/` | <1 MB | by hand |
| 2021 Google Takeout (Drive/Mail/Keep/...) | `/media/Arxv/bkps/esoh-google/` | 6.4 GB | frozen |
| Windows backup, VMs, old repos, recordings | `/media/Arxv/{_bkps,_migrated,vm,recordings,...}` | ~2.4 TB | frozen |

Disks are described in [storage.md](storage.md).

## Google Drive mirror

- `bin/gdrive-sync` runs `rclone sync gdrive: ~/gdrive`. The `gdrive:` remote uses a
  **read-only** Drive token, so nothing here can change the cloud copy.
- Deleted or changed files are not lost: rclone moves the old copy to
  `~/gdrive-deleted/<date>/`.
- Google Docs/Sheets/Slides are exported as docx/xlsx/pptx (drawings as svg).
- Cron (`crontab -l`): `17 3 * * *`, log at `~/gdrive-sync.log`. A `flock` stops two runs
  from overlapping.
- The filter file `~/.config/rclone/gdrive-filter.txt` (not tracked) excludes:
  - a few files Google flags as malware (403 `cannotDownloadAbusiveFile`). Without
    the exclusion every run ends in an error, and rclone then skips deletions.
  - `/Takeout/**`: the Takeout zips are too big for the ext4 mirror and go to Arxv instead.
- The first full run took 4.5 h over a phone hotspot (2026-11-25).

## Google Photos: Takeout → Arxv → Immich

The Photos API can no longer read an existing library (since March 2025), so a
scheduled **Google Takeout** is the only complete export.

- Schedule: every 2 months for one year, from 2026-11-26. Delivered as 10 GB zips into
  Drive `Takeout/`. After the first export, only new and changed items are included.
  **Renew the schedule in November 2027.**
- `bin/takeout-pull` copies `gdrive:Takeout` to `/media/Arxv/takeout/<export-date>/`.
  rclone checks each file's MD5 against Drive. It is resumable: run it again after an
  interruption and finished zips are skipped.
- First export: 26 zips, 246 GiB. Downloaded 2026-11-27 to 2026-11-29, sizes and MD5 verified. `bin/takeout-watchdog` runs the pull only on the unlimited watch hotspot, reconnects after drops, restarts stalls and starts at boot. `bin/takeout-pull-capped <cap>` is for deliberate runs over a metered link. `bin/takeout-status` shows per-file progress.
- **At boot, `bin/backup-catchup`** (crontab `@reboot`) catches up on what was missed while the laptop was off. Log: `~/backup-catchup.log`. One-line status: `~/.cache/backup-status`.
  - It runs `bin/gdrive-sync` if the last good run is older than 20 h. The 03:17 cron only fires when the laptop is on.
  - If Drive `Takeout/` has zips from a new export, it pulls them with `TAKEOUT_DATE=<date> bin/takeout-watchdog`. That runs only on the watch wifi. The other takeout scripts take the same variable; the default is the newest folder on Arxv.
  - It then imports the export into Immich with `bin/immich-import-takeout`, and marks it with `~/.cache/takeout-<date>.imported`.
  - Trashing the zips in Drive stays manual, because the rclone token is read-only.
- Google's scheduled Takeout can only run every 2 months. A one-off export in between would be a full one (~250 GB), not incremental, so monthly exports are not worth it. For new photos, use the Immich phone app over the tailnet.
- Next steps after a pull (now automatic, see above):
  1. import into Immich with `immich-go` (reads the Takeout JSON sidecars for dates);
  2. check counts in Immich;
  3. delete the zips from Drive to free quota.
- `du` on the NTFS disk lags during a pull, because rclone preallocates `.partial`
  files. Watch `~/takeout-pull.log` or `/sys/class/net/wlan0/statistics/rx_bytes` instead.

## Immich

Self-hosted photo library (Google Photos replacement), in `~/immich-app/`.

- Official `docker-compose.yml` + `hwaccel.ml.yml` + `hwaccel.transcoding.yml`
  (tracked here). `.env` holds the DB password and is **not** tracked.
- Web UI: **https://photos.internal.tadeo.ro** (tailnet only; see below). Since 2026-11-29 port 2283 is
  published on 127.0.0.1 only, so HTTPS through Caddy is the only way in.
- `/media/Arxv/photos` is mounted read-only into the server at `/mnt/arxv-photos`, ready
  to add as an External Library.
- **GPU:** the machine-learning container uses the `-cuda` image. Smart search (CLIP) and
  face recognition run on the Quadro RTX 4000. The server is set up for NVENC video
  transcoding; NVENC (+ hardware decode) is selected since 2026-11-29.
  - Needs `nvidia-container-toolkit` (NVIDIA apt repo) plus
    `nvidia-ctk runtime configure --runtime=docker`.
  - Measured 2026-11-26: ~0.3 s per photo on GPU vs ~0.9 s on the single CPU core.
    Model load took seconds on GPU vs 153 s on CPU.
- Docker is a **runit** service: `/etc/sv/docker/run` (`exec /usr/bin/dockerd`), linked
  into `/etc/runit/runsvdir/default/`. Use `sudo sv status|restart docker`. The
  `cron` service had to be enabled the same way.

- **2026-11-29:** import finished, 155,859 uploaded, 0 errors. The Drive `Takeout/` folder was then moved to the Drive trash (auto-emptied after 30 days). Thumbnails are made on the CPU (libvips, no GPU path in Immich), so with 1 core they take 2+ days (measured ~0.4/s while metadata extraction shares the CPU). immich-go left ~3.6 metadata jobs per asset (542k for 149k assets); emptying the queue and re-running "missing" cut it to one per asset (~10 assets/s). The BIOS all-cores option is not usable: with every core enabled the board does not power on (hardware power fault).

- **2026-11-29 to 12-01: thumbnails offloaded to a second machine.** With 1 core, p73 makes ~25 thumbnails/min, so all of them would have taken days. A Windows laptop on the same wifi ran a microservices-only Immich worker (Docker Desktop, `IMMICH_WORKERS_INCLUDE=microservices`). It read the library over NFS from p73 and used p73 for Postgres, Redis and ML. p73 ran with `immich-app/worker-offload.yml` (API only, DB/Redis/ML published on the wifi IP) and exported the library with `/etc/exports.d/`. The stick's wifi was the limit (~1.1-1.3 MB/s, ~70 thumbnails/min, worker CPU ~20%), so it took ~1.5 days. Things learned:
  - **Thunderbolt/USB4 networking (`thunderbolt_net`) froze p73 twice under NFS load** on kernel 6.1. It is blacklisted (`/etc/modprobe.d/no-thunderbolt-net.conf`). A plain Ethernet link (e1000e) would be the safe fast option. Since then the kernel log is kept across reboots in `/var/log/kmsg/` (runit service `kmsg-persist`).
  - Immich's "missing" thumbnail job only picks up assets whose **metadata is already extracted**. Run metadata first, then thumbnails "missing", then check in Postgres that no asset lacks a `thumbnail` row in `asset_file`.
  - The BullMQ queues live in Redis, which keeps no data on disk. Any Redis or p73 restart drops the queue and the paused flags. After a restart, pause again and re-run "missing".
  - Windows Modern Standby sleeps the whole machine when the screen turns off, even with sleep set to never. The worker needs the display timeout off as well. With an NFS `hard` mount, a dropped wifi makes the worker hang instead of fail, so a watchdog that recreates the container when the queue stops moving helps.
  - After a boot, the containers can start before wlan0 has its IP. Binding to the wifi IP then fails and the server cannot resolve `database`. Fix: `docker compose ... up -d --force-recreate`.
  - Done 2026-12-01: every asset has a thumbnail except 85 mp4s and 1 jpg (those were left for p73). Face detection and smart search then run on the GPU (CUDA ML) at ~375 and ~545 assets/min.

### HTTPS on photos.internal.tadeo.ro (since 2026-11-29)

- DNS: `photos.internal.tadeo.ro` A → this laptop's tailnet IP, **grey cloud** (not
  proxied). From outside the tailnet the name resolves to an unroutable 100.64/10 address.
- Caddy 2.11 (official build with the `caddy-dns/cloudflare` module) in
  `/usr/local/bin/caddy` (`setcap cap_net_bind_service`), runit service `/etc/sv/caddy`,
  runs as robert, logs in `/var/log/caddy/current`. Config: `~/.config/caddy/Caddyfile`
  (tracked). It binds **only** to the tailnet IP (80 redirects, 443 proxies to
  `127.0.0.1:2283`). The run script waits for `tailscale0` to have its address.
- Let's Encrypt cert via **DNS-01** (Cloudflare), so the laptop never has to be reachable
  from the internet. Caddy renews it by itself. Certs live in `~/.local/share/caddy`.
- The Cloudflare token (Zone DNS edit, `tadeo.ro` only) is in
  `~/.config/cloudflare-dns.token` (chmod 600, **not tracked**).
- Immich's external domain (used for share links) is set to this URL.
- This deliberately does **not** go through the tadeo k3s box: traffic stays
  peer-to-peer on the tailnet instead of hairpinning through Hetzner.

## LinkedIn

- Full data export (46 CSVs: connections, messages, posts, comments, reactions, jobs, ads
  data) from 2026-11-26 is at `/media/Arxv/bkps/linkedin/`.
- To refresh: Settings → Data privacy → Download my data. The archive arrives in two
  emails within ~24 h, and the download link is valid for 72 h.

## Network gotchas (they affect long downloads)

- The laptop is usually online through a phone or watch hotspot. Check the hotspot is
  unmetered before pulling hundreds of GB.
- connman: a USB 4G stick in "ethernet" mode beats wifi in routing. Its autoconnect
  is off (`connmanctl config <service> --autoconnect off`).
- After switching networks, restart rclone: its old connections hang at 0 B/s.

## Still to do

- [x] Finish the Takeout pull, import into Immich, then delete the zips from Drive.
- [ ] Enable NVENC in Immich; add `/mnt/arxv-photos` as an External Library.
- [ ] A second copy of Arxv: it is a single QLC disk with no redundancy.
- [ ] An alert if `~/gdrive-sync.log` has had no successful run in 3 days.
- [ ] Gmail (Takeout mbox), Dropbox and OneDrive are not backed up yet.
