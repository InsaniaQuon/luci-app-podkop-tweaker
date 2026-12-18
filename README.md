# Podkop Tweaker

Manage [Podkop](https://github.com/itdoginfo/podkop) in OpenWrt's LuCI interface.

## Features

All three configuration editors let you compare changes and roll back to the last backup.

| LuCI tab | What you can do |
|---|---|
| **Podkop Config** | Edit `/etc/config/podkop`, start or stop Podkop and manage autostart. |
| **Stubby Config** | Configure DNS over TLS, apply a six-resolver template and manage autostart. |
| **Sing-box Config** | Edit and validate the active JSON file. Assign Fragment or FinalMask per outbound. |
| **Diagnostics** | View the DNS chain, run DNS, proxy and end-to-end tests, and download the JSON log. |
| **Subscriptions** | Refresh manually, on a schedule or on WAN events. Pause or resume updates for one connection while its proxy stays active. |
| **Argon Config** | Preview and save theme fonts, sidebar spacing, editor fonts and status colors. |
| **Import/Export** | Export selected settings as Bundle v2 or import a single file. Restore Fragment and FinalMask policies separately. |
| **System Information** | Check versions and update Tweaker, Podkop, podkop-engine and Argon. Switch between slim and full engine builds. |
| **Local Update** | Install a signed archive offline or reinstall the current version. |
| **About** | Find the installed version, project link, credits and licenses. |

## Requirements

**Tested setup:** OpenWrt **25.12.6** (APK 3), Podkop **0.7.24-r1** and
[podkop-engine](https://github.com/podkop-net/podkop-engine) **1.14.9-r33 slim**.
Configuration editing and diagnostics also work with stock sing-box.

| Feature | Minimum versions |
|---|---|
| FinalMask | podkop-engine **1.14.6-r30** with `dialer.finalmask` |
| [Argon](https://github.com/jerrykuku/luci-theme-argon) theme updates | Argon **3.0.0** on OpenWrt **25.12.4** with APK **3.x** |

**Required on the router:**

- LuCI, uhttpd, rpcd with `rpcd-mod-ucode` and ucode modules `fs`, `uci`, `ubus`, `uloop`, `digest`.
- `curl`, CA certificates, `usign`, `sha256sum`, `gzip`, `coreutils-timeout` and `bind-dig`.

## Installation

### New installation via Terminal or SSH

Configure Podkop first. Podkop and sing-box must use the same JSON file.
The installer checks for the original generator and init script from Podkop **0.7.24-r1**.
Run as root in **Services → Terminal** or over SSH:

```sh
(umask 077; trap '' HUP; d=$(mktemp -d /tmp/pt-launch.XXXXXX) || exit 1; trap 'rm -f "$d/upgrade.uc"; rmdir "$d"' EXIT; curl --disable -fsSL --proto '=https' --proto-redir '=https' --max-time 30 --max-filesize 32768 -o "$d/upgrade.uc" https://raw.githubusercontent.com/InsaniaQuon/luci-app-podkop-tweaker/v5.3.1/tools/upgrade.uc && echo "1996a55ecd54b8a1c3899bba256876d09c6f1ab499be726a538d1229a93e2b37  $d/upgrade.uc" | sha256sum -c - && ucode "$d/upgrade.uc")
```

Look for `"verified": true`, then open **Services → Podkop Tweaker**.
Running the command again only verifies the existing installation.

### Update in LuCI

- **Online:** System Information → Check for updates → Update from Git.
- **Offline:** Download the signed `luci-app-podkop-tweaker-vX.Y.Z.tar.gz` from [Releases](https://github.com/InsaniaQuon/luci-app-podkop-tweaker/releases/latest) and upload it in **Local Update**.

## Optional settings

**Argon Config** is visible by default. Set `show_argon_tab` to `0` in
`/etc/config/podkop-tweaker` to hide it. Theme updates remain available in **System Information**.

Use `cron` for scheduled subscription updates, `stubby` for DNS over TLS
and `ttyd` for interactive Podkop updates.

## Disclaimer

Podkop Tweaker is an independent project with no affiliation to Podkop.
Keep backups private. They may contain credentials and subscription URLs.

## License

[Apache-2.0](LICENSE)

Bundled fonts: [Medeo Sans & Mono](https://github.com/DNFDEVS/medeo-font) by
DNF Studio · [SIL Open Font License 1.1](https://openfontlicense.org/).
