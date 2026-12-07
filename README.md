# Podkop Tweaker

LuCI web interface for managing Podkop proxy client on OpenWrt routers.

## Features

- **Podkop Config** — editor for `/etc/config/podkop` with diff preview and one-click rollback
- **Stubby Config** — DNS-over-TLS editor, recommended six-upstream template, init script fix, service controls and autostart
- **Sing-box Config** — edit, validate and roll back `config.json`. Choose Fragment or FinalMask for individual outbounds; the wrapper applies saved rules before sing-box starts.
- **Diagnostics** — DNS chain, local DNS/proxy/end-to-end tests, manual browser DNS observation, Podkop Diagnostics shortcut and JSON run log
- **Subscriptions** — vless/vmess/ss/trojan subscriptions per proxy slot, manual/cron/WAN updates, scheduler status and journal
- **Import/Export** — selected-item JSON bundle backups and raw config imports, review before applying and automatic backups
- **System Information** — component versions, update checks, interactive Podkop update via ttyd and podkop-engine update/rollback/slim-full switch
- **Local Update / Git Update** — self-update from an archive or GitHub Releases, same-version reinstall and LuCI cache cleanup
- **Argon Config** (optional) — global theme typography and app appearance profiles, monospace settings and status colors with live preview
- **Copy text** — clipboard controls for editors, logs, diagrams, diff previews and complete error details

## Requirements

Everything is developed and verified against one tested stack:

| Component | Tested | Role |
|---|---|---|
| OpenWrt | **25.12.6** (apk) | classic LuCI/Lua runtime (`luci-lua-runtime`); 24.10/opkg is not tested |
| Podkop | **0.7.24** | Generates the sing-box configuration. The outbound wrapper supports the generator shipped with `0.7.24-r1` and refuses to modify an unrecognized build. |
| podkop-engine | **1.14.4-r28** (slim) | Minimum for the base integration. To enable a FinalMask preset, use **1.14.6-r30 or newer** with `dialer.finalmask`. Keep FinalMask off when moving between r29 and r30: the TCP mask order changed. With stock feed `sing-box`, config editing and diagnostics remain available. |

Pulled in automatically by Podkop: `curl`, `jq`, `kmod-nft-tproxy`, `ca-bundle`.

Optional: `stubby` (Stubby editor, DoT diagnostics and the DNS chain view), `ttyd`
(interactive Podkop update terminal), `cron` (scheduled subscription updates).

Only the stack above has been tested. Engine builds older than **1.14.4-r28** are unsupported.

## Installation

Install the release archive on the router (including subscription sync and its boot service):

```sh
tar -xzf luci-app-podkop-tweaker-vX.Y.Z.tar.gz -C / &&
    /usr/bin/lua /usr/lib/lua/podkop-tweaker/subscription_sync.lua install
```

No ipk package build required — files are copied as-is. Restart the web interface
with `/etc/init.d/uhttpd restart` or use the built-in **Clear LuCI Cache** button.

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

Theme typography is stored in `/etc/config/argon`. If its CSS is lost after an
external theme update, use **Reinject CSS**.

**Tweaker Appearance** controls the app's Soft (default) / High contrast profile,
monospace text and light/dark status colors. Settings are stored in
`/etc/config/podkop-tweaker`; unsaved preview can be discarded by refreshing the page.

## Disclaimer

Podkop Tweaker is an independent third-party tool and is not affiliated with, endorsed by, or officially connected to the Podkop project or its maintainers.

"Podkop" is a trademark of the Podkop project. All references to Podkop in this application are for descriptive purposes only — to indicate compatibility and the intended use of this tool.

## License

[Apache-2.0](LICENSE)
