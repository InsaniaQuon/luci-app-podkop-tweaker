-- Podkop Tweaker | v4.2.0 | 23.08.2026 | V2 pure handlers: args in -> response table out; HTTP layer moved to controller adapter
-- Hybrid exception: download_sub_backup delegates to the bounded download transport.

local SRV = require("podkop-tweaker.services")
local LIB = require("podkop-tweaker.lib")
local SCHED = require("podkop-tweaker.subsched")
local S = require("pt-subs-lib")
local NET = require("podkop-tweaker.net")

local M = {}

-- A failed foreach() is not proof that a section was removed. Check the
-- whole package before presenting or detaching a record without a live row.
local function no_live_slots(name)
    local all,err=require("luci.model.uci").cursor():get_all("podkop")
    if err or type(all)~="table" or not next(all) then return nil,"Cannot verify Podkop sections" end
    local sec=all[name]
    if not sec then return true end
    if type(sec)~="table" or sec[".name"]~=name then return nil,"Invalid Podkop section" end
    if sec[".type"]~="section" or sec.connection_type~="proxy" then return true end
    local field=({url="proxy_string",urltest="urltest_proxy_links",selector="selector_proxy_links"})[sec.proxy_config_type]
    if not field then return true end
    local links=sec[field]
    return links==nil or links=="" or type(links)=="table" and next(links)==nil
end

local function with_subscriptions(fn, lock_podkop)
    local response, progress = nil, {}
    local result, err, uncertain = SRV.with_lock("subscriptions", function()
        if lock_podkop then
            local locked,why,unknown = SRV.with_lock("podkop",function()
                response = fn(progress)
                return response
            end)
            if not locked then
                response = response or {}
                response.error = response.error or "Podkop lock failed"
                response.details = (response.details and response.details.."\n" or "")..tostring(why)
                response.success,response.unknown,response.applied = false,unknown or response.unknown,progress.applied or response.applied
            end
        else response = fn(progress) end
        return response
    end)
    if result then return result end
    response = response or {}
    response.success = false
    response.error = response.error or "Subscription lock failed"
    response.details = (response.details and (response.details .. "\n") or "") .. tostring(err)
    response.applied = response.applied or progress.applied or nil
    response.settings_saved = response.settings_saved or progress.settings_saved or nil
    response.unknown = uncertain or response.unknown or nil
    return response
end

local function update_response(result, attach)
    local response = {}
    for key, value in pairs(result) do
        if key ~= "details" and key ~= "error_details" and key ~= "need_restart" then response[key] = value end
    end
    response.outcomes, response.details = result.details, result.error_details
    if attach then response.unchanged = result.unchanged == 1 or nil end
    return response
end

function M.subscription_state()
    local subs, err = S.read_subs(SRV.SUBS_FILE)
    if not subs then return { error = err } end
    local sections = S.get_proxy_sections()

    local result = {}
    local seen = {}
    for _,sec in ipairs(sections) do seen[sec.name]=true end
    for name,slots in pairs(subs) do
        if not seen[name] and name~="settings" and LIB.sanitize_section_name(name) and type(slots)=="table" then
            for i,entry in pairs(slots) do
                if type(i)=="number" and type(entry)=="table" and entry.subscription_url then
                    local absent,why=no_live_slots(name)
                    if not absent then return {error=why or "Podkop sections changed; refresh"} end
                    sections[#sections+1]={name=name,proxy_config_type="No active slots",proxy_links={}}
                    break
                end
            end
        end
    end
    for _, sec in ipairs(sections) do
        local sec_data = {
            name = sec.name,
            proxy_config_type = sec.proxy_config_type,
            slots = {}
        }
        local sec_subs, slots_err = S.subscription_slots(subs, sec.name)
        if not sec_subs then return { error = slots_err } end
        local owners,positions = S.resolve_slots(sec_subs,sec.proxy_links,S.legacy_history(sec.name,sec.proxy_config_type))
        sec_data.unresolved = {}
        for i,entry in pairs(sec_subs) do
            if type(i) == "number" and type(entry) == "table" and entry.subscription_url and not positions[i] then
                sec_data.unresolved[#sec_data.unresolved+1] = {index=i-1,name=entry.proxy_name or "",url=entry.subscription_url,
                    binding=entry.binding_id or ""}
            end
        end
        local max_n, count_err = S.slot_count(sec.proxy_links)
        if not max_n then return { error = count_err } end
        for i = 1, max_n do
            local link = sec.proxy_links[i]
            if link ~= nil then
                local entry = sec_subs[owners[i]]
                table.insert(sec_data.slots, {
                    index = i - 1,
                    proxy = S.parse_proxy_link(link),
                    subscription = entry and {subscription_url=entry.subscription_url, proxy_name=entry.proxy_name,
                        last_updated=entry.last_updated, binding_id=entry.binding_id} or nil
                })
            end
        end
        sec_data.slot_count=#sec_data.slots
        table.insert(result, sec_data)
    end

    local sync,why=require("podkop-tweaker.subscription_sync").status()
    return { sections = result, section_count=#result, deletion_sync=sync, sync_error=not sync and why or nil }
end

function M.subscription_fetch(sub_url)
    if sub_url == "" then
        return { error = "URL is required" }
    end
    if not NET.valid_url(sub_url) then
        return { error = "Only HTTP(S) URLs allowed" }
    end

    local http_warning = sub_url:match("^http://") and true or false

    local raw, download_err = NET.fetch(sub_url, S.SUB_MAX_SIZE, 15, "sing-box")
    if not raw then return { error = "Failed to download subscription", details = download_err } end
    local proxies, parse_err = S.parse_subscription_raw(raw)
    if parse_err then return { error = parse_err } end

    if #proxies == 0 then
        return { error = "No proxy links found in subscription" }
    end

    return { success = true, proxies = proxies, http_warning = http_warning }
end

function M.subscription_attach(section_name, slot_index, subscription_url, proxy_name, new_link, expected, action)
    if action == "update" then
        if not expected or type(expected.link) ~= "string" then return {error="Refresh subscriptions before updating"} end
        expected.section = section_name
        local result = S.update_all_subscriptions(SRV.SUBS_FILE,SRV.UPDATE_LOG_FILE,SRV.UPDATE_LOG_MAX,"manual",expected)
        result = S.finish_subscription_update(result)
        if result.success and result.updated + result.unchanged ~= 1 then
            local detail = result.details[1] or {}
            result.success,result.error = false,detail.error or detail.reason or "Subscription was not updated"
        end
        return update_response(result,true)
    end
    local result = S.attach_subscription(SRV.SUBS_FILE, SRV.UPDATE_LOG_FILE, SRV.UPDATE_LOG_MAX,
        section_name, slot_index, subscription_url, proxy_name, new_link, expected)
    return update_response(S.finish_subscription_update(result), true)
end

function M.subscription_detach(section_name, slot_index, expected, unresolved)
    slot_index = tonumber(slot_index or "-1")

    if not slot_index or slot_index < 0 or slot_index > 999 or slot_index ~= math.floor(slot_index) or section_name == "" then
        return { error = "Missing required parameters" }
    end
    if not LIB.sanitize_section_name(section_name) then
        return { error = "Invalid section name" }
    end

    return with_subscriptions(function(progress)
        local subs, read_err = S.read_subs(SRV.SUBS_FILE)
        if not subs then return { error = read_err } end
        local slots, slots_err = S.subscription_slots(subs, section_name)
        if not slots then return { error = slots_err } end
        local section = S.current_section(section_name)
        if not section then
            if not unresolved then return {error="Proxy section changed; refresh"} end
            local absent,why=no_live_slots(section_name)
            if not absent then return {error=why or "Podkop sections changed; refresh"} end
            section={proxy_links={}}
        end
        local store
        if unresolved then
            local _,positions=S.resolve_slots(slots,section.proxy_links,S.legacy_history(section_name,section.proxy_config_type))
            store=slot_index+1
            local entry=slots[store]
            if not expected or positions[store] or type(entry)~="table" or entry.subscription_url~=expected.url or
                (entry.proxy_name or "")~=expected.name or (entry.binding_id or "")~=expected.binding then
                return {error="Subscription changed; refresh before detaching"}
            end
        else
            local context,why = S.slot_context(slots,section,slot_index,expected)
            if not context then return {error=why} end
            store = context.store
            if store then
                local live,read_err = S.current_proxy_link(section_name,section.proxy_config_type,context.pos-1)
                if live ~= context.link then return {error=read_err or "Proxy owner changed; refresh"} end
                local previous_id = slots[store].binding_id
                local ok,err,partial,unknown = S.protect_legacy(subs,SRV.SUBS_FILE,section,context.pos,slots[store])
                progress.applied = partial or (ok and not previous_id and slots[store].binding_id ~= nil) or nil
                if not ok then return {error=err,applied=partial,unknown=unknown} end
            end
        end
        if store then
            slots[store] = nil
            local saved, save_err, applied, unknown = S.write_subs(subs, SRV.SUBS_FILE)
            progress.applied = saved or applied or progress.applied
            if not saved then return { error = "Failed to save data", details = save_err, applied = progress.applied, unknown = unknown } end
        end
        return { success = true }
    end, true)
end

function M.settings_read()
    local subs, err = S.read_subs(SRV.SUBS_FILE)
    if not subs then return { error = err } end
    local settings = subs.settings or {}

    return {
        auto_update_interval = settings.auto_update_interval or 0,
        auto_update_start = settings.auto_update_start or "",
        auto_update_on_restart = settings.auto_update_on_restart or false,
        log_display_count = settings.log_display_count or 10
    }
end

function M.settings_save(interval_raw, start_time, on_restart, log_display_raw, log_only)
    local interval = tonumber(interval_raw or "0") or 0
    local log_display = tonumber(log_display_raw or "10") or 10
    if log_display < 1 then log_display = 1 end
    if log_display > 25 then log_display = 25 end
    log_display = math.floor(log_display)

    if log_only ~= true and interval > 0 then
        if interval < 1 or interval > 24 or interval ~= math.floor(interval) then
            return { error = "Interval must be 1-24 hours" }
        end
        if type(start_time) ~= "string" or not start_time:match("^%d%d:%d%d$") then
            return { error = "Invalid start time, use HH:MM" }
        end
        local sh = tonumber(start_time:sub(1, 2))
        local sm = tonumber(start_time:sub(4, 5))
        if not sh or sh > 23 or not sm or sm > 59 then
            return { error = "Invalid start time value" }
        end
    else
        interval = 0
        start_time = ""
    end

    return with_subscriptions(function(progress)
        local subs, read_err = S.read_subs(SRV.SUBS_FILE)
        if not subs then return { error = read_err } end
        subs.settings = subs.settings or {}
        subs.settings.log_display_count = log_display
        if log_only ~= true then
            subs.settings.auto_update_interval = interval
            subs.settings.auto_update_start = start_time
            subs.settings.auto_update_on_restart = on_restart == true
        end
        local saved, save_err, applied, unknown = S.write_subs(subs, SRV.SUBS_FILE)
        progress.applied = saved or applied or nil
        progress.settings_saved = progress.applied
        if not saved then return { error = "Failed to save settings", details = save_err, applied = applied,
            settings_saved = applied, unknown = unknown } end
        if log_only == true then return { success = true } end
        local ok, err = SCHED.apply(interval, start_time, on_restart == true)
        if not ok then
            return { success = false, settings_saved = true, applied = true,
                error = "Settings saved, but scheduling failed", details = err }
        end
        return { success = true }
    end)
end

function M.auto_update_status()
    local settings = M.settings_read()
    if settings.error then return settings end
    return SCHED.status(settings, SRV.UPDATE_LOG_FILE)
end

function M.update_all()
    local result = S.update_all_subscriptions(SRV.SUBS_FILE, SRV.UPDATE_LOG_FILE, SRV.UPDATE_LOG_MAX, "manual")
    return update_response(S.finish_subscription_update(result))
end

function M.download_sub_backup()
    require("podkop-tweaker.http").send_download("/etc/config/podkop.sub-backup", "podkop-sub-backup.conf", "Sub backup file not found")
end

return M
