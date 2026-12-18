# Podkop Tweaker

Podkop Tweaker is a LuCI interface for managing the Podkop proxy client on
OpenWrt. Tweaker 5.x uses LuCI JavaScript views and ucode.

## Features

- **Podkop Config** — editor for `/etc/config/podkop` with diff preview and one-click rollback
- **Stubby Config** — DNS-over-TLS editor, recommended six-upstream template, init script fix, service controls and autostart
- **Sing-box Config** — edit, validate and roll back `config.json`. Choose Fragment or FinalMask for individual outbounds; the wrapper applies saved rules before sing-box starts.
- **Diagnostics** — color-coded DNS chain, local DNS/proxy/end-to-end tests, manual browser DNS observation, Podkop Diagnostics shortcut and JSON run log
- **Subscriptions** — vless/vmess/ss/trojan subscriptions per proxy slot, manual/cron/WAN updates, per-connection Pause and Resume, scheduler status and journal
- **Import/Export** — create a selective JSON backup, restore a bundle or a single configuration file, and download automatic backups
- **System Information** — check component versions, update Podkop via ttyd, update Argon and installed translations, or update, roll back and switch between slim and full builds of podkop-engine
- **Updates** — install signed 5.x releases from GitHub or a local archive, reinstall the same version locally and clear LuCI caches
- **Argon Config** (optional) — global theme typography and app appearance profiles, monospace settings and status colors with live preview
- **Copy text** — clipboard controls for editors, logs, diagrams, diff previews and complete error details

### Pausing a subscription

Click **Pause** on a connection to keep its current proxy and stop updates
until you click **Resume**. Update All, cron and WAN skip paused connections
without logging failures for them. Other connections can still use the same
feed. Resume enables Update and Change again without fetching the feed.
The pause survives a reboot and is included in the Subscriptions bundle item.

### Bundle backups

**Import/Export → Export Bundle** includes Tweaker settings, Argon typography
when available, Stubby, Podkop, subscriptions and the saved **Outbound Wrapper**
policy by default. The sing-box service settings and active JSON are opt-in.
After export, check the file size, included items and reasons for any omissions.
Keep backups private: they can contain credentials and subscription URLs.

Restore **Fragment** or **FinalMask** independently of Tweaker settings and
sing-box JSON. Temporary JSON edits are not saved policies. Review unresolved
assignments and confirm any change from one mode to the other. If the Wrapper
needs repair, use **Repair** and then **Apply** in **Sing-box Config**.

Import requires **Bundle v2**, exported by Tweaker **5.2.0 or later**.

Before writing, Tweaker checks the selection against the configurations that
will remain on the router. Restore does not download subscriptions or
require working internet, DNS or proxies.
Review the individual results and service restarts. Restarting Podkop regenerates
sing-box JSON and may immediately replace an imported copy.

## Requirements

The following configuration is tested and supported:

| Component | Tested | Role |
|---|---|---|
| OpenWrt | **25.12.6** (APK 3) | Runs LuCI, uhttpd and rpcd. |
| Podkop | **0.7.24-r1** | Generates the sing-box configuration. Outbound Wrapper refuses to modify an unrecognized generator. |
| podkop-engine | **1.14.9-r33 slim** | Runs the generated configuration and provides engine-specific features such as FinalMask. |

**FinalMask** has a separate feature check: it requires podkop-engine
**1.14.6-r30 or newer** with `dialer.finalmask` in its feature list.
With stock `sing-box`, configuration editing and diagnostics remain available.

- **Tweaker 5.x** uses LuCI JavaScript, `rpcd-mod-ucode` and ucode with
  `fs`, `uci`, `ubus`, `uloop` and `digest`. The installer needs `curl`,
  CA certificates, `usign`, `sha256sum`, `gzip`, `timeout` and `dig`.

Optional: `stubby` (Stubby editor, DoT diagnostics and the DNS chain view), `ttyd`
(interactive Podkop update terminal), `cron` (scheduled subscription updates).

## Installation

Configure Podkop first. Podkop and sing-box must point to the same generated
JSON file. The installer checks LuCI at `http://127.0.0.1` and, if sing-box is
running, verifies local DNS and the mixed proxy.

### Update in LuCI

Existing installations can update directly from **Tweaker 5.2.0 or later**.
Open **Services → Podkop Tweaker → System Information** and select
**Check for updates → Update from Git**. Tweaker verifies the signed release
index and checks the downloaded archive before installation.
If LuCI asks you to sign in again, do so in another tab, then select
**Retry verification** in the original tab.

### New installation via Terminal or SSH

With Podkop configured, run this command as root in **Services → Terminal**
or over SSH. It checks the launcher's SHA-256. The launcher verifies the
signed release index and the downloaded application before installation.

```sh
(umask 077; trap '' HUP; d=$(mktemp -d /tmp/pt-launch.XXXXXX) || exit 1; trap 'rm -f "$d/upgrade.uc"; rmdir "$d"' EXIT; curl --disable -fsSL --proto '=https' --proto-redir '=https' --max-time 30 --max-filesize 32768 -o "$d/upgrade.uc" https://raw.githubusercontent.com/InsaniaQuon/luci-app-podkop-tweaker/v5.3.0/tools/upgrade.uc && echo "1996a55ecd54b8a1c3899bba256876d09c6f1ab499be726a538d1229a93e2b37  $d/upgrade.uc" | sha256sum -c - && ucode "$d/upgrade.uc")
```

Check the result: `verified` should be `true` and `installed` should show the
5.x version. The installer saves recovery files on the router and starts
subscription sync. If the connection drops, check the installed version after
LuCI returns. On 5.x the command only verifies the installation; use
**Update from Git** for updates.

For custom firmware, run the signed installer after Podkop is configured.
Check first-boot scripts and package dependencies before building an image.
Test a clean boot and a factory reset on a spare device.

### Offline update

Open [Releases](https://github.com/InsaniaQuon/luci-app-podkop-tweaker/releases)
and choose the desired release. Download the single application asset
`luci-app-podkop-tweaker-vX.Y.Z.tar.gz` under **Assets**, not a source archive.

Open **Local Update** and select the signed archive.
The router verifies its embedded signature on upload and again before installation.
Choose **Update** for a newer version or **Reinstall** for the same version.

## Argon Config (optional)

The tab is **visible by default** on new installations and
when `show_argon_tab` is unset. Updates preserve an explicit `0` or `1`.
The tab provides typography and sidebar settings for the
[Argon theme](https://github.com/jerrykuku/luci-theme-argon) with live preview.
Hiding it also hides Argon typography in **Import/Export**.
**System Information → Update Theme** works even when the tab is hidden.
It requires Argon **3.0.0 or later** on OpenWrt 25.12.4+ with APK 3 and
updates only the theme and installed translations. If an update is interrupted,
check the saved stage and use **Resume Theme Update**.

Hide the tab via SSH:

```sh
uci set podkop-tweaker.settings.show_argon_tab='0'
uci commit podkop-tweaker
```

To show the tab again:

```sh
uci set podkop-tweaker.settings.show_argon_tab='1'
uci commit podkop-tweaker
```

Without saved typography, Tweaker uses **Medeo Sans** at **18 px** locally.
To change the font across Argon administration pages, choose a family and
select **Save & Apply**. **Theme default** follows the theme's font.
Preferences are stored in `/etc/config/argon`. If an external theme update
replaces the styles, use **Reinject CSS**.

Under **Tweaker Appearance → Medeo Mono**, adjust the size (default **15 px**),
weight and line height for editors, logs and diffs. **Save Appearance** stores
these settings, the Soft (default) / High contrast profile and light/dark status
colors in `/etc/config/podkop-tweaker`. Refresh the page to discard the preview.

## Disclaimer

Podkop Tweaker is an independent third-party tool and is not affiliated with, endorsed by, or officially connected to the Podkop project or its maintainers.

"Podkop" is a trademark of the Podkop project. All references to Podkop in this application are for descriptive purposes only — to indicate compatibility and the intended use of this tool.

## License

[Apache-2.0](LICENSE)

Bundled fonts: [Medeo Sans & Mono](https://github.com/DNFDEVS/medeo-font) by
DNF Studio · [SIL Open Font License 1.1](https://openfontlicense.org/).
