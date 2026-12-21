-- BookOrbit 2.6.1 / SimpleUI 3.1.0. Remove this file and restart to revert.
local UI = require("ui/uimanager")
local log = require("logger")
local function insightPage(c)
    local cols = c._board_geometry and c._board_geometry.cols
    if cols and c.boardPages then
        for i,page in ipairs(c:boardPages(cols)) do
            if page.id == "insights" then return i end
        end
    end
    return 2
end

local function showInsights(c)
    if c.catalog_closed then return end
    if not c:dashboardMode() then c:goDashboard() end
    c.current_context.board_page = insightPage(c)
    c:updateItems(nil, false)
end

local function attach(c)
    if c._sui_bar then return end
    local fm = require("apps/filemanager/filemanager").instance
    local plugin = fm and fm._simpleui_plugin
    if not (plugin and plugin._onTabTap and c.listScreen and c.recalculateListPageDimen
        and c.finishCustomUpdate and c.close_callback) then return end
    local bar = require("screens/sui_bottombar")
    local cfg = require("infra/sui_config")
    local input = require("engines/sui_window").Input
    local group = require("ui/widget/horizontalgroup")
    local geom = require("ui/geometry")
    local screen, recalc, finish = c.listScreen, c.recalculateListPageDimen, c.finishCustomUpdate
    local function build(width)
        local tabs, count = cfg.loadTabConfig(), cfg.getNumTabs()
        local widths = bar.getTabWidths(count, width)
        local row = group:new{ align = "top" }
        for i = 1, count do
            local id = assert(tabs[i])
            local orbit = tostring(cfg.getActionById(id).label):lower():find("bookorbit",1,true) ~= nil
            local stats = id == "stats_calendar"
            local active = (stats and c:dashboardMode() and c:boardPage() == insightPage(c))
                or (orbit and not c:dashboardMode())
            local cell = bar.buildTabCell(id, active, widths[i], cfg.getNavbarMode())
            row[i] = input.tapable(cell, { on_tap = function()
                if c.catalog_closed or c.bulk_running or c.current_context.list_sheet
                    or c:isBulkSelectionActive() then return end
                if c.board_edit then return end
                if stats then return showInsights(c) end
                if orbit then
                    c:loadBooks({}, "All books", false)
                    return
                end
                c.close_callback()
                UI:nextTick(function()
                    if require("apps/filemanager/filemanager").instance == fm then
                        plugin:_onTabTap(id, fm)
                    end
                end)
            end }, geom:new{w=widths[i], h=bar.BAR_H()})
        end
        return row
    end
    local w,h = screen(c)
    local probe = build(w)
    local height = probe:getSize().h
    assert(height > 0 and height < h/3)
    probe:free()
    -- Match server page capacity to the reduced grid as well as its drawing area.
    function c:listScreen()
        local width, full = screen(self)
        return width, full - height
    end
    function c:recalculateListPageDimen()
        recalc(self)
        self.available_height = self.available_height - height
        self.item_dimen.h = self.available_height
    end
    local dashboard = c.recalculateDashboardDimen
    if dashboard then
        function c:recalculateDashboardDimen()
            dashboard(self)
            self.available_height = self.available_height - height
            self.item_dimen.h = self.available_height
        end
    end
    c._sui_bar = true
    function c:finishCustomUpdate(...)
        if self:listMode() or (dashboard and self:dashboardMode()) then
            local ok,row = pcall(build,self.inner_dimen.w)
            if ok then table.insert(self.item_group,row)
            else log.warn("BookOrbit navbar:",row) end
        end
        return finish(self,...)
    end
end

require("userpatch").registerPatchPluginFunc("bookorbit",function(plugin)
    local original = plugin.onBookOrbitOpenDashboard
    if not original or plugin._sui_remote_installed then return end
    plugin._sui_remote_installed = true
    function plugin:onBookOrbitOpenDashboard(...)
        if self.catalog_browser then return original(self,...) end
        local result = original(self,...)
        local c = self.catalog_browser
        if c and c.refreshDashboardOnOpen and c.loadBooks then
            -- The catalog schedules its first refresh for the next UI tick.
            -- Replace only that request. Leave startup and later Home visits alone.
            local refresh = c.refreshDashboardOnOpen
            function c:refreshDashboardOnOpen()
                self.refreshDashboardOnOpen = refresh
                if self.catalog_closed then return end
                local ok,err = pcall(attach,self)
                if not ok then log.warn("BookOrbit SimpleUI integration:",err) end
                self:loadBooks({}, "All books", false)
            end
        end
        return result
    end
end)

-- Only intercept navigation taps. Other SimpleUI stats shortcuts stay native.
require("userpatch").registerPatchPluginFunc("simpleui",function(plugin)
    local tap = plugin._onTabTap
    if not tap or plugin._sui_stats_installed then return end
    plugin._sui_stats_installed = true
    function plugin:_onTabTap(id,fm,...)
        if id ~= "stats_calendar" then return tap(self,id,fm,...) end
        -- Wrapped screens supply their own touch-zone host instead of the FM.
        -- Keep that host intact for the native fallback.
        local live = require("apps/filemanager/filemanager").instance
        local bo = (live and live.bookorbit) or (self.ui and self.ui.bookorbit)
            or (fm and fm.bookorbit)
        if not (bo and bo.browseCatalog and bo.isLoggedIn
            and bo:isLoggedIn()) then return tap(self,id,fm,...) end
        if not bo.catalog_browser then bo:browseCatalog(false) end
        local c = bo.catalog_browser
        if not (c and c.boardPages and c.dashboardMode and c.goDashboard) then
            if not c then return tap(self,id,fm,...) end
            return true
        end
        local ok,err = pcall(attach,c)
        if not ok then log.warn("BookOrbit Insights navbar:",err) end
        showInsights(c)
        return true
    end
end)
