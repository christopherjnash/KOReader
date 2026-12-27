-- Skip automatic KOReader Progress Sync for Readeck EPUBs only. v1.0.0
-- Remove this file and restart to revert. No settings or queue edits.
local function article(self)
    local path = self.ui and self.ui.document and self.ui.document.file
    if type(path) ~= "string" or not path:lower():match("%.epub$") then return false end
    local ok, dir = pcall(function()
        local file = require("datastorage"):getSettingsDir() .. "/readeck.lua"
        return require("luasettings"):open(file):readSetting("readeck", {}).directory
    end)
    if not ok or type(dir) ~= "string" or dir:sub(1,1) ~= "/" then return false end
    dir = dir:gsub("/+$","")
    return dir ~= "" and path:sub(1,#dir+1) == dir .. "/"
end

local function wrap(plugin, key, manual)
    local original = plugin[key]
    if type(original) ~= "function" then return end
    plugin[key] = function(self, ...)
        if not (manual and select(2, ...) == true) and article(self) then
            -- The first instance can bind its original event handlers before
            -- userpatch receives the plugin class. Rebind those handlers now.
            if key == "onReaderReady" then
                for _, event in ipairs{"onCloseDocument","onPageUpdate","onResume",
                                       "onSuspend","onNetworkConnected","onNetworkDisconnecting"} do
                    if rawget(self,event) and self["_"..event] then
                        self[event] = self["_"..event]
                    end
                end
            end
            if key == "onCloseDocument" or key == "_onCloseDocument" then
                self.onResume, self.onSuspend = nil, nil
            end
            return
        end
        return original(self, ...)
    end
end

require("userpatch").registerPatchPluginFunc("kosync", function(plugin)
    if plugin._readeck_skip_auto then return end
    wrap(plugin,"getProgress",true)
    wrap(plugin,"updateProgress",true)
    wrap(plugin,"onReaderReady")
    -- KOSync binds event methods to instances at initialization or toggle.
    for _, name in ipairs{"onCloseDocument","onPageUpdate","onResume","onSuspend",
                          "onNetworkConnected","onNetworkDisconnecting"} do
        wrap(plugin,name)
        wrap(plugin,"_"..name)
    end
    plugin._readeck_skip_auto = true
end)
