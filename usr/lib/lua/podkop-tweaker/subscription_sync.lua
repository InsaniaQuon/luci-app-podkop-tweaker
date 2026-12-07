-- Confirmed disk inventory and subscription bindings are published together.
local S = require("podkop-tweaker.services")
local L = require("podkop-tweaker.lib")
local B = require("pt-subs-lib")
local M = {}
local config = "/etc/config/podkop"
local inventory = ".sync_inventory"
local fields = {url="proxy_string", urltest="urltest_proxy_links", selector="selector_proxy_links"}
local interesting = {connection_type=true, proxy_config_type=true, proxy_string=true,outbound_json=true,
    selector_proxy_links=true, urltest_proxy_links=true, urltest_fallback_links=true}

-- Read committed bytes, never the caller's staged UCI overlay. Refuse an
-- unsupported/partial inventory instead of interpreting it as an empty list.
function M.sections(bytes)
    assert(L.validate_uci_config(bytes))
    local records, names, current, settings = {}, {}
    for _,stmt in ipairs(assert(L.uci_statements(bytes,true))) do
        local t=stmt.tokens
        if t[1]=="config" then
            assert(t[2] and #t<=3,"Malformed config declaration")
            current=nil
            if t[3] then
                assert(not names[t[3]],"Duplicate Podkop section")
                names[t[3]]=true
            end
            if t[2]=="settings" and t[3]=="settings" then settings=true end
            if t[2]=="section" then
                assert(L.sanitize_section_name(t[3]),"Unsupported anonymous Podkop section")
                current={name=t[3]}
                records[#records+1]=current
            end
        else
            assert((t[1]=="list" or t[1]=="option") and #t==3,"Malformed Podkop option")
            if current and interesting[t[2]] then
                local list=t[2]:match("_links$")~=nil
                if list and t[1]=="list" then
                    current[t[2]]=current[t[2]] or {}
                    assert(type(current[t[2]])=="table","Mixed Podkop list types")
                    table.insert(current[t[2]],t[3])
                else
                    assert(t[1]=="option" and not current[t[2]],"Ambiguous Podkop option")
                    current[t[2]]=t[3]
                end
            end
        end
    end
    assert(settings,"Missing Podkop settings section")
    local sections,opaque={},{}
    for _,r in ipairs(records) do
        local active
        if r.connection_type=="proxy" then
            if r.proxy_config_type=="outbound" then assert(r.outbound_json,"Missing Podkop outbound JSON")
            else active=assert(fields[r.proxy_config_type],"Unsupported Podkop proxy mode") end
        else
            assert(r.connection_type=="vpn" or r.connection_type=="block" or r.connection_type=="exclusion",
                "Unknown Podkop connection type")
        end
        if r.outbound_json then opaque[r.name]=r.outbound_json end
        local sec={name=r.name,proxy_config_type=r.proxy_config_type,proxy_links={},other_links={}}
        -- Switching modes can hide a still-configured link. Keep it in the
        -- presence count, but never assign a subscription to a dormant slot.
        for _,field in ipairs({"proxy_string","selector_proxy_links","urltest_proxy_links","urltest_fallback_links"}) do
            local value=r[field]
            if type(value)=="string" then value=value~="" and {value} or {} end
            local dest=field==active and sec.proxy_links or sec.other_links
            for _,link in ipairs(value or {}) do
                assert(B.validate_proxy_link(link))
                dest[#dest+1]=link
            end
        end
        sections[r.name]=sec
    end
    return sections,opaque
end

-- A LuCI timeout alone is not rollback completion: rpcd uses a minimum
-- timeout and restores disk bytes before purging its Podkop snapshot.
function M.settled()
    local reply,err=require("luci.util").ubus("session","get",
        {ubus_rpc_session=string.rep("0",32),keys={"rollback"}})
    assert(not err and type(reply)=="table" and type(reply.values)=="table","Cannot verify LuCI apply state")
    local r=reply.values.rollback
    if r~=nil and not (type(r)=="table" and not next(r)) then
        assert(type(r)=="table" and type(r.timeout)=="number" and type(r.token)=="string" and
            type(r.session)=="string","Unknown LuCI rollback state")
        if r.timeout>=os.time() then return false end
    end
    local bytes,why,errno=S.read_file("/var/run/rpcd/snapshot-files/podkop",L.UCI_MAX_SIZE)
    if bytes then return false end
    assert(errno==2,why)
    -- libuci still searches its default delta directory with a private -t.
    local delta,delta_err,delta_errno=S.read_file("/tmp/.uci/podkop",L.UCI_MAX_SIZE)
    assert(delta or delta_errno==2,delta_err)
    if delta and delta~="" then return false end
    return true
end

local function committed_sections()
    local pipe=assert(io.popen(S.checked_command("uci -q -c /etc/config -C '' -t /dev/null export podkop"),"r"))
    local ok,raw=pcall(S.read_stream,pipe,L.UCI_MAX_SIZE+128)
    local closed=pipe:close()
    assert(ok and raw and closed,"Cannot read native Podkop UCI export")
    local body=raw:match("^package podkop\r?\n(.*)\nPT_EXIT:0\n$")
    assert(body,"Cannot verify native Podkop UCI parse")
    return M.sections(body)
end

local function equal(a,b)
    if type(a)~="table" or type(b)~="table" then return a==b end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end

local function capture(sections,subs)
    local nodes,owners={},{}
    for name,sec in pairs(sections) do
        local counts,claims={},{}
        nodes[name],owners[name]=counts,claims
        for _,list in ipairs({sec.proxy_links,sec.other_links}) do
            for _,link in ipairs(list) do
                local key=assert(B.node_key(link))
                counts[key]=(counts[key] or 0)+1
            end
        end
        local slots=assert(B.subscription_slots(subs,name))
        local history=B.legacy_history(name,sec.proxy_config_type)
        local _,positions=B.resolve_slots(slots,sec.proxy_links,function(label)
            local key,err=history(label)
            assert(not err,err)
            return key
        end)
        for store,pos in pairs(positions) do
            local entry,key=slots[store],B.node_key(sec.proxy_links[pos])
            if counts[key]==1 and entry.subscription_url and entry.subscription_url~="" then
                if not entry.binding_id then
                    local id=assert(B.new_operation_id()).."-0"
                    assert(B.prepare_legacy(subs,sec,pos,entry,id))
                    entry.binding_id,entry.binding_key=id,key
                end
                claims[key]=entry.binding_id
            end
        end
    end
    return {version=1,nodes=nodes,owners=owners}
end

local function validate_inventory(old)
    assert(type(old)=="table" and old.version==1 and type(old.nodes)=="table" and
        type(old.owners)=="table" and type(old.boot)=="string","Unknown subscription sync inventory")
    assert(type(old.opaque)=="table","Invalid outbound inventory")
    for name,value in pairs(old.opaque) do
        assert(type(name)=="string" and type(value)=="string","Invalid saved custom outbound")
    end
    for name,counts in pairs(old.nodes) do
        assert(type(name)=="string" and L.sanitize_section_name(name) and type(counts)=="table" and
            type(old.owners[name])=="table","Invalid saved section inventory")
        for key,count in pairs(counts) do
            assert(B.validate_proxy_link(key) and type(count)=="number" and count>=1 and count==math.floor(count),
                "Invalid saved node count")
        end
    end
    for name,claims in pairs(old.owners) do
        assert(old.nodes[name] and type(claims)=="table","Invalid saved ownership")
        for key,id in pairs(claims) do
            assert(old.nodes[name][key]==1 and type(id)=="string" and id:match("^[0-9a-f]+%-%d+$"),
                "Invalid saved node owner")
        end
    end
end

local function prune(old,now,subs)
    for name,value in pairs(now.opaque) do
        if value~=old.opaque[name] then return 0 end
    end
    local present={}
    for name,counts in pairs(now.nodes) do
        local before=old.nodes[name] or {}
        for key,count in pairs(counts) do
            -- Includes moves into a different section and additions to fallback.
            if count>(before[key] or 0) then return 0 end
            present[key]=true
        end
    end
    local removed=0
    for name,claims in pairs(old.owners) do
        local slots=assert(B.subscription_slots(subs,name))
        for i,entry in pairs(slots) do
            if type(i)=="number" and type(entry)=="table" and entry.binding_id then
                local key=entry.binding_key
                if not present[key] and claims[key]==entry.binding_id and old.nodes[name][key]==1 then
                    slots[i]=nil
                    removed=removed+1
                end
            end
        end
    end
    return removed
end

local function reconcile(seed_only)
    if not M.settled() then return {pending=true} end
    local bytes=assert(S.read_file(config,L.UCI_MAX_SIZE))
    local subs,err,source=B.read_subs(S.SUBS_FILE)
    assert(subs,err)
    local old=subs[inventory]
    if old~=nil then validate_inventory(old) end
    -- rpcd's rollback snapshots are in RAM. After boot we cannot prove what
    -- happened to a provisional edit during shutdown; start a fresh baseline.
    local boot=assert(S.read_file("/proc/sys/kernel/random/boot_id",64)):match("^([%x%-]+)%s*$")
    assert(boot and #boot==36,"Cannot identify current boot")
    local sections,opaque=committed_sections()
    local disk,disk_opaque=M.sections(bytes)
    assert(equal(disk,sections) and equal(disk_opaque,opaque),"Native and disk Podkop inventories disagree")
    local now=capture(sections,subs)
    now.opaque=opaque
    now.boot=boot
    local removed=not seed_only and old and old.boot==boot and prune(old,now,subs) or 0
    if equal(old,now) then return {removed=0} end
    subs[inventory]=now
    local stage=assert(B.stage_subs(subs,S.SUBS_FILE))
    local current,why,errno=S.read_file(S.SUBS_FILE,B.SUB_MAX_SIZE)
    assert(current or errno==2,why)
    if current~=source or not M.settled() or assert(S.read_file(config,L.UCI_MAX_SIZE))~=bytes then
        assert(S.discard_stage(stage))
        return {pending=true}
    end
    assert(S.publish_file(stage,S.SUBS_FILE))
    return {removed=removed}
end

function M.run(seed_only)
    return S.with_lock("subscriptions",function()
        return S.with_lock("podkop",function() return reconcile(seed_only) end)
    end)
end

local init="/etc/init.d/pt-subscription-sync"
local boot_link="/etc/rc.d/S98pt-subscription-sync"
local script=[[#!/bin/sh /etc/rc.common
START=98
USE_PROCD=1
start_service() {
    local listener
    listener=$(/usr/bin/lua /usr/lib/lua/podkop-tweaker/subscription_sync.lua listener) || return 1
    procd_open_instance
    procd_set_param command /usr/bin/ucode -lubus -luloop -e "$listener"
    procd_set_param respawn
    procd_set_param stderr 1
    procd_close_instance
}
]]
-- Listen before the initial check. No recurring timer while the configuration
-- is settled. A second event during a check is queued by ubus.
local listener=[[
uloop.init();
const bus = ubus.connect();
if (!bus) die("Subscription sync: ubus unavailable");
let delay = 2000, timer, seeded = false;
timer = uloop.timer(-1, function() {
    const rc = system(["/usr/bin/lua", "/usr/lib/lua/podkop-tweaker/subscription_sync.lua", seeded ? "reconcile" : "seed"]);
    if (rc != 0) {
        timer.set(delay);
        delay = min(delay * 2, 60000);
    } else {
        seeded = true;
        delay = 2000;
    }
});
function changed(event) {
    if ((event.type == "config.change" && event.data.config == "podkop") ||
        (event.type == "instance.start" && event.data.service == "podkop")) {
        delay = 2000;
        timer.set(500);
    }
}
const sub = bus.subscriber(changed, function() { uloop.end(); });
if (!sub || !sub.subscribe("service") || !timer.set(1)) die("Subscription sync: cannot subscribe");
uloop.run();
]]

local function service_running()
    local ok,raw=S.exec_bounded([[ubus -t 3 call service list '{"name":"pt-subscription-sync"}']])
    local list=ok and B.json_parse(raw)
    if type(list)~="table" then return nil,"Cannot check subscription sync service" end
    local record=list["pt-subscription-sync"]
    if record==nil then return false end
    if type(record)~="table" then return nil,"Invalid subscription sync service record" end
    local instances=record.instances
    if instances==nil then return false end
    if type(instances)~="table" then return nil,"Invalid subscription sync instances" end
    if not next(instances) then return false end
    for name in pairs(instances) do
        if name~="instance1" then return nil,"Unexpected subscription sync instance" end
    end
    local instance=instances.instance1
    if type(instance)~="table" or type(instance.running)~="boolean" then return nil,"Unknown subscription sync running state" end
    return instance.running
end

local function boot_enabled()
    -- rc.common enable uses ln -sf: never replace an administrator's file/link.
    local enabled,_,code=S.exec_checked("if test -L "..boot_link.."; then "..
        "test \"$(readlink "..boot_link..")\" = ../init.d/pt-subscription-sync || exit 2; "..
        "elif test -e "..boot_link.."; then exit 2; else exit 1; fi")
    if not enabled and code~=1 then return nil,"Cannot verify subscription sync boot link" end
    return enabled
end

function M.status()
    local bytes,err,errno=S.read_file(init,8192)
    if not bytes then return errno==2 and "off" or nil,err end
    if bytes~=script then return nil,"Unrecognized subscription sync init script" end
    local running,service_err=service_running()
    if running==nil then return nil,service_err end
    local enabled,boot_err=boot_enabled()
    if enabled==nil then return nil,boot_err end
    return running and enabled and "on" or "repair",nil,running,enabled
end

function M.enable()
    local result,err=S.with_lock("subscriptions",function()
        local status,why,running,enabled=M.status()
        if not status then return {error=why} end
        if status=="on" then return {success=true} end
        local compatible=S.exec_checked("test ! -L "..init.." && /usr/bin/ucode -lubus -luloop -e 'exit(0)'")
        if not compatible then return {error="Cannot install deletion sync: check the init path and ucode ubus/uloop modules"} end
        -- Register first, including during pending LuCI Apply. The listener
        -- subscribes before seeding and retries the read until it is settled.
        if status=="off" then
            running,why=service_running()
            if running~=false then return {error=why or "Unexpected running subscription sync service"} end
            enabled,why=boot_enabled()
            if enabled==nil then return {error=why} end
            local wrote,detail=S.write_file_atomic(init,script,{executable=true})
            if not wrote then return {error=detail} end
        end
        if not enabled then
            local ok,detail=S.exec_checked(init.." enable")
            if not ok then return {error="Cannot enable subscription sync at boot",details=detail} end
        end
        if not running then
            local ok,detail=S.exec_checked(init.." start")
            if not ok then return {error="Cannot start subscription sync",details=detail} end
        end
        return {success=true}
    end)
    return result or {error=err}
end

if arg and arg[0]=="/usr/lib/lua/podkop-tweaker/subscription_sync.lua" then
    if arg[1]=="listener" then io.write(listener)
    elseif arg[1]=="install" then
        local ok,result=pcall(M.enable)
        if not ok or not result.success then
            io.stderr:write("Subscription sync setup failed: ", tostring(ok and result.error or result), "\n")
            if ok and result.details then io.stderr:write(result.details, "\n") end
            os.exit(1)
        end
    elseif arg[1]=="reconcile" or arg[1]=="seed" then
        local ok,result=pcall(M.run,arg[1]=="seed")
        if not ok or not result then
            io.stderr:write("Subscription sync: cannot verify or save inventory; retrying\n")
            os.exit(1)
        end
        os.exit(result.pending and 75 or 0)
    end
end
return M
