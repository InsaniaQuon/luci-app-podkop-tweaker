-- Author: InsaniaQuon
-- Podkop Tweaker | v4.16.0 | 07.12.2026 | Automatic subscription deletion sync

local APP_VERSION = "4.16.0"
-- Bump when UI assets change within the same unpublished release train.
local ASSET_REVISION = "4"

local H = require("podkop-tweaker.http")
local PDK = require("podkop-tweaker.api_podkop")
local SUB = require("podkop-tweaker.api_subs")
local STB = require("podkop-tweaker.api_stubby")
local SBX = require("podkop-tweaker.api_singbox")
local DIA = require("podkop-tweaker.api_diag")
local PROBE = require("podkop-tweaker.dns_probe")
local ARG = require("podkop-tweaker.api_argon")
local BND = require("podkop-tweaker.api_bundle")
local UPD = require("podkop-tweaker.api_update")
local ENGINE = require("podkop-tweaker.engine_update")

UPD.init(APP_VERSION)

module("luci.controller.podkop-tweaker", package.seeall)

function index()
    entry({"admin", "services", "podkop-tweaker"},
        alias("admin", "services", "podkop-tweaker", "config"),
        _("Podkop Tweaker"), 60)

    entry({"admin", "services", "podkop-tweaker", "config"},
        call("action_config"), nil, 10)

    entry({"admin", "services", "podkop-tweaker", "stubby"},
        call("action_stubby"), nil, 15)

    entry({"admin", "services", "podkop-tweaker", "singbox"},
        call("action_singbox"), nil, 16)

    entry({"admin", "services", "podkop-tweaker", "diagnostics"},
        call("action_diagnostics"), nil, 17)

    entry({"admin", "services", "podkop-tweaker", "import-export"},
        call("action_import_export"), nil, 20)

    entry({"admin", "services", "podkop-tweaker", "subscriptions"},
        call("action_subscriptions"), nil, 40)

    entry({"admin", "services", "podkop-tweaker", "argon"},
        call("action_argon"), nil, 45)

    entry({"admin", "services", "podkop-tweaker", "system-info"},
        call("action_system_info"), nil, 30)

    entry({"admin", "services", "podkop-tweaker", "update"},
        call("action_update"), nil, 50)

    entry({"admin", "services", "podkop-tweaker", "about"},
        call("action_about"), nil, 60)

    entry({"admin", "services", "podkop-tweaker", "api", "read_config"},
        call("api_read_config")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "save_config"},
        call("api_save_config")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "read_stubby_config"},
        call("api_read_stubby_config")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "save_stubby_config"},
        call("api_save_stubby_config")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "stubby_service_status"},
        call("api_stubby_service_status")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "stubby_service_toggle"},
        call("api_stubby_service_toggle")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "rollback_stubby"},
        call("api_rollback_stubby")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "export_stubby_config"},
        call("api_export_stubby_config")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "download_stubby_backup"},
        call("api_download_stubby_backup")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "stubby_chain_info"},
        call("api_stubby_chain_info")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "stubby_init_check"},
        call("api_stubby_init_check")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "stubby_init_fix"},
        call("api_stubby_init_fix")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "import_stubby_config"},
        call("api_import_stubby_config")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "apply_recommended_stubby"},
        call("api_apply_recommended_stubby")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "read_singbox_config"},
        call("api_read_singbox_config")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "save_singbox_config"},
        call("api_save_singbox_config")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "singbox_service_status"},
        call("api_singbox_service_status")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "singbox_service_toggle"},
        call("api_singbox_service_toggle")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "rollback_singbox"},
        call("api_rollback_singbox")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "export_singbox_config"},
        call("api_export_singbox_config")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "download_singbox_backup"},
        call("api_download_singbox_backup")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "import_singbox_config"},
        call("api_import_singbox_config")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "singbox_outbounds"},
        call("api_singbox_outbounds")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "singbox_patch_fragment"},
        call("api_singbox_patch_fragment")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "wrapper_status"},
        call("api_wrapper_status")).leaf = true
    entry({"admin", "services", "podkop-tweaker", "api", "outbound_policy"},
        call("api_outbound_policy")).leaf = true
    entry({"admin", "services", "podkop-tweaker", "api", "outbound_policy_apply"},
        call("api_outbound_policy_apply")).leaf = true
    entry({"admin", "services", "podkop-tweaker", "api", "outbound_policy_repair"},
        call("api_outbound_policy_repair")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "wrapper_toggle"},
        call("api_wrapper_toggle")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "fragment_settings"},
        call("api_fragment_settings")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "argon_typography"},
        call("api_argon_typography")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "argon_typography_save"},
        call("api_argon_typography_save")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "argon_typography_reset"},
        call("api_argon_typography_reset")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "argon_reinject"},
        call("api_argon_reinject")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "tweaker_appearance"},
        call("api_tweaker_appearance")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "tweaker_appearance_save"},
        call("api_tweaker_appearance_save")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "tweaker_appearance_reset"},
        call("api_tweaker_appearance_reset")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "tweaker_appearance_colors_reset"},
        call("api_tweaker_appearance_colors_reset")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "podkop_service_toggle"},
        call("api_podkop_service_toggle")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "podkop_autostart"},
        call("api_podkop_autostart")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "podkop_autostart_toggle"},
        call("api_podkop_autostart_toggle")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "stubby_autostart"},
        call("api_stubby_autostart")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "stubby_autostart_toggle"},
        call("api_stubby_autostart_toggle")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "diag_dns"},
        call("api_diag_dns")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "diag_proxy"},
        call("api_diag_proxy")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "diag_e2e"},
        call("api_diag_e2e")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "diag_dns_leak"},
        call("api_diag_dns_leak")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "export_config"},
        call("api_export_config")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "import_config"},
        call("api_import_config")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "export_bundle"},
        call("api_export_bundle")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "import_bundle"},
        call("api_import_bundle")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "download_backup"},
        call("api_download_backup")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "service_status"},
        call("api_service_status")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "rollback"},
        call("api_rollback")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "system_info"},
        call("api_system_info")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "update_start"},
        call("api_update_start")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "subscription_state"},
        call("api_subscription_state")).leaf = true
    entry({"admin", "services", "podkop-tweaker", "api", "subscription_sync_enable"},
        call("api_subscription_sync_enable")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "subscription_fetch"},
        call("api_subscription_fetch")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "subscription_attach"},
        call("api_subscription_attach")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "subscription_detach"},
        call("api_subscription_detach")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "settings_read"},
        call("api_settings_read")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "settings_save"},
        call("api_settings_save")).leaf = true
    entry({"admin", "services", "podkop-tweaker", "api", "auto_update_status"},
        call("api_auto_update_status")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "update_all_subs"},
        call("api_update_all_subs")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "download_sub_backup"},
        call("api_download_sub_backup")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "upload_update"},
        call("api_upload_update")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "apply_update"},
        call("api_apply_update")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "tweaker_check_update"},
        call("api_tweaker_check_update")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "tweaker_git_update"},
        call("api_tweaker_git_update")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "clear_cache"},
        call("api_clear_cache")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "check_updates"},
        call("api_check_updates")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "argon_theme_update"},
        call("api_argon_theme_update")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "argon_theme_job"},
        call("api_argon_theme_job")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "engine_update"},
        call("api_engine_update")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "app_version"},
        call("api_app_version")).leaf = true
    entry({"admin", "services", "podkop-tweaker", "api", "restart_status"},
        call("api_restart_status")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "read_update_log"},
        call("api_read_update_log")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "dns_observation_start"},
        call("api_dns_observation_start")).leaf = true
    entry({"admin", "services", "podkop-tweaker", "api", "dns_observation_results"},
        call("api_dns_observation_results")).leaf = true

    entry({"admin", "services", "podkop-tweaker", "api", "diag_dns_context"},
        call("api_diag_dns_context")).leaf = true
    entry({"admin", "services", "podkop-tweaker", "api", "diag_dns_round"},
        call("api_diag_dns_round")).leaf = true
end

local function render_page(template_name, extra)
    local reload = require("luci.http").formvalue("_pt_reload")
    local asset_version = APP_VERSION .. "-" .. ASSET_REVISION
    if require("podkop-tweaker.web_restart").valid_id(reload) then asset_version = asset_version .. "-" .. reload end
    local uci = require("luci.model.uci").cursor()
    local media = uci:get("luci", "main", "mediaurlbase") or ""
    local theme, mode = "", ""
    if media:find("argon", 1, true) then
        theme, mode = "argon", "normal"
        -- Match Argon's get_first('argon', 'global', 'mode'): the section may
        -- be anonymous, so do not assume it is named "global".
        local found = false
        uci:foreach("argon", "global", function(s)
            if not found then
                found = true
                if s.mode == "dark" or s.mode == "light" or s.mode == "normal" then
                    mode = s.mode
                end
            end
        end)
    elseif media:find("bootstrap", 1, true) then
        theme = "bootstrap"
    end
    local sync = require("podkop-tweaker.subscription_sync").status()
    local vars = {
        setup_subscription_sync = sync=="off" or sync=="repair",
        subscription_sync_unknown = not sync,
        app_version = APP_VERSION,
        asset_version = asset_version,
        csrf_token = H.ensure_csrf_token(),
        show_argon = (uci:get("podkop-tweaker", "settings", "show_argon_tab") == "1"),
        show_fragment = (uci:get("podkop-tweaker", "settings", "show_fragment_tools") == "1"),
        active = template_name,
        pt_theme = theme,
        pt_theme_mode = mode,
        pt_appearance = require("podkop-tweaker.appearance").read()
    }
    if extra then for k, v in pairs(extra) do vars[k] = v end end
    luci.template.render("podkop-tweaker/" .. template_name, vars)
end

function action_config()
    render_page("config")
end

function action_stubby()
    render_page("stubby")
end

function action_singbox()
    render_page("singbox", {show_fragment=false})
end

function action_diagnostics()
    render_page("diagnostics")
end

function action_import_export()
    local nixio = require("nixio")
    local auto_backup_attr = nixio.fs.stat("/etc/config/podkop.auto-backup")
    local auto_backup_time = auto_backup_attr
        and os.date("%H:%M %d.%m.%Y", auto_backup_attr.mtime) or nil
    local sub_backup_attr = nixio.fs.stat("/etc/config/podkop.sub-backup")
    local auto_sub_backup_time = sub_backup_attr
        and os.date("%H:%M %d.%m.%Y", sub_backup_attr.mtime) or nil
    local stubby_backup_attr = nixio.fs.stat("/etc/config/stubby.auto-backup")
    local stubby_backup_time = stubby_backup_attr
        and os.date("%H:%M %d.%m.%Y", stubby_backup_attr.mtime) or nil
    local singbox_backup_attr = nixio.fs.stat("/etc/sing-box/config.json.auto-backup")
    local singbox_backup_time = singbox_backup_attr
        and os.date("%H:%M %d.%m.%Y", singbox_backup_attr.mtime) or nil
    render_page("import-export", {
        auto_backup_time = auto_backup_time,
        auto_sub_backup_time = auto_sub_backup_time,
        stubby_backup_time = stubby_backup_time,
        singbox_backup_time = singbox_backup_time
    })
end

function action_system_info()
    render_page("system-info")
end

function action_subscriptions()
    render_page("subscriptions")
end

function action_argon()
    local uci = require("luci.model.uci").cursor()
    if uci:get("podkop-tweaker", "settings", "show_argon_tab") ~= "1" then
        luci.http.redirect(luci.dispatcher.build_url("admin/services/podkop-tweaker/config"))
        return
    end
    render_page("argon")
end

function action_update()
    render_page("update")
end

function action_about()
    render_page("about")
end

function api_app_version()
    local http = require("luci.http")
    http.prepare_content("application/json")
    H.no_cache()
    http.write_json({ version = APP_VERSION })
end

-- V2 adapter: uniform JSON envelope for pure handlers
local function json_api(csrf, fn, ...)
    local http = require("luci.http")
    http.prepare_content("application/json")
    H.no_cache()
    if csrf and not H.verify_csrf() then return end
    local ok, resp = pcall(fn, ...)
    if not ok then resp = { error = "Internal error" } end
    http.write_json(resp)
end

-- Bounded file transport for config/bundle content; legacy text fields still work.
-- Register the collector before CSRF/formvalue triggers multipart parsing.
local function content_api(fn, max_size)
    local http = require("luci.http")
    http.prepare_content("application/json")
    H.no_cache()
    local ok, resp = pcall(function()
        local upload
        if (http.getenv("CONTENT_TYPE") or ""):match("^multipart/form%-data") then
            upload = H.file_upload("content_file", max_size, "Content file")
        end
        if not H.verify_csrf() then return end
        local content
        if upload then
            local data, _, err = upload()
            if err then http.status(400, "Bad Request"); return { error = err } end
            content = data
        else content = http.formvalue("content") or "" end
        if type(content) ~= "string" or #content > max_size then return { error = "Content exceeds size limit" } end
        local handled, result = pcall(fn, content, http.formvalue("file"), http.formvalue("items"))
        return handled and result or { error = "Internal error" }
    end)
    if not ok then
        http.status(400, "Bad Request")
        resp = { error = "Cannot read content request", details = tostring(resp) }
    end
    if resp then http.write_json(resp) end
end

-- === Podkop ===

function api_read_config() return PDK.read_config() end
function api_export_config() return PDK.export_config() end
function api_download_backup() return PDK.download_backup() end

function api_system_info() json_api(false, PDK.system_info) end
function api_update_start() json_api(true, PDK.update_start) end
function api_save_config()
    content_api(PDK.save_config, PDK.CONFIG_MAX_SIZE)
end
function api_import_config()
    content_api(PDK.import_config, PDK.CONFIG_MAX_SIZE)
end
function api_service_status() json_api(false, PDK.service_status) end
function api_rollback() json_api(true, PDK.rollback) end
function api_podkop_service_toggle()
    local http = require("luci.http")
    json_api(true, PDK.service_toggle, http.formvalue("action") or "")
end
function api_podkop_autostart() json_api(false, PDK.autostart) end
function api_podkop_autostart_toggle()
    local http = require("luci.http")
    json_api(true, PDK.autostart_toggle, http.formvalue("action") or "")
end

-- === Subscriptions ===

function api_subscription_state() json_api(false, SUB.subscription_state) end
function api_subscription_sync_enable() json_api(true, require("podkop-tweaker.subscription_sync").enable) end
function api_download_sub_backup() return SUB.download_sub_backup() end

function api_subscription_fetch()
    local http = require("luci.http")
    json_api(true, SUB.subscription_fetch, http.formvalue("url") or "")
end
local function subscription_owner(http)
    return {link=http.formvalue("previous_link") or "", binding=http.formvalue("previous_binding") or "",
        url=http.formvalue("previous_url") or "", name=http.formvalue("previous_name") or ""}
end
function api_subscription_attach()
    local http = require("luci.http")
    json_api(true, SUB.subscription_attach,
        http.formvalue("section") or "",
        http.formvalue("index"),
        http.formvalue("subscription_url") or "",
        http.formvalue("proxy_name") or "",
        http.formvalue("link") or "", subscription_owner(http), http.formvalue("action"))
end
function api_subscription_detach()
    local http = require("luci.http")
    json_api(true, SUB.subscription_detach,
        http.formvalue("section") or "",
        http.formvalue("index"), subscription_owner(http), http.formvalue("unresolved")=="1")
end
function api_settings_read() json_api(false, SUB.settings_read) end
function api_auto_update_status() json_api(false, SUB.auto_update_status) end
function api_settings_save()
    local http = require("luci.http")
    json_api(true, SUB.settings_save,
        http.formvalue("auto_update_interval"),
        http.formvalue("auto_update_start") or "",
        http.formvalue("auto_update_on_restart") == "1",
        http.formvalue("log_display_count"),
        http.formvalue("log_only") == "1")
end
function api_update_all_subs() json_api(true, SUB.update_all) end

-- === Stubby ===

function api_read_stubby_config() return STB.read_config() end
function api_export_stubby_config() return STB.export_config() end
function api_download_stubby_backup() return STB.download_backup() end

function api_save_stubby_config()
    content_api(STB.save_config, STB.CONFIG_MAX_SIZE)
end
function api_stubby_service_status() json_api(false, STB.service_status) end
function api_stubby_service_toggle()
    local http = require("luci.http")
    json_api(true, STB.service_toggle, http.formvalue("action") or "")
end
function api_rollback_stubby() json_api(true, STB.rollback) end
function api_stubby_chain_info() json_api(false, STB.chain_info) end
function api_stubby_init_check() json_api(false, STB.init_check) end
function api_stubby_init_fix() json_api(true, STB.init_fix) end
function api_import_stubby_config()
    content_api(STB.import_config, STB.CONFIG_MAX_SIZE)
end
function api_apply_recommended_stubby() json_api(true, STB.apply_recommended) end
function api_stubby_autostart() json_api(false, STB.autostart) end
function api_stubby_autostart_toggle()
    local http = require("luci.http")
    json_api(true, STB.autostart_toggle, http.formvalue("action") or "")
end

-- === Sing-box ===

function api_read_singbox_config() return SBX.read_config() end
function api_export_singbox_config() return SBX.export_config() end
function api_download_singbox_backup() return SBX.download_backup() end

function api_save_singbox_config()
    content_api(SBX.save_config, SBX.CONFIG_MAX_SIZE)
end
function api_singbox_service_status() json_api(false, SBX.service_status) end
function api_singbox_service_toggle()
    local http = require("luci.http")
    json_api(true, SBX.service_toggle, http.formvalue("action") or "")
end
function api_rollback_singbox() json_api(true, SBX.rollback) end
function api_import_singbox_config()
    content_api(SBX.import_config, SBX.CONFIG_MAX_SIZE)
end
function api_singbox_outbounds() json_api(false, SBX.outbounds) end

function api_singbox_patch_fragment()
    local http = require("luci.http")
    json_api(true, SBX.patch_fragment,
        http.formvalue("tags"),
        http.formvalue("mode"),
        http.formvalue("fragment"),
        http.formvalue("record_fragment"),
        http.formvalue("fallback_delay"))
end

function api_wrapper_status() json_api(false, SBX.wrapper_status) end
function api_outbound_policy() json_api(false, require("podkop-tweaker.outbound_wrapper").status) end
function api_outbound_policy_apply()
    json_api(true, require("podkop-tweaker.outbound_wrapper").apply, require("luci.http").formvalue("selection"))
end
function api_outbound_policy_repair() json_api(true, require("podkop-tweaker.outbound_wrapper").repair) end

function api_wrapper_toggle()
    local http = require("luci.http")
    json_api(true, SBX.wrapper_toggle,
        http.formvalue("action") or "",
        http.formvalue("fragment"),
        http.formvalue("record_fragment"),
        http.formvalue("fallback_delay"))
end

function api_fragment_settings() json_api(false, SBX.fragment_settings) end

-- === Diagnostics ===

function api_diag_dns() json_api(true, DIA.dns) end
function api_diag_proxy() json_api(true, DIA.proxy) end
function api_diag_e2e() json_api(true, DIA.e2e) end
function api_diag_dns_leak() json_api(true, DIA.dns_leak) end
function api_dns_observation_start() json_api(true, DIA.dns_observation_start) end
function api_dns_observation_results()
    local http = require("luci.http")
    json_api(true, DIA.dns_observation_results, http.formvalue("id") or "")
end

-- === Repeated DNS Checks (plan v2: context GET + round POST) ===

function api_diag_dns_context() json_api(false, PROBE.context) end

function api_diag_dns_round()
    local http = require("luci.http")
    json_api(true, PROBE.round,
        http.formvalue("domain") or "",
        http.formvalue("round"),
        http.formvalue("order") or "",
        http.formvalue("context_id") or "")
end

-- === Argon ===

function api_argon_typography() json_api(false, ARG.typography) end

function api_argon_typography_save()
    local http = require("luci.http")
    json_api(true, ARG.typography_save, {
        font_size = http.formvalue("font_size"),
        font_family = http.formvalue("font_family"),
        font_family_custom = http.formvalue("font_family_custom"),
        font_weight = http.formvalue("font_weight"),
        line_height = http.formvalue("line_height"),
        letter_spacing = http.formvalue("letter_spacing"),
        menu_font_size = http.formvalue("menu_font_size"),
        menu_padding = http.formvalue("menu_padding")
    })
end

function api_argon_typography_reset() json_api(true, ARG.typography_reset) end
function api_argon_reinject() json_api(true, ARG.reinject) end
function api_argon_theme_update()
    local http = require("luci.http")
    json_api(true, ARG.theme_update, {
        async = http.formvalue("async"),
        restart_id = http.formvalue("restart_id")
    })
end
function api_argon_theme_job()
    json_api(false, ARG.theme_job_status, require("luci.http").formvalue("id") or "")
end

function api_tweaker_appearance() json_api(false, ARG.appearance) end
function api_tweaker_appearance_save()
    local http = require("luci.http")
    json_api(true, ARG.appearance_save, {
        profile = http.formvalue("profile"),
        mono_font_size = http.formvalue("mono_font_size"),
        mono_font_weight = http.formvalue("mono_font_weight"),
        mono_line_height = http.formvalue("mono_line_height"),
        color_success_light = http.formvalue("color_success_light"),
        color_error_light = http.formvalue("color_error_light"),
        color_warning_light = http.formvalue("color_warning_light"),
        color_success_dark = http.formvalue("color_success_dark"),
        color_error_dark = http.formvalue("color_error_dark"),
        color_warning_dark = http.formvalue("color_warning_dark")
    })
end
function api_tweaker_appearance_reset() json_api(true, ARG.appearance_reset) end
function api_tweaker_appearance_colors_reset() json_api(true, ARG.appearance_colors_reset) end

-- === Bundle ===

function api_export_bundle() return BND.export() end

function api_import_bundle()
    content_api(BND.import, BND.MAX_SIZE)
end

-- === Update ===

function api_upload_update()
    local http = require("luci.http")
    http.prepare_content("application/json")
    H.no_cache()
    -- Form parsing itself may throw before json_api() reaches pcall(fn).
    -- Keep this transport endpoint guarded, including parsing and CSRF.
    local ok, resp = pcall(function()
        local read_upload
        if (http.getenv("CONTENT_TYPE") or ""):match("^multipart/form%-data") then
            read_upload = H.file_upload("archive", UPD.UPLOAD_MAX_SIZE)
        end
        if not H.verify_csrf() then return end
        if read_upload then
            local data, filename, err = read_upload()
            if err then return { error = err } end
            return UPD.upload_binary(data, filename)
        end
        -- Retain the existing base64 contract for older clients.
        return UPD.upload(http.formvalue("file_data") or "", http.formvalue("file_name") or "")
    end)
    if not ok then
        http.status(400, "Bad Request")
        resp = { error = "Cannot read update request", details = tostring(resp) }
    end
    if resp then http.write_json(resp) end
end
function api_apply_update()
    local http = require("luci.http")
    json_api(true, UPD.apply, http.formvalue("reinstall"), http.formvalue("restart_id"))
end
function api_clear_cache() json_api(true, UPD.clear_cache, require("luci.http").formvalue("restart_id")) end
function api_restart_status() json_api(false, UPD.restart_status, require("luci.http").formvalue("id") or "") end
function api_check_updates() json_api(true, PDK.check_updates) end

function api_engine_update()
    local http = require("luci.http")
    json_api(true, ENGINE.apply, http.formvalue("target") or "")
end
function api_read_update_log() json_api(false, UPD.read_log) end
function api_tweaker_check_update() json_api(false, UPD.check_update) end
function api_tweaker_git_update()
    local http = require("luci.http")
    json_api(true, UPD.git_update,
        http.formvalue("download_url") or "",
        http.formvalue("force"),
        http.formvalue("restart_id"))
end
