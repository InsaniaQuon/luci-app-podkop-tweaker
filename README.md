# Podkop Tweaker

LuCI web interface for the Podkop proxy client on OpenWrt. Tweaker 5 uses
LuCI JavaScript views and ucode.

## Features

- **Podkop Config** — editor for `/etc/config/podkop` with diff preview and one-click rollback
- **Stubby Config** — DNS-over-TLS editor, recommended six-upstream template, init script fix, service controls and autostart
- **Sing-box Config** — edit, validate and roll back `config.json`. Choose Fragment or FinalMask for individual outbounds; the wrapper applies saved rules before sing-box starts.
- **Diagnostics** — DNS chain, local DNS/proxy/end-to-end tests, manual browser DNS observation, Podkop Diagnostics shortcut and JSON run log
- **Subscriptions** — vless/vmess/ss/trojan subscriptions per proxy slot, manual/cron/WAN updates, scheduler status and journal
- **Import/Export** — selected-item JSON bundle backups and raw config imports, review before applying and automatic backups
- **System Information** — component versions, update checks, interactive Podkop update via ttyd and podkop-engine update/rollback/slim-full switch
- **Local Update / Git Update** — install a local 5.x archive or check the signed 5.x release channel, reinstall the current version locally and clear LuCI caches
- **Argon Config** (optional) — global theme typography and app appearance profiles, monospace settings and status colors with live preview
- **Copy text** — clipboard controls for editors, logs, diagrams, diff previews and complete error details

## Requirements

Everything is developed and verified against one tested stack:

| Component | Tested | Role |
|---|---|---|
| OpenWrt | **25.12.6** (apk) | LuCI, uhttpd, rpcd with `rpcd-mod-ucode`, ucode with `fs`, `uci`, `ubus`, `uloop` and `digest` |
| Podkop | **0.7.24** | Generates the sing-box configuration. The outbound wrapper supports the generator shipped with `0.7.24-r1` and refuses to modify an unrecognized build. |
| podkop-engine | **1.14.7-r31** (slim) | FinalMask requires `dialer.finalmask`. Stock `sing-box` supports config editing and diagnostics. |

Have Podkop configured first. Podkop and sing-box must point to the same
generated JSON file. The installer checks LuCI on `http://127.0.0.1`, and
checks DNS and the local mixed proxy when sing-box is running. It needs
`curl`, CA certificates, `usign`, `sha256sum`, `gzip`, `timeout` and `dig`.
Keep the 4.x Lua packages available for migration and recovery.

Optional: `stubby` (Stubby editor, DoT diagnostics and the DNS chain view), `ttyd`
(interactive Podkop update terminal), `cron` (scheduled subscription updates).

Only the stack above has been tested. Engine builds older than **1.14.7-r31** are unsupported.

## Installation

**From 4.16.x:** go to **Podkop Tweaker → System Information → Check for
updates → Update from Git**. After LuCI restarts on **4.17.0**, choose
**Upgrade to 5**. If the session expires, sign in again in another tab and
use **Retry verification**. The first supported version is 4.16.0.
Do not upload a 5.x archive to the 4.x Local Update page.

**New installation or migration via Services → Terminal / SSH:** run this
single command as root. It checks the launcher and the signed release index,
installs and verifies the bridge when needed, and starts subscription sync.

```sh
(umask 077; trap '' HUP; d=$(mktemp -d /tmp/pt-launch.XXXXXX) || exit 1; trap 'rm -f "$d/upgrade.uc"; rmdir "$d"' EXIT; curl --disable -fsSL --proto '=https' --proto-redir '=https' --max-time 30 --max-filesize 32768 -o "$d/upgrade.uc" https://raw.githubusercontent.com/InsaniaQuon/luci-app-podkop-tweaker/v4.17.0/tools/upgrade.uc && echo "3ea2ac1d463018c2a1a61eddcd178855535aa7b288cf5801fa25d53f8ccd1ea9  $d/upgrade.uc" | sha256sum -c - && ucode "$d/upgrade.uc")
```

Wait for `"verified": true`. The installer saves recovery files on the
router before switching. Repeating the command on 5.x checks the installation.
For subsequent updates use **System Information → Check for updates → Update from Git**
or **Local Update**. For offline updates, select a single signed `.tar.gz`.
Starting with 5.1.0, Local Update checks the embedded signature on upload
and again before installation. On 5.0.0, use Git Update for signature verification.
GitHub's **Latest** release stays on the 4.17.0 bridge during migration.

## Argon Config (optional)

The tab is **hidden by default**. It provides typography and sidebar settings for
the [Argon theme](https://github.com/jerrykuku/luci-theme-argon) with live preview.

Enable the tab via SSH:

```sh
uci set podkop-tweaker.settings.show_argon_tab='1'
uci commit podkop-tweaker
```

Disable it back:

```sh
uci set podkop-tweaker.settings.show_argon_tab='0'
uci commit podkop-tweaker
```

Choose **Medeo Sans** or another family and use **Save & Apply** to change
Argon administration pages. **Theme default** follows the theme's font.
Preferences are stored in `/etc/config/argon`. If an external theme update
replaces the styles, use **Reinject CSS**.

Under **Tweaker Appearance → Medeo Mono**, adjust the size, weight and line
height for editors, logs and diffs. **Save Appearance** stores these settings,
the Soft (default) / High contrast profile and light/dark status colors in
`/etc/config/podkop-tweaker`. Refresh the page to discard the preview.

## Disclaimer

Podkop Tweaker is an independent third-party tool and is not affiliated with, endorsed by, or officially connected to the Podkop project or its maintainers.

"Podkop" is a trademark of the Podkop project. All references to Podkop in this application are for descriptive purposes only — to indicate compatibility and the intended use of this tool.

## License

[Apache-2.0](LICENSE)

Bundled fonts: [Medeo Sans & Mono](https://github.com/DNFDEVS/medeo-font) by
DNF Studio · [SIL Open Font License 1.1](https://openfontlicense.org/).
