-- Shared read-only discovery, persistent selection and generator CLI.
local S = require("podkop-tweaker.services")
local H = require("podkop-tweaker.outbound_hook")
local L = require("podkop-tweaker.lib")
local J = require("luci.jsonc")
local Subs = require("pt-subs-lib")
local M = {}
local option = "outbound_wrapper_v1"
-- In engine 1.14.6-r30 the first mask sees the write first. Keep one catalog
-- for the generator, inventory matching and the read-only LuCI preview.
local default_preset = "podkop-engine"
-- luci.jsonc serializes repeated table references as null, even across presets.
local function xray_first_write()
    return {type="fragment", packets="1-1", lengths={"114","1"}, delays={"1"}, max_split="11"}
end
local mask_presets = {
    [default_preset] = {tcp={
        {type="fragment", packets="tlshello", length="11-24", delay="0"},
        {type="fragment", packets="1-1", length="100-200", max_split="2"}
    }},
    ["tlshello-0-len"] = {tcp={
        {type="fragment", packets="tlshello", lengths={"0","104","1"}, delays={"0"}, max_split="0"},
        xray_first_write()
    }},
    ["tlshello-6-98"] = {tcp={
        {type="fragment", packets="tlshello", lengths={"6","98","1"}, delays={"0"}, max_split="0"},
        xray_first_write()
    }}
}
local function equal(a,b,mask_numbers)
    -- The engine accepts both a number and its decimal string for a fixed range.
    if mask_numbers and type(a)=="number" and type(b)=="string" then return tostring(a)==b end
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k,v in pairs(a) do if not equal(v,b[k],mask_numbers) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end
local function identify_mask(mask)
    if type(mask)~="table" then return nil end
    for name,profile in pairs(mask_presets) do
        if equal(mask,profile,true) then return name end
    end
end
local function decode(v)
    return (v:gsub("%%(%x%x)", function(x) return string.char(tonumber(x,16)) end))
end
local function text(v)
    return type(v)=="string" and #v>0 and #v<=256 and not v:find("%c")
end
local function settings(uci)
    local cfg = assert(uci:get_all("podkop-tweaker","settings"), "Cannot read Tweaker settings")
    if cfg[option] == nil then return {rules={},tcp=false,record=true,delay="500ms"} end
    assert(type(cfg[option])=="string" and #cfg[option]<=65536,"Invalid wrapper settings")
    local p=assert(J.parse(cfg[option]),"Invalid wrapper settings JSON")
    assert(type(p)=="table" and type(p.rules)=="table","Invalid wrapper rules")
    assert(p.binding_aliases==nil or type(p.binding_aliases)=="table","Invalid wrapper binding aliases")
    -- Expand 4.15's shared preset on the decoded copy. A read never commits.
    local legacy=p.mask_preset
    if legacy==nil then legacy=default_preset end
    assert(mask_presets[legacy],"Unknown saved FinalMask preset")
    for id,rule in pairs(p.rules) do
        if rule=="mask" then rule=legacy; p.rules[id]=rule end
        assert(type(id)=="string" and #id<=512 and (rule=="fragment" or mask_presets[rule]),"Invalid saved selection")
    end
    p.mask_preset=nil
    assert(type(p.tcp)=="boolean" and type(p.record)=="boolean" and type(p.delay)=="string" and
        #p.delay<=12 and (p.delay:match("^%d+ms$") or p.delay:match("^%d+s$")),"Invalid Fragment profile")
    return p
end
local function inventory(cfg, sections, p, subs)
    assert(type(cfg)=="table" and type(cfg.outbounds)=="table","Invalid generated outbounds")
    subs=subs or {}
    local aliases=subs[".wrapper_aliases"] or {}
    local former_names={}
    for key,binding in pairs(aliases) do
        local section,name=key:match("^([^:]+):(.+)$")
        local id=section.."!:"..binding
        former_names[id]=name
        -- Until Apply persists this translation the original name rule still
        -- names the old binding. After Apply the same name is free for an
        -- unrelated unbound node; a new binding gets a new translation.
        p.binding_aliases=p.binding_aliases or {}
        if p.binding_aliases[key]~=binding then
            if p.rules[key] then
                assert(not p.rules[id],"Conflicting legacy and bound wrapper assignments")
                p.rules[id],p.rules[key]=p.rules[key],nil
            end
            p.binding_aliases[key]=binding
        end
    end
    local bytag,rows,counts={},{},{}
    for _,o in ipairs(cfg.outbounds) do
        if type(o.tag)=="string" then
            assert(not bytag[o.tag],"Duplicate outbound tag")
            bytag[o.tag]=o
        end
    end
    local function add(sec,tag,link,single,binding,ambiguous)
        local o=bytag[tag]
        if not o then return end
        local name=type(link)=="string" and link:match("#(.+)$")
        name=name and decode(name)
        local named=text(name)
        local id=sec..":"..(named and name or (single and "@section" or tag))
        if binding then id=sec.."!:"..binding end
        local tls=o.tls or {}
        local eligible=not ambiguous and (named or single or binding) and tls.enabled==true and not o.detour
        if link and eligible then
            local protocol,auth,host,port=link:match("^([%w]+)://([^@]+)@([^:/?#]+):(%d+)")
            if not host then protocol,auth,host,port=link:match("^([%w]+)://([^@]+)@%[([^%]]+)%]:(%d+)") end
            eligible=host~=nil and protocol==o.type and host==o.server and tonumber(port)==o.server_port
                and ((protocol=="vless" and decode(auth)==o.uuid) or (protocol=="trojan" and decode(auth)==o.password))
        end
        local frag=tls.fragment==true or tls.record_fragment==true
        local matched=frag and (tls.fragment==true)==p.tcp and (tls.record_fragment==true)==p.record and
            (not p.tcp or tls.fragment_fallback_delay==p.delay)
        local preset=identify_mask(o.finalmask)
        local rule=p.rules[id]
        local wanted=mask_presets[rule] and "mask" or rule
        rows[#rows+1]={id=id,section=sec,name=named and name or tag,tag=tag,
            eligible=eligible==true, mask=o.finalmask~=nil, preset=preset, exact=preset~=nil and preset==rule,
            fragment=frag, matches_fragment=matched, wanted=wanted, saved_preset=wanted=="mask" and rule or nil}
        counts[id]=(counts[id] or 0)+1
    end
    for sec,v in pairs(sections) do
        if v[".type"]=="section" and v.connection_type=="proxy" then
            local slots=assert(Subs.subscription_slots(subs,sec))
            local function list(key,suffix)
                local links=v[key] or {}
                if type(links)=="string" then links={links} end
                assert(type(links)=="table","Invalid Podkop link list")
                local owners=suffix~="-fallback-" and Subs.resolve_slots(slots,links) or {}
                for i,link in ipairs(links) do
                    local owner=owners[i] and slots[owners[i]]
                    add(sec,sec..suffix..i.."-out",link,false,owner and owner.binding_id,owners[i]==false)
                end
            end
            if v.proxy_config_type=="urltest" then
                list("urltest_proxy_links","-"); list("urltest_fallback_links","-fallback-")
            elseif v.proxy_config_type=="selector" then list("selector_proxy_links","-")
            elseif v.proxy_config_type=="url" then
                local owners=Subs.resolve_slots(slots,{v.proxy_string})
                local owner=owners[1] and slots[owners[1]]
                add(sec,sec.."-out",v.proxy_string,true,owner and owner.binding_id,owners[1]==false)
            elseif v.proxy_config_type=="outbound" then add(sec,sec.."-out",nil,true) end
        end
    end
    for _,r in ipairs(rows) do
        if counts[r.id]~=1 then r.eligible=false end
    end
    for id,rule in pairs(p.rules) do
        if not counts[id] then rows[#rows+1]={id=id,section=id:match("^([^:!]+)") or "Missing",
            name=former_names[id] or id:match(":(.*)$") or id,tag="",eligible=false,missing=true,
            wanted=mask_presets[rule] and "mask" or rule,saved_preset=mask_presets[rule] and rule or nil} end
    end
    table.sort(rows,function(a,b) return a.section<b.section or (a.section==b.section and a.tag<b.tag) end)
    return rows
end
local function snapshot(path)
    local u=require("luci.model.uci").cursor()
    local sections,err=u:get_all("podkop")
    assert(not err and type(sections)=="table",err or "Cannot read Podkop configuration")
    for name,section in pairs(sections) do
        assert(type(name)=="string" and type(section)=="table" and section[".name"]==name
            and type(section[".type"])=="string","Invalid Podkop section inventory")
    end
    local live=assert(sections.settings and sections.settings.config_path,"Missing Podkop config path")
    assert(u:get("sing-box","main","conffile")==live,"Podkop and sing-box paths differ")
    local bytes=assert(S.read_file(path or live,S.SINGBOX_MAX_SIZE))
    local p=settings(u)
    -- Filter only the freshly decoded working copy. Status and generation never
    -- commit it. Apply re-reads under its locks and commits both modes together.
    for id in pairs(p.rules) do
        local owner=assert(id:match("^([^:!]+)!?:.+$"),"Invalid saved outbound identity")
        if not sections[owner] then p.rules[id]=nil end
    end
    local subs=assert(Subs.read_subs(S.SUBS_FILE))
    return inventory(assert(J.parse(bytes),"Invalid sing-box JSON"),sections,p,subs),p
end
local function summary(rows,p,mode,ready)
    local applied,selected,temporary,bad=0,0,0,0
    for _,rule in pairs(p.rules) do
        if rule==mode or (mode=="mask" and mask_presets[rule]) then selected=selected+1 end
    end
    for _,r in ipairs(rows) do
        local present=(mode=="mask" and r.mask) or (mode=="fragment" and r.fragment)
        if r.wanted==mode then
            if r.eligible and ((mode=="mask" and r.exact and not r.fragment) or
                (mode=="fragment" and r.matches_fragment and not r.mask)) then applied=applied+1 end
        elseif present then temporary=temporary+1 end
        if present and ((r.mask and r.fragment) or (mode=="mask" and not r.preset)) then bad=bad+1 end
    end
    local state="OFF"
    if bad>0 or applied~=selected or (selected>0 and not ready) then state="ERROR"
    elseif selected>0 then state="ON"
    elseif temporary>0 then state="Temporary" end
    return {state=state,applied=applied,selected=selected,temporary=temporary}
end
local function view()
    local rows,p=snapshot()
    local ready=H.status()
    -- Stable snapshot for stale-tab protection, not an authentication credential.
    local facts={"per-node",tostring(ready),tostring(p.tcp),tostring(p.record),p.delay}
    for _,r in ipairs(rows) do
        facts[#facts+1]=J.stringify({r.id,r.tag,p.rules[r.id] or "",r.eligible,r.mask or false,r.preset or "",
            r.fragment or false,r.matches_fragment or false})
    end
    local hash=7
    for i=1,#facts do for j=1,#facts[i] do hash=(hash*131+facts[i]:byte(j))%2147483647 end end
    return {rows=rows,count=#rows,revision=tostring(hash),ready=ready,
        fragment=summary(rows,p,"fragment",ready),mask=summary(rows,p,"mask",ready),
        tcp=p.tcp,record=p.record,delay=p.delay,mask_presets=mask_presets,per_node=true},p
end
local function guarded(fn,...)
    local ok,result=pcall(fn,...)
    return ok and result or {error=tostring(result)}
end
function M.status() return guarded(view) end
function M.repair() return guarded(H.install) end
local function check_mask_engine()
    local ok,output=S.exec_bounded("sing-box version")
    local version=ok and output:match("^sing%-box version (%S+)")
    assert(L.parse_engine_version(version) and not L.engine_version_lt(version,"1.14.6-r30"),
        "Enabling FinalMask requires podkop-engine 1.14.6-r30 or newer")
    local features=output:match("\nFeatures:[ \t]*([^\r\n]*)") or ""
    assert((","..features:gsub("%s","")..","):find(",dialer.finalmask,",1,true),
        "Installed engine does not advertise dialer.finalmask")
end
local function set_masks(req,p,available)
    assert(type(req.changes)=="table" and next(req.changes) and req.ids==nil,
        "Expected per-node changes; reopen FinalMask settings")
    local enabling=false
    for id,choice in pairs(req.changes) do
        local node=available[id]
        assert(node and (choice=="off" or mask_presets[choice]),"Invalid node or FinalMask preset")
        if choice=="off" then
            assert(node.wanted=="mask","No FinalMask assignment to remove")
            p.rules[id]=nil
        else
            assert(node.eligible and not (node.mask and not node.preset),"Unavailable node or custom mask")
            assert(node.wanted~="fragment" and not node.fragment or req.replace==true,"Explicit mode replacement required")
            p.rules[id]=choice
            enabling=true
        end
    end
    if enabling then check_mask_engine() end
end

local function set_fragment(req,p,available)
    assert(type(req.ids)=="table","Invalid Fragment selection")
    local chosen={}
    for i,id in pairs(req.ids) do
        local r=available[id]
        assert(type(i)=="number" and i>=1 and i<=#req.ids and not chosen[id] and r and
            (r.eligible or r.wanted=="fragment"),"Invalid or unavailable selection")
        assert(not (r.mask and not r.preset),"Existing custom mask cannot be replaced")
        assert(not r.mask and r.wanted~="mask" or req.replace==true,"Explicit mode replacement required")
        chosen[id]=true
    end
    assert(type(req.tcp)=="boolean" and type(req.record)=="boolean" and
        (not next(chosen) or req.tcp or req.record),"Choose a fragmentation method")
    assert(type(req.delay)=="string" and #req.delay<=12 and
        (req.delay:match("^%d+ms$") or req.delay:match("^%d+s$")),"Invalid fallback delay")
    p.tcp,p.record,p.delay=req.tcp,req.record,req.delay
    for id,rule in pairs(p.rules) do if rule=="fragment" and not chosen[id] then p.rules[id]=nil end end
    for id in pairs(chosen) do p.rules[id]="fragment" end
end

local function save(raw)
    assert(type(raw)=="string" and #raw<65536,"Invalid selection")
    local req=assert(J.parse(raw),"Invalid selection JSON")
    local mode=req.mode
    assert(mode=="mask" or mode=="fragment","Invalid mode")
    local result,err,uncertain=S.with_lock("podkop",function()
        local changed,why=S.with_lock("tweaker",function()
            local v,p=view()
            assert(v.ready and v.revision==req.revision,"Wrapper or inventory changed; reopen settings")
            local available={}
            for _,r in ipairs(v.rows) do available[r.id]=r end
            if mode=="mask" then set_masks(req,p,available) else set_fragment(req,p,available) end
            local bytes=J.stringify(p)
            assert(type(bytes)=="string" and #bytes<=65536,"Wrapper settings exceed size limit")
            local u=require("luci.model.uci").cursor()
            assert(u:set("podkop-tweaker","settings",option,bytes),"Cannot stage selection")
            assert(u:commit("podkop-tweaker"),"Cannot commit selection")
            assert(equal(settings(require("luci.model.uci").cursor()),p),"Cannot verify saved selection")
            return true
        end)
        assert(changed,why)
        local r=S.restart_service("podkop")
        r.settings_saved=true
        return r
    end)
    return result or {error=err,unknown=uncertain}
end
function M.apply(raw) return guarded(save,raw) end

-- jq preserves empty JSON arrays/objects in untouched upstream fields. Never
-- decode/serialize the entire generated config with Lua's ambiguous {}.
local transform=[[
.outbounds[] |= (($rules[.tag // ""] // "") as $rule |
    if $rule == "fragment" then
        .tls |= (.fragment=$tcp | .record_fragment=$record |
            if $tcp then .fragment_fallback_delay=$delay else del(.fragment_fallback_delay) end)
    elif $presets[$rule] then .finalmask=$presets[$rule]
    else . end)
]]
local function generate(path)
    if not next(settings(require("luci.model.uci").cursor()).rules) then return end
    local rows,p=snapshot(path)
    local rules={}
    for _,r in ipairs(rows) do
        if r.wanted then
            -- A mask already in the fresh Podkop candidate belongs to its
            -- source (raw outbound or subscription), not a previous Apply.
            if not r.eligible or (r.wanted=="mask" and (r.fragment or (r.mask and not r.exact))) or
                (r.wanted=="fragment" and r.mask) then
                io.stderr:write("Outbound wrapper: skipped missing, ambiguous or conflicting selection: ",r.id,"\n")
            else rules[r.tag]=p.rules[r.id] end
        end
    end
    if not next(rules) then return end
    -- The generator owns path; jq output goes to its private candidate, using
    -- the reserved copy as input so no write truncates the source of jq.
    local bytes=assert(S.read_file(path,S.SINGBOX_MAX_SIZE))
    local stage=assert(S.stage_file(path,bytes,{mode="600"}))
    local q=L.shell_escape
    local cmd="jq -e --argjson rules "..q(J.stringify(rules)).." --argjson presets "..q(J.stringify(mask_presets))..
        " --argjson tcp "..tostring(p.tcp).." --argjson record "..tostring(p.record)..
        " --arg delay "..q(p.delay).." "..q(transform).." "..q(stage).." > "..q(path)
    local ok,details=S.exec_checked(cmd)
    assert(S.discard_stage(stage))
    assert(ok,details)
end
if arg and arg[0] and arg[0]:match("/outbound_wrapper%.lua$") then
    if arg[1]=="generate" then generate(assert(arg[2]))
    elseif arg[1]=="install" then local r=M.repair(); assert(r.success,r.error)
    else error("Expected install or generate") end
end
M.inventory=inventory
M.summary=summary
return M
