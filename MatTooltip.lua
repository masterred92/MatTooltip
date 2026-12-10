-- Mat Tooltip: price + verdict for crafting mats (every Trade Goods item). Read-only: no automation, no network.
local ADDON, ns = ...
local C, Core = ns.Compat, ns.Core
local L = Core.L

local CLASS_TRADEGOODS = 7 -- Trade Goods: leather, herbs, cloth, metal and stone, elemental, enchanting...
local SCHEMA = 1
local PROVIDER_FORMAT = 1

local DEFAULTS = { enabled = true, ahCut = 0.05, sellMargin = 1.10, staleDays = 3, bagnon = true }
-- Seeded never-vendor mats (IDs checked against auctionhouse.fyi Forever item data, build 1.60.1.70009).
-- Users override per item in db.neverVendor ([id] = true / false); new seeds reach old users.
local SEED_NEVER = { [249427] = true, [249399] = true } -- Pristine Leather, Frilled Lichen

local db, settings
local M = {}
KennyMatTooltip = M

local migrations = {
  -- schema 0 -> 1: v0.1.0 kept everything flat in MatTooltipDB.
  [1] = function(old)
    local new = { settings = {}, neverVendor = {}, prices = old.prices or {} }
    for k, def in pairs(DEFAULTS) do
      if old[k] ~= nil and old[k] ~= def then new.settings[k] = old[k] end
    end
    for id, v in pairs(old.neverVendor or {}) do
      if v and not SEED_NEVER[id] then new.neverVendor[id] = true end
    end
    return new
  end,
}

function M.IsNeverVendor(itemID)
  local o = db and db.neverVendor[itemID]
  if o ~= nil then return o end
  return SEED_NEVER[itemID] == true
end

local function isMat(itemID)
  local classID = C.GetItemClass(itemID)
  return classID == CLASS_TRADEGOODS
end
M.IsMat = isMat

local capitals = {
  ["Stormwind City"] = "Alliance", Stormwind = "Alliance", Ironforge = "Alliance", Darnassus = "Alliance",
  ["The Exodar"] = "Alliance", Orgrimmar = "Horde", ["Thunder Bluff"] = "Horde",
  Undercity = "Horde", ["Silvermoon City"] = "Horde",
}

-- WoW: Forever returns "" for every realm name since Nov 19, 2026: a plain "" is a valid realm ("/Horde"); secret is not.
local function scope()
  local realm = GetRealmName and C.Safe(GetRealmName())
  local faction = UnitFactionGroup and C.Safe(UnitFactionGroup("player"))
  if type(realm) == "string" and (faction == "Alliance" or faction == "Horde") then
    return realm .. "/" .. faction, faction
  end
end

local function atFactionHouse()
  local key, faction = scope()
  if not key then return false end
  local zone = C.GetZone()
  local neutral = _G.KennyNeutralFlip
  if neutral and neutral.CurrentKind then
    local kind = neutral.CurrentKind()
    if kind and kind ~= faction then return false end
  end
  return capitals[zone] == faction
end

local function ownPrice(itemID)
  local key = scope()
  local bucket = db and key and db.marketPrices[key]
  return bucket and bucket[itemID]
end

local function usable(r)
  local p = type(r) == "table" and C.SafeNumber(r.p)
  return p and p > 0 and p < math.huge
end

function M.GetPriceRecord(itemID)
  local own = ownPrice(itemID)
  local shared
  if KennyPriceLog and type(KennyPriceLog.GetTrustedPrice) == "function" then
    shared = KennyPriceLog.GetTrustedPrice(itemID, "faction", settings.staleDays * 86400)
  end
  if not shared then shared = ns.Hub.GetPrice(itemID, ADDON) end
  if usable(shared) and shared.market == "faction" then
    local stamp = C.SafeNumber(shared.t)
    if stamp and stamp > 0 and stamp <= C.Now() and
      (not usable(own) or stamp >= (C.SafeNumber(own.t) or 0)) then return shared end
  end
  if usable(own) then return own end
  if usable(shared) then return shared end
  local legacy = db and db.prices[itemID]
  if usable(legacy) then return {p = legacy.p, t = legacy.t, market = "legacy", src = "legacy scan"} end
  local api = type(Auctionator) == "table" and Auctionator.API and Auctionator.API.v1
  if api and api.GetAuctionPriceByItemID then
    local ok, price = pcall(api.GetAuctionPriceByItemID, "MatTooltip", itemID)
    price = ok and C.SafeNumber(price)
    if price and price > 0 then return { p = price, t = 0, src = "Auctionator" } end
  end
end
-- Our own store is only needed when PriceLog isn't there to keep the prices.
local function priceLogKeepsPrices() return ns.Hub.prices.PriceLog ~= nil end

-- Pure decision logic.
function M.Verdict(_, vendor, rec, now, cfg, never)
  local ah = rec and C.SafeNumber(rec.p)
  if ah and not (ah > 0 and ah < math.huge) then ah = nil end
  local stamp = rec and C.SafeNumber(rec.t)
  local ageUnknown = rec and (not stamp or stamp <= 0 or stamp > now)
  local stale = rec and not ageUnknown and (now - stamp) > cfg.staleDays * 86400
  if not ah then
    return "HOLD", (never or not vendor or vendor == 0) and "no AH scan yet" or "scan the AH first"
  end
  local warning = stale and "price is old" or (ageUnknown and "price age unknown" or nil) or (rec and rec.market == "legacy" and "legacy market unclassified" or nil)
  if rec.market ~= "faction" then return "HOLD", warning or "market unconfirmed" end
  local net = ah * (1 - cfg.ahCut)
  if never or not vendor or vendor == 0 or net >= vendor * cfg.sellMargin then
    return "SELL ON AH", warning
  end
  -- Vendoring is irreversible: never recommend it on an outdated or undated AH comparison.
  if warning then return "HOLD", warning end
  return "VENDOR", nil
end

-- Conditional opportunity cost for selling to a vendor instead of listing once.
function M.SaleComparison(vendor, rec, now, cfg)
  if not rec or rec.market ~= "faction" then return nil end
  local price = rec and C.SafeNumber(rec.p)
  local t = rec and C.SafeNumber(rec.t)
  vendor = C.SafeNumber(vendor)
  if not (vendor and vendor > 0 and price and price > 0 and price < math.huge and t and t > 0 and t <= now
      and now - t <= cfg.staleDays * 86400 and cfg.ahCut >= 0 and cfg.ahCut < 1) then return nil end
  local net = math.floor(price * (1 - cfg.ahCut))
  return { net = net, difference = net - vendor, breakEven = math.ceil(vendor / (1 - cfg.ahCut)) }
end

-- Verdict for one item without a tooltip (Bagnon overlay, LDB): nil if it isn't a trade good.
function M.ItemVerdict(itemID)
  if not (db and settings and itemID) or not isMat(itemID) then return nil end
  local info = C.GetItemInfo(itemID)
  local rec = M.GetPriceRecord(itemID)
  return M.Verdict(itemID, info and info.sellPrice, rec, C.Now(), settings, M.IsNeverVendor(itemID)), rec, info
end
function M.Settings() return settings end
-- For our other addons: our own scan prices (used only when PriceLog isn't installed) and the verdict per mat.
ns.Hub.RegisterPrices(ADDON, ownPrice)
ns.Hub.Provide("verdict", ADDON, function(itemID) return (M.ItemVerdict(itemID)) end)

-- Tooltip providers (plugin API): getLine(itemID) -> text or nil.
local providers = Core.NewRegistry("provider", PROVIDER_FORMAT, { "getLine" })
function M.RegisterProvider(spec) return providers.Register(spec) end

local COLORS = { ["SELL ON AH"] = "|cff33ff33", VENDOR = "|cffffd100", HOLD = "|cff66ccff" }

-- Appends lines only; never clears or rewrites other addons' tooltip lines.
local function addLines(tooltip, itemID)
  if isMat(itemID) then
    local info = C.GetItemInfo(itemID)
    local vendor = info and info.sellPrice
    local rec = M.GetPriceRecord(itemID)
    local never = M.IsNeverVendor(itemID)
    local v, why = M.Verdict(itemID, vendor, rec, C.Now(), settings, never)
    -- Skip the AH price if another of our addons (NeutralFlip) already showed it in this tooltip.
    if not tooltip.Claim or tooltip.Claim("price.auction") then
      local src = rec and (rec.src or rec.source) -- PriceLog's fallback names its source "source"
      tooltip:AddDoubleLine(src and ("AH (" .. src .. ")") or "AH (your scan)", C.Money(rec and rec.p), 0.8, 0.8, 0.8, 1, 1, 1)
    end
    tooltip:AddDoubleLine("Vendor", C.Money(vendor), 0.8, 0.8, 0.8, 1, 1, 1)
    local comparison = M.SaleComparison(vendor, rec, C.Now(), settings)
    if comparison and IsShiftKeyDown and IsShiftKeyDown() then
      tooltip:AddLine("AH break-even vs vendor: " .. C.Money(comparison.breakEven) .. " per item", 0.6, 0.8, 0.8)
      tooltip:AddLine(("If sold: %s%s vs vendor (excludes lost deposits)"):format(
        comparison.difference < 0 and "-" or "+", C.Money(math.abs(comparison.difference))), 0.6, 0.6, 0.6, true)
    end
    if IsShiftKeyDown and IsShiftKeyDown() then
      local deb = _G.KennyDwarfExplorersBible
      if type(deb) == "table" and type(deb.CraftAlternative) == "function" then
        local ok, option = pcall(deb.CraftAlternative, itemID)
        local extra = ok and type(option) == "table" and C.SafeNumber(option.extra)
        local name = extra and C.Safe(option.name)
        if extra and extra > 0 and extra < math.huge and type(name) == "string" then
          tooltip:AddLine("Craft option: " .. name .. " +" .. C.Money(extra) .. " vs selling raw inputs / craft (estimated)", 0.6, 0.8, 0.8, true)
        end
      end
    end
    if never then tooltip:AddLine("|cffff4040NEVER VENDOR|r (scarce)") end
    tooltip:AddLine(COLORS[v] .. v .. "|r" .. (why and (" |cff999999(" .. why .. ")|r") or ""))
    local trend = ns.Hub.Ask("trend", itemID) -- from PriceLog, when it has a week of prices
    if trend then tooltip:AddLine(("|cff999999%s: %s (%+.0f%%)|r"):format(L["7-day trend"], trend.label, trend.change * 100)) end
  end
  for _, p in ipairs(providers.list) do
    local text = providers.Call(p, "getLine", itemID)
    if type(text) == "string" and text ~= "" then tooltip:AddLine(text) end
  end
end

local function OnItemTooltip(tooltip, data)
  if not db or not settings.enabled or not data then return end
  local itemID = C.SafeNumber(data.id)
  if not itemID then return end
  Core.SafeCall("tooltip", addLines, tooltip, itemID)
end

-- AH scan: started only by you via /mattip scan at an open AH; processed in chunks, out of combat.
local ahOpen, scanning, scanToken = false, false, 0
local function ProcessScan(token, key)
  local n = C.AHNumReplicate()
  local best, i, now = {}, 0, C.Now()
  local safeStep
  local function step()
    if token ~= scanToken or not ahOpen then return end
    if scope() ~= key or not atFactionHouse() then scanning = false; return end
    if C.InCombat() then C_Timer.After(1, safeStep) return end
    local stop = math.min(i + 500, n)
    while i < stop do
      local itemID, _, count, buyout = C.AHReplicateRow(i)
      if itemID and isMat(itemID) then
        local unit = math.floor(buyout / count)
        local b = best[itemID]
        if not b then best[itemID] = { p = unit, t = now, n = count }
        else b.n = b.n + count; if unit < b.p then b.p = unit end end
      end
      i = i + 1
    end
    if i < n then C_Timer.After(0, safeStep) return end
    local k = 0
    if priceLogKeepsPrices() then
      scanning = false -- PriceLog reports the scan; no second chat line
      return
    end
    local target = db.marketPrices[key] or {}
    db.marketPrices[key] = target
    for id, r in pairs(best) do r.market = "faction"; target[id] = r; k = k + 1 end
    scanning = false
    Core.Print("saved prices for " .. k .. " mats.")
  end
  -- An error mid-scan must not leave "scanning" stuck on (every later AH update would re-run the scan).
  safeStep = function() if not Core.SafeCall("scan", step) then scanning = false end end
  safeStep()
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("AUCTION_HOUSE_SHOW")
f:RegisterEvent("AUCTION_HOUSE_CLOSED")
f:RegisterEvent("REPLICATE_ITEM_LIST_UPDATE")
f:SetScript("OnEvent", function(_, event, arg1)
  if event == "ADDON_LOADED" and arg1 == ADDON then
    local src = KennyMatTooltipDB
    if src == nil and MatTooltipDB ~= nil then src = MatTooltipDB end -- v0.1.0 data
    local ok
    db, ok = Core.Migrate(src, migrations, SCHEMA)
    db.neverVendor, db.prices = db.neverVendor or {}, db.prices or {}
    db.marketPrices = db.marketPrices or {}
    KennyMatTooltipDB = db
    if ok then MatTooltipDB = nil end
    settings = Core.Settings(db.settings, DEFAULTS)
    ns.Hub.AddTooltip(ADDON, 30, function(tt, _, data) OnItemTooltip(tt, data) end) -- after prices, in our shared block
  elseif event == "AUCTION_HOUSE_SHOW" then ahOpen, scanning, scanToken = true, false, scanToken + 1
  elseif event == "AUCTION_HOUSE_CLOSED" then ahOpen, scanning, scanToken = false, false, scanToken + 1
  elseif event == "REPLICATE_ITEM_LIST_UPDATE" and ahOpen and atFactionHouse() and (scanning or (ns.Hub.ScanActive() and not priceLogKeepsPrices())) then
    scanning = true -- a scan another of our addons started feeds us too
    -- Fires repeatedly while item info streams in: process once, 2s after the last update.
    scanToken = scanToken + 1
    local token, key = scanToken, scope()
    C_Timer.After(2, function() if token == scanToken and scanning then ProcessScan(token, key) end end)
  end
end)

local function parseID(arg)
  return tonumber(arg) or tonumber((arg or ""):match("item:(%d+)"))
end

Core.Setup({ cmd = "/mattip",
  required = { "C_AuctionHouse.ReplicateItems", "C_AuctionHouse.GetNumReplicateItems", "C_AuctionHouse.GetReplicateItemInfo",
    "C_AuctionHouse.IsThrottledMessageSystemReady", "C_Item.GetItemInfo", "C_Item.GetItemInfoInstant", "TooltipDataProcessor.AddTooltipPostCall" },
  optional = { "KennyPriceLog", "Auctionator.API.v1.GetAuctionPriceByItemID", "LibStub", "Bagnon" },
  db = function() return db end,
  firstRun = { L["Welcome! Crafting mats now show an AH price and a SELL ON AH / VENDOR / HOLD verdict. /mattip for commands."] }, -- one line on first install only
  debugLines = function()
    local n = 0
    for _ in pairs(db and db.marketPrices[scope()] or {}) do n = n + 1 end
    return { ("%s: %d (%s)"):format(L["own prices stored"], n, priceLogKeepsPrices() and L["PriceLog keeps prices"] or L["no PriceLog"]) }
  end })

SLASH_KENNYMATTOOLTIP1 = "/mattip"
SLASH_KENNYMATTOOLTIP2 = "/kmt"
SlashCmdList.KENNYMATTOOLTIP = function(msg)
  if not db then return end
  local cmd, arg = (msg or ""):match("^(%S*)%s*(.-)$")
  cmd = cmd:lower()
  if cmd == "scan" then
    if not ahOpen then Core.Print("open the auction house first.") return end
    if C.InCombat() then Core.Print("not in combat.") return end
    if not atFactionHouse() then Core.Print("open a recognized faction auction house to scan.") return end
    if not C.AHReady() then Core.Print("AH busy, try again shortly.") return end
    local mine, by, left = ns.Hub.ClaimScan(ADDON)
    if not mine then Core.Print(("%s %s; %s %d min. %s"):format(L["a full scan was already started by"], by or "?", L["next one in"], math.ceil(left / 60), L["Its results are recorded here too."])) return end
    scanning = true
    C.AHReplicate()
    Core.Print("full scan requested (Blizzard allows about one every 15 minutes).")
  elseif cmd == "never" or cmd == "unnever" then
    local id = parseID(arg)
    if not id then Core.Print("usage: /mattip never <itemID or link>") return end
    local want = (cmd == "never")
    if want == (SEED_NEVER[id] == true) then db.neverVendor[id] = nil else db.neverVendor[id] = want end
    Core.Print(id .. (want and " added to" or " removed from") .. " never-vendor list.")
  elseif cmd == "margin" then
    local v = tonumber(arg)
    if not v or v < 0.5 or v > 10 then Core.Print("usage: /mattip margin <0.5 to 10> (1.10 = AH must beat vendor by 10%). Now " .. settings.sellMargin) return end
    settings.sellMargin = v; Core.Print(("margin set to %s: SELL ON AH when the AH price after the cut beats vendor by %d%% or more."):format(v, math.floor((v - 1) * 100 + 0.5)))
  elseif cmd == "toggle" then settings.enabled = not settings.enabled; Core.Print("tooltip lines " .. (settings.enabled and "on." or "off."))
  elseif cmd == "bagnon" then
    settings.bagnon = not settings.bagnon
    Core.Print("Bagnon bag markers " .. (settings.bagnon and "on." or "off.") .. (M.RefreshBagnon and M.RefreshBagnon() and "" or " (Bagnon isn't loaded)"))
  elseif cmd == "list" then
    for id in pairs(SEED_NEVER) do if M.IsNeverVendor(id) then Core.Print("never vendor: " .. (C.GetItemName(id) or id) .. " (seed)") end end
    for id, v in pairs(db.neverVendor) do if v and not SEED_NEVER[id] then Core.Print("never vendor: " .. (C.GetItemName(id) or id)) end end
  elseif cmd == "debug" then Core.PrintDebug()
  elseif cmd == "plugins" then for _, l in ipairs(providers.Describe()) do Core.Print(l) end
  elseif cmd == "report" then
    local n = 0
    for _ in pairs(db.marketPrices[scope()] or {}) do n = n + 1 end
    Core.ShowReport({ "schema " .. tostring(db.schema), "prices stored: " .. n, "enabled: " .. tostring(settings.enabled),
      "PriceLog loaded: " .. tostring(KennyPriceLog ~= nil), "providers: " .. #providers.list })
  else
    Core.Print("/mattip scan | never <id> | unnever <id> | list | margin <x> | toggle | bagnon | plugins | debug | report")
  end
end
