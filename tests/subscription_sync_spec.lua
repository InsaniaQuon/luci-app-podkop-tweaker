package.path="./usr/lib/lua/?.lua;./tests/?.lua;"..package.path
local H=require("pt_harness")
local cfg="/etc/config/podkop"
local state="/etc/config/podkop-tweaker-subs.json"
local boot="/proc/sys/kernel/random/boot_id"
local a="vless://a@one.test:443?type=tcp#Koga"
local b="vless://b@two.test:443#Corrino"
local c="vless://c@three.test:443#Peer"
local raw="config settings 'settings'\n"
local function section(links,name)
    local s="config section '"..(name or "main").."'\n option connection_type 'proxy'\n option proxy_config_type 'urltest'\n"
    for _,link in ipairs(links) do s=s.." list urltest_proxy_links '"..link.."'\n" end
    return s
end
local function file(links)
    H.vfs_write(cfg,raw..(links and section(links) or ""))
end
local function read() return assert(require("pt-subs-lib").read_subs(state)) end
describe("confirmed subscription deletion sync",function()
    local sync,pending,settled,previous_util
    local running,boot_code,starts,enables
    before_each(function()
        running,boot_code,starts,enables=false,1,0,0
        H.begin({popen=function(cmd)
            if cmd:find("export podkop",1,true) then return "package podkop\n"..H.vfs_read(cfg).."\nPT_EXIT:0\n" end
            if cmd:find("test ! -L /etc/init.d/pt-subscription-sync",1,true) then return "\nPT_EXIT:0\n" end
            if cmd:find("service list",1,true) then
                return (running and '{"pt-subscription-sync":{"instances":{"instance1":{"running":true}}}}' or '{}').."\nPT_EXIT:0\n"
            end
            if cmd:find("if test -L /etc/rc.d/S98pt-subscription-sync",1,true) then return "\nPT_EXIT:"..boot_code.."\n" end
            if cmd:find("/etc/init.d/pt-subscription-sync enable",1,true) then
                enables,boot_code=enables+1,0
                return "\nPT_EXIT:0\n"
            end
            if cmd:find("/etc/init.d/pt-subscription-sync start",1,true) then
                starts,running=starts+1,true
                return "\nPT_EXIT:0\n"
            end
        end,uci={["podkop-tweaker"]={H.sec("settings","settings",{outbound_wrapper_v1=
            '{"rules":{"main:Koga":"podkop-engine","main:Peer":"tlshello-6-98"}}'})},
            podkop={H.sec("settings","settings",{})}}})
        H.vfs_write(boot,"11111111-2222-3333-4444-555555555555\n")
        H.vfs_write(state,'{"version":1,"main":[{"subscription_url":"https://s","proxy_name":"Koga"},'..
            '{"subscription_url":"https://s","proxy_name":"Corrino"},{"subscription_url":"https://s","proxy_name":"Peer"},'..
            '{"subscription_url":"https://s","proxy_name":"Already-gone"}],"extra":"keep"}')
        file({a,b,c})
        sync=require("podkop-tweaker.subscription_sync")
        previous_util=package.loaded["luci.util"]
        settled=sync.settled
        local n=0
        require("pt-subs-lib").new_operation_id=function() n=n+1;return string.format("%032x",n) end
        pending=false
        sync.settled=function() return not pending end
    end)
    after_each(function() package.loaded["luci.util"]=previous_util;H.finish() end)
    it("requires checked LuCI rollback metadata and actual rpcd snapshot removal",function()
        local marker={}
        package.loaded["luci.util"]={ubus=function() return {values={rollback=marker}} end}
        assert.is_true(settled())
        marker={token="token",session="session",timeout=os.time()+100}
        assert.is_false(settled())
        marker.timeout=1
        H.vfs_write("/var/run/rpcd/snapshot-files/podkop","snapshot")
        assert.is_false(settled())
        assert(os.remove("/var/run/rpcd/snapshot-files/podkop"))
        assert.is_true(settled())
        marker={timeout=1}
        assert.has_error(settled)
        package.loaded["luci.util"].ubus=function() return nil,5 end
        assert.has_error(settled)
    end)
    it("seeds only, then removes only the proven deletion across rename, transport change and reorder",function()
        assert.equal(0,sync.run().removed)
        local before=read()
        file({c,"vless://a@one.test:443?type=xhttp#Koga-renamed"})
        assert.equal(1,sync.run().removed)
        local after=read()
        assert.is_falsy(after.main[2])
        assert.same(before.main[1],after.main[1])
        assert.same(before.main[3],after.main[3])
        assert.same(before[".wrapper_aliases"],after[".wrapper_aliases"])
        assert.equal(before.main[1].binding_id,after[".wrapper_aliases"]["main:Koga"])
        assert.equal("Already-gone",after.main[4].proxy_name)
        assert.equal("keep",after.extra)
        local unchanged=H.vfs_read(state)
        assert.equal(0,sync.run().removed)
        assert.equal(unchanged,H.vfs_read(state))
    end)
    it("handles the last node and removal of the complete section; orphan Detach still works",function()
        sync.run();file({a})
        assert.equal(2,sync.run().removed)
        file(nil)
        assert.equal(1,sync.run().removed)
        local api=require("podkop-tweaker.api_subs")
        local view=api.subscription_state()
        assert.equal(0,view.sections[1].slot_count)
        local orphan=view.sections[1].unresolved[1]
        assert.equal("Already-gone",orphan.name)
        assert.is_true(api.subscription_detach("main",orphan.index,{url=orphan.url,name=orphan.name,binding=""},true).success)
        assert.equal(0,api.subscription_state().section_count)
    end)
    it("keeps ambiguous replacements unresolved, also on the next ordinary restart",function()
        sync.run()
        file({a,c,"vless://different@two.test:443#Corrino"})
        assert.equal(0,sync.run().removed)
        assert.equal(0,sync.run().removed)
        assert.equal("Corrino",read().main[2].proxy_name)
    end)
    it("retains associations on a switch to custom outbound JSON",function()
        sync.run()
        H.vfs_write(cfg,raw.."config section 'main'\n option connection_type 'proxy'\n"..
            " option proxy_config_type 'outbound'\n option outbound_json '{}'\n")
        assert.equal(0,sync.run().removed)
        assert.equal(0,sync.run().removed)
        assert.is_table(read().main[2])
    end)
    it("does not mistake a cross-section move or fallback move for deletion",function()
        sync.run()
        H.vfs_write(cfg,raw..section({a}).." list urltest_fallback_links '"..b.."'\n"..section({c},"other"))
        assert.equal(0,sync.run().removed)
        assert.is_table(read().main[2])
        assert.is_table(read().main[3])
    end)
    it("does not detach a node hidden by a Podkop mode switch while its link is still stored",function()
        sync.run()
        H.vfs_write(cfg,raw..section({a,b,c}):gsub("connection_type 'proxy'","connection_type 'vpn'"))
        assert.equal(0,sync.run().removed)
        assert.is_table(read().main[2])
    end)
    it("registers during pending Apply, seeds when settled and leaves a running service alone",function()
        local init="/etc/init.d/pt-subscription-sync"
        H.vfs_write(init,"admin-owned script")
        local before=H.vfs_read(state)
        assert.is_string(sync.enable().error)
        assert.equal(before,H.vfs_read(state))
        assert.equal("admin-owned script",H.vfs_read(init))
        assert(os.remove(init))
        pending=true
        assert.is_true(sync.enable().success)
        assert.matches("procd_set_param command",H.vfs_read(init),1,true)
        assert.is_true(sync.run(true).pending)
        assert.equal(before,H.vfs_read(state))
        pending=false
        assert.equal(0,sync.run(true).removed)
        assert.is_true(sync.enable().success)
        assert.equal(1,starts)
        assert.equal(1,enables)
        assert.equal("Already-gone",read().main[4].proxy_name)
        boot_code=1
        assert.is_true(sync.enable().success)
        assert.equal(1,starts)
        assert.equal(2,enables)
    end)
    it("does not overwrite a conflicting boot entry or register over a live service",function()
        boot_code=2
        assert.is_string(sync.enable().error)
        boot_code,running=1,true
        assert.is_string(sync.enable().error)
        assert.is_nil(H.vfs_read("/etc/init.d/pt-subscription-sync"))
        assert.equal(0,starts)
        assert.equal(0,enables)
    end)
    it("never acts on a pending Apply, even if it rolls back during the final check",function()
        sync.run()
        local original=H.vfs_read(state)
        pending=true;file({a,c})
        assert.is_true(sync.run().pending)
        assert.equal(original,H.vfs_read(state))
        local checks=0
        sync.settled=function()
            checks=checks+1
            if checks==2 then file({a,b,c}) end
            return true
        end
        assert.is_true(sync.run().pending)
        assert.equal(original,H.vfs_read(state))
        assert.equal(0,sync.run().removed)
        assert.equal(original,H.vfs_read(state))
    end)
    it("does not turn a failed read, new boot, or concurrent record replacement into deletion",function()
        sync.run()
        local original=H.vfs_read(state)
        H.vfs_write(cfg,"partial")
        assert.has_error(function() sync.run() end)
        assert.equal(original,H.vfs_read(state))
        file({a,c})
        local checks=0
        local B=require("pt-subs-lib")
        local stage=B.stage_subs
        B.stage_subs=function(...)
            checks=checks+1
            local replacement=original:gsub('"Corrino"','"Different"')
            H.vfs_write(state,replacement)
            return stage(...)
        end
        assert.is_true(sync.run().pending)
        assert.equal(1,checks)
        assert.equal("Different",read().main[2].proxy_name)
        B.stage_subs=stage
        H.vfs_write(boot,"22222222-2222-3333-4444-555555555555\n")
        assert.equal(0,sync.run().removed)
        assert.is_table(read().main[2])
    end)
    it("an in-flight subscription fetch cannot resurrect a removed binding or use the neighbor's slot",function()
        sync.run()
        local S=require("podkop-tweaker.services")
        local B=require("pt-subs-lib")
        local u=H.state().uci.podkop
        u[2]=H.sec("main","section",{connection_type="proxy",proxy_config_type="urltest",urltest_proxy_links={a,b,c}})
        local entry=read().main[2]
        require("podkop-tweaker.net").fetch=function()
            file({c,a});u[2].urltest_proxy_links={c,a}
            assert.equal(1,sync.run().removed)
            return b
        end
        local result=B.update_all_subscriptions(state,S.UPDATE_LOG_FILE,25,"manual",
            {section="main",binding=entry.binding_id,name="Corrino",link=b,url=entry.subscription_url})
        assert.equal(1,result.skipped)
        assert.equal(0,result.updated)
        assert.is_falsy(read().main[2])
        assert.equal(raw..section({c,a}),H.vfs_read(cfg))
    end)
end)
