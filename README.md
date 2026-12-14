# Podkop Tweaker

Podkop Tweaker is a LuCI interface for managing the Podkop proxy client on
OpenWrt. Tweaker 5.x uses LuCI JavaScript views and ucode.

## Features

- **Podkop Config** — editor for `/etc/config/podkop` with diff preview and one-click rollback
- **Stubby Config** — DNS-over-TLS editor, recommended six-upstream template, init script fix, service controls and autostart
- **Sing-box Config** — edit, validate and roll back `config.json`. Choose Fragment or FinalMask for individual outbounds; the wrapper applies saved rules before sing-box starts.
- **Diagnostics** — DNS chain, local DNS/proxy/end-to-end tests, manual browser DNS observation, Podkop Diagnostics shortcut and JSON run log
- **Subscriptions** — vless/vmess/ss/trojan subscriptions per proxy slot, manual/cron/WAN updates, scheduler status and journal
- **Import/Export** — back up selected items as a JSON bundle or download automatic backups. Before importing a bundle or a single file, review the affected items and service restarts.
- **System Information** — check component versions, update Podkop via ttyd, update Argon and installed translations, or update, roll back and switch between slim and full builds of podkop-engine
- **Updates** — install signed 5.x releases from GitHub or a local archive, reinstall the same version locally and clear LuCI caches
- **Argon Config** (optional) — global theme typography and app appearance profiles, monospace settings and status colors with live preview
- **Copy text** — clipboard controls for editors, logs, diagrams, diff previews and complete error details

## Requirements

The following configuration is tested and supported:

| Component | Tested | Role |
|---|---|---|
| OpenWrt | **25.12.6** (APK 3) | Runs LuCI, uhttpd and rpcd. |
| Podkop | **0.7.24-r1** | Generates the sing-box configuration. Outbound Wrapper refuses to modify an unrecognized generator. |
| podkop-engine | **1.14.9-r32 slim** | Runs the generated configuration and provides engine-specific features such as FinalMask. |

**FinalMask** has a separate feature check: it requires podkop-engine
**1.14.6-r30 or newer** with `dialer.finalmask` in its feature list.
With stock `sing-box`, configuration editing and diagnostics remain available.

- **Tweaker 5.x** uses LuCI JavaScript, `rpcd-mod-ucode` and ucode with
  `fs`, `uci`, `ubus`, `uloop` and `digest`. The installer needs `curl`,
  CA certificates, `usign`, `sha256sum`, `gzip`, `timeout` and `dig`.
- **Classic 4.x** uses LuCI's Lua runtime (`luci-lua-runtime`) and `jq`.
  Keep the Lua packages installed for migration and recovery.

Optional: `stubby` (Stubby editor, DoT diagnostics and the DNS chain view), `ttyd`
(interactive Podkop update terminal), `cron` (scheduled subscription updates).

## Installation

Configure Podkop first. Podkop and sing-box must point to the same generated
JSON file. The installer checks LuCI at `http://127.0.0.1` and, if sing-box is
running, verifies local DNS and the mixed proxy.

### Update in LuCI

Open **Services → Podkop Tweaker → System Information**.

| Installed version | Action |
|---|---|
| 5.x | Select **Check for updates → Update from Git** to install a newer signed 5.x release. You can skip intermediate versions. |
| 4.17.0 | Select **Upgrade to 5**. |
| 4.16.0 | Select **Check for updates → Update from Git** to install 4.17.0. After LuCI restarts, return to **System Information** and select **Upgrade to 5**. |

Migration starts at **4.16.0**. Never upload a 5.x archive to **Local Update** on 4.x.
If LuCI asks you to sign in again, do so in another tab, then select
**Retry verification** in the original tab.

### New installation or migration via Terminal or SSH

With Podkop configured, run this command as root in **Services → Terminal**
or over SSH. It checks the launcher's SHA-256. The launcher verifies the
signed release index and installs the 4.17.0 bridge only when needed.

```sh
(umask 077; trap '' HUP; d=$(mktemp -d /tmp/pt-launch.XXXXXX) || exit 1; trap 'rm -f "$d/upgrade.uc"; rmdir "$d"' EXIT; curl --disable -fsSL --proto '=https' --proto-redir '=https' --max-time 30 --max-filesize 32768 -o "$d/upgrade.uc" https://raw.githubusercontent.com/InsaniaQuon/luci-app-podkop-tweaker/v4.17.0/tools/upgrade.uc && echo "3ea2ac1d463018c2a1a61eddcd178855535aa7b288cf5801fa25d53f8ccd1ea9  $d/upgrade.uc" | sha256sum -c - && ucode "$d/upgrade.uc")
```

Check the result: `verified` should be `true` and `installed` should show the
5.x version. The installer saves recovery files on the router and starts
subscription sync. If the connection drops, check the installed version after
LuCI returns. On 5.x the command only verifies the installation; use
**Update from Git** for updates.

### Offline update on 5.x

**5.1.0 and later** verify the archive signature offline. On **5.0.0**, use
**Update from Git** for signature verification.

GitHub marks the **4.17.0** bridge as **Latest** for classic clients. Open
[Releases](https://github.com/InsaniaQuon/luci-app-podkop-tweaker/releases)
and choose the desired **5.x** release. Download the single application asset
`luci-app-podkop-tweaker-vX.Y.Z.tar.gz` under **Assets**, not a source archive.

Open **Local Update** and select the signed archive.
The router verifies its embedded signature on upload and again before installation.
Choose **Update** for a newer version or **Reinstall** for the same version.

## Argon Config (optional)

The tab is **hidden by default**. It provides typography and sidebar settings for
the [Argon theme](https://github.com/jerrykuku/luci-theme-argon) with live preview.
**System Information → Update Theme** works even when the tab is hidden.
It requires Argon **3.0.0 or later** on OpenWrt 25.12.4+ with APK 3 and
updates only the theme and installed translations. If an update is interrupted,
check the saved stage and use **Resume Theme Update**.

Enable the tab via SSH:

```sh
uci set podkop-tweaker.settings.show_argon_tab='1'
uci commit podkop-tweaker
```

To hide the tab again:

```sh
uci set podkop-tweaker.settings.show_argon_tab='0'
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
