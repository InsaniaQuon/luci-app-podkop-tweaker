package.path="./usr/lib/lua/?.lua;./tests/?.lua;"..package.path
local H = require("pt_harness")
describe("Persistent outbound identity",function()
    local M,p,sec,cfg
    before_each(function()
        H.begin{}
        M=require("podkop-tweaker.outbound_wrapper")
        p={tcp=false,record=true,delay="500ms",rules={["main:A"]="fragment"}}
        sec={main={[".type"]="section",connection_type="proxy",proxy_config_type="urltest",
            urltest_proxy_links={"vless://u@b:443#B","vless://u@a:443#A"}}}
        cfg={outbounds={{tag="main-1-out",type="vless",uuid="u",server="b",server_port=443,tls={enabled=true}},
            {tag="main-2-out",type="vless",uuid="u",server="a",server_port=443,tls={enabled=true,record_fragment=true}}}}
    end)
    after_each(H.finish)
    it("ignores deleted sections on reads and prunes both modes only on valid Apply",function()
        local path="/etc/sing-box/config.json"
        sec.main[".name"]="main"
        sec.settings={[".name"]="settings",[".type"]="settings",config_path=path}
        p.rules["YouTube:A"]="fragment"
        p.rules["YouTube:B"]="mask"
        p.rules["main:B"]="mask"
        p.rules["main:missing"]="mask"
        local original=H.json.stringify(p)
        local u=require("luci.model.uci").cursor()
        local db={outbound_wrapper_v1=original}
        local fail,commits,restarts=false,0,0
        u.get_all=function(_,pkg)
            if pkg=="podkop" then return sec,fail and "Incomplete Podkop read" or nil end
            return db
        end
        u.get=function() return path end
        u.set=function(_,pkg,section,opt,value) db[opt]=value; return true end
        u.commit=function() commits=commits+1; return true end
        H.vfs_write(path,H.json.stringify(cfg))
        local S=require("podkop-tweaker.services")
        S.restart_service=function() restarts=restarts+1; return {success=true} end
        require("podkop-tweaker.outbound_hook").status=function() return true end
        local v=M.status()
        assert.is_nil(v.error)
        assert.equals("ON",v.fragment.state)
        assert.equals(1,v.fragment.selected)
        assert.equals("ERROR",v.mask.state)
        assert.equals(2,v.mask.selected)
        for _,r in ipairs(v.rows) do assert.equals("main",r.section) end
        assert.equals(original,db.outbound_wrapper_v1)
        local req=H.json.stringify({mode="fragment",ids={"main:A"},revision=v.revision,tcp=false,record=true,delay="500ms"})
        fail=true
        assert.is_truthy(M.status().error)
        assert.is_truthy(M.apply(req).error)
        assert.equals(original,db.outbound_wrapper_v1)
        assert.equals(0,commits)
        assert.equals(0,restarts)
        fail=false
        local result=M.apply(req)
        assert.is_true(result.success,result.error)
        assert.same({["main:A"]="fragment",["main:B"]="podkop-engine",["main:missing"]="podkop-engine"},
            H.json.parse(db.outbound_wrapper_v1).rules)
        assert.equals(1,commits)
        assert.equals(1,restarts)
    end)
    it("resolves by section and link identity after slot reorder",function()
        local r=M.inventory(cfg,sec,p)
        assert.is_nil(r[1].wanted)
        assert.equals("main-2-out",r[2].tag)
        assert.equals("fragment",r[2].wanted)
        assert.equals("ON",M.summary(r,p,"fragment",true).state)
        cfg.outbounds[2].server="different"
        r=M.inventory(cfg,sec,p)
        assert.is_false(r[2].eligible)
        assert.equals("ERROR",M.summary(r,p,"fragment",true).state)
    end)
    it("never sends a missing or ambiguous selection to the remaining slot",function()
        sec.main.urltest_proxy_links[2]=nil
        local r=M.inventory(cfg,sec,p)
        assert.equals("ERROR",M.summary(r,p,"fragment",true).state)
        assert.is_true(r[1].missing)
        sec.main.urltest_proxy_links={"vless://u@b:443#A","vless://u@a:443#A"}
        for _,node in ipairs(M.inventory(cfg,sec,p)) do assert.is_false(node.eligible) end
    end)
    it("observes temporary config without adopting it",function()
        p.rules={}
        cfg.outbounds[1].finalmask={tcp={{type="fragment",packets="tlshello",length="11-24",delay="0"},
            {type="fragment",packets="1-1",length="100-200",max_split="2"}}}
        local r=M.inventory(cfg,sec,p)
        local summary=M.summary(r,p,"mask",true)
        assert.equals("Temporary",summary.state)
        assert.equals(1,summary.temporary)
        cfg.outbounds[1].finalmask.tcp[1].packets="1-2"
        assert.equals("ERROR",M.summary(M.inventory(cfg,sec,p),p,"mask",true).state)
    end)
    it("enables only named r30 presets, preserves the wire order and can disable on r29",function()
        local path="/etc/sing-box/config.json"
        sec.main[".name"]="main"
        sec.settings={[".name"]="settings",[".type"]="settings",config_path=path}
        H.vfs_write(path,H.json.stringify(cfg))
        p.mask_preset="tlshello-6-98" -- delivered shared-preset format
        p.rules["main:B"]="mask"
        local original=H.json.stringify(p)
        local saved={outbound_wrapper_v1=original}
        local u=require("luci.model.uci").cursor()
        u.get_all=function(_,pkg) return pkg=="podkop" and sec or saved end
        u.get=function() return path end
        local commits,restarts,checks=0,0,0
        u.set=function(_,pkg,section,key,value) saved[key]=value; return true end
        u.commit=function() commits=commits+1; return true end
        require("podkop-tweaker.outbound_hook").status=function() return true end
        local S=require("podkop-tweaker.services")
        local version,feature="1.14.4-pdk-r29","dialer.finalmask"
        S.exec_bounded=function(cmd)
            assert.equals("sing-box version",cmd)
            checks=checks+1
            return true,"sing-box version "..version.."\nFeatures: tools.decode-link,"..feature.."\n"
        end
        S.restart_service=function() restarts=restarts+1; return {success=true} end
        local function apply(changes,replace,revision)
            return M.apply(H.json.stringify({mode="mask",changes=changes,replace=replace,revision=revision or M.status().revision}))
        end
        local initial=M.status()
        assert.equals("tlshello-6-98",initial.rows[1].saved_preset)
        -- Native luci.jsonc emits null at every second reference to a table.
        local seen={}
        local function check_tree(node)
            if type(node)~="table" then return end
            assert.is_nil(seen[node],"Shared table in policy response")
            seen[node]=true
            for _,child in pairs(node) do check_tree(child) end
        end
        check_tree(initial)
        assert.equals(original,saved.outbound_wrapper_v1)
        assert.matches("1.14.6%-r30",apply({["main:B"]="tlshello-0-len"}).error)
        version="unknown"
        assert.is_truthy(apply({["main:B"]="tlshello-6-98"}).error)
        version,feature="1.14.6-pdk-r30","dialer.finalmask-other"
        assert.is_truthy(apply({["main:B"]="tlshello-6-98"}).error)
        feature="dialer.finalmask"
        assert.is_truthy(apply({["main:B"]="custom"}).error)
        assert.is_truthy(apply({["main:A"]="podkop-engine"}).error)
        assert.is_truthy(M.apply(H.json.stringify({mode="mask",ids={},revision=M.status().revision})).error)
        assert.equals(original,saved.outbound_wrapper_v1)
        assert.equals(0,commits)
        assert.equals(0,restarts)

        -- Use the actual generator CLI entry point with a VFS candidate. Read
        -- the JSON passed to jq; it must be the same preset shown in status.
        local generator=assert(loadfile("./usr/lib/lua/podkop-tweaker/outbound_wrapper.lua"))
        setfenv(generator,setmetatable({arg={[0]="/test/outbound_wrapper.lua","generate",path}},{__index=_G}))
        local checked=S.exec_checked
        local catalog,rule_tags
        S.exec_checked=function(cmd,...)
            if cmd:match("^jq ") then
                catalog=H.json.parse(assert(cmd:match("%-%-argjson presets '([^']+)'")))
                rule_tags=H.json.parse(assert(cmd:match("%-%-argjson rules '([^']+)'")))
                return true,""
            end
            return checked(cmd,...)
        end
        for _,name in ipairs({"podkop-engine","tlshello-0-len","tlshello-6-98"}) do
            assert.is_true(apply({["main:B"]=name}).success)
            assert.equals("fragment",H.json.parse(saved.outbound_wrapper_v1).rules["main:A"])
            local before=checks
            cfg.outbounds[1].finalmask=nil -- fresh Podkop candidate, not the previous live file
            H.vfs_write(path,H.json.stringify(cfg))
            catalog=nil
            generator()
            assert.equals(before,checks)
            local v=M.status()
            assert.equals(name,v.rows[1].saved_preset)
            assert.equals(name,rule_tags["main-1-out"])
            local generated=catalog[rule_tags["main-1-out"]]
            assert.same(v.mask_presets[name],generated)
            assert.equals("tlshello",generated.tcp[1].packets)
            assert.equals("1-1",generated.tcp[2].packets)
            if name=="podkop-engine" then
                assert.equals("11-24",generated.tcp[1].length)
                assert.equals("100-200",generated.tcp[2].length)
            else
                assert.same(name=="tlshello-0-len" and {"0","104","1"} or {"6","98","1"},generated.tcp[1].lengths)
                assert.same({"0"},generated.tcp[1].delays)
                assert.equals("0",generated.tcp[1].max_split)
                assert.same({"114","1"},generated.tcp[2].lengths)
                assert.same({"1"},generated.tcp[2].delays)
                assert.equals("11",generated.tcp[2].max_split)
                generated.tcp[2].max_split=11 -- equivalent literal from a manual config
            end
            cfg.outbounds[1].finalmask=generated
            H.vfs_write(path,H.json.stringify(cfg))
            assert.equals(name,M.status().rows[1].preset)
            assert.equals("ON",M.status().mask.state)
        end
        -- A conflicting preset already supplied by the node is not overwritten.
        cfg.outbounds[1].finalmask=M.status().mask_presets["tlshello-0-len"]
        H.vfs_write(path,H.json.stringify(cfg))
        generator()
        assert.is_nil(rule_tags["main-1-out"])
        assert.equals("ERROR",M.status().mask.state)
        cfg.outbounds[1].finalmask={tcp={{type="other"}}}
        H.vfs_write(path,H.json.stringify(cfg))
        assert.is_truthy(apply({["main:B"]="podkop-engine"}).error)
        generator()
        assert.is_nil(rule_tags["main-1-out"])
        -- Explicitly replace A's Fragment rule while leaving B's preset alone.
        assert.is_true(apply({["main:A"]="podkop-engine"},true).success)
        cfg.outbounds[1].finalmask=nil
        cfg.outbounds[2].tls.record_fragment=nil
        H.vfs_write(path,H.json.stringify(cfg))
        generator()
        assert.same({["main-2-out"]="podkop-engine",["main-1-out"]="tlshello-6-98"},rule_tags)
        for _,o in ipairs(cfg.outbounds) do o.finalmask=catalog[rule_tags[o.tag]] end
        H.vfs_write(path,H.json.stringify(cfg))
        local v=M.status()
        assert.same({state="ON",temporary=0,applied=2,selected=2},v.mask)
        assert.is_true(apply({["main:B"]="tlshello-0-len"}).success)
        assert.is_truthy(apply({["main:A"]="off"},false,v.revision).error)
        assert.equals(1,M.status().mask.applied)
        version="1.14.4-pdk-r29"
        local before=checks
        assert.is_true(apply({["main:B"]="off"}).success)
        assert.equals(before,checks)
        assert.equals(6,commits)
        assert.equals(commits,restarts)
        assert.same({["main:A"]="podkop-engine"},H.json.parse(saved.outbound_wrapper_v1).rules)
        assert.equals(1,M.status().mask.temporary)
        cfg.outbounds[1].finalmask=nil
        H.vfs_write(path,H.json.stringify(cfg))
        generator()
        assert.is_nil(rule_tags["main-1-out"])
        assert.equals("ON",M.status().mask.state)
    end)
end)
