package.path = "tests/?.lua;" .. package.path
local W = require("mock_wow"); W.install()
local check = W.check
W.loadAddon(".", "MatTooltip")
local M = KennyMatTooltip
local db = KennyMatTooltipDB
local cfg = { ahCut = 0.05, sellMargin = 1.1, staleDays = 3 }

-- Proc and craft-vs-buy math
check(M.ExpectedYield(1, 0.5) == 1.5, "Master Chef 50% expected yield is 1.5")
check(M.ExpectedYield(1, 0) == 1, "no proc keeps base yield")
check(M.ExpectedYield(2, 0.5) == 3, "base yield scales with proc chance")
check(M.ExpectedYield(0, 0.5) == nil, "invalid base yield rejected")
local spread = M.CraftVsBuy(20, 40, 1)
check(spread and spread.craft == 20 and spread.buy == 40 and spread.spread == 20, "craft cheaper than buy")
spread = M.CraftVsBuy(20, 40, 1.5)
check(spread and math.abs(spread.craft - 20 / 1.5) < 1e-9 and spread.spread > 20, "proc lowers craft cost per unit")
check(M.CraftVsBuy(0, 40, 1) == nil, "missing reagent cost rejected")
check(M.ProcAdjustedExtra(50, 100, 1.5) == 100, "proc adds half the output net to extra")
check(M.ProcAdjustedExtra(50, 100, 1) == 50, "no proc leaves extra unchanged")

-- Combat: tooltip still appends, context refresh is skipped, scan stays blocked
W.combat = true
check(M.RefreshContext() == false, "context refresh skipped in combat")
local t = W.tooltip(2447)
check(t:find("HOLD", 1, true) and t:find("Market", 1, true), "combat hover still shows market verdict: " .. t)
SlashCmdList.KENNYMATTOOLTIP("scan")
check(not W.replicateRequested, "scan still refused in combat")
W.combat = false

-- SavedVariables stay compatible: old settings load, new proc key is optional
check(db.schema == 1 and db.settings.craftProc == nil, "old saved settings load without a proc key")
SlashCmdList.KENNYMATTOOLTIP("proc 1.5")
check(db.settings.craftProc == 1.5, "manual proc stored")
SlashCmdList.KENNYMATTOOLTIP("proc auto")
check(db.settings.craftProc == nil, "auto proc stores nothing")
SlashCmdList.KENNYMATTOOLTIP("proc off")
check(db.settings.craftProc == 1, "proc off stores 1")
SlashCmdList.KENNYMATTOOLTIP("proc auto")

-- Profession context and craft-vs-buy need fresh faction prices
W.zone = "Ironforge"
W.fire("AUCTION_HOUSE_SHOW")
SlashCmdList.KENNYMATTOOLTIP("scan")
W.replicate = { { 2589, 1, 10 }, { 2996, 1, 50 }, { 2672, 1, 8 } }
W.fire("REPLICATE_ITEM_LIST_UPDATE")
W.runTimers()
W.fire("AUCTION_HOUSE_CLOSED")

W.skills[197] = 75
M.RefreshContext()
IsShiftKeyDown = function() return true end
t = W.tooltip(2996)
check(t:find("You: craft", 1, true) and t:find("vs buy", 1, true), "tailor sees character craft-vs-buy: " .. t)
W.skills[197] = nil
M.RefreshContext()
t = W.tooltip(2996)
check(t:find("Market: craft", 1, true) and t:find("needs Tailoring", 1, true), "non-tailor sees labelled market craft-vs-buy: " .. t)
check(not t:find("You: craft", 1, true), "non-tailor is not given character craft advice")

-- Master Chef applies only to cooking context
W.skills[185] = 100
W.chefAura = { points = { 50 } }
M.RefreshContext()
check(M.CraftProcMultiplier(true) == 1.5, "Master Chef rank 5 is +50% expected cooking yield")
check(M.CraftProcMultiplier(false) == 1, "Master Chef does not change non-cooking crafts")
W.chefAura = nil
M.RefreshContext()
check(M.CraftProcMultiplier(true) == 1, "no Master Chef aura leaves cooking yield at 1")

-- Meat craft hint is hidden when this character has no Cooking
W.skills[185] = nil
M.RefreshContext()
KennyDwarfExplorersBible = { CraftAlternative = function(id) if id == 2672 then return { name = "Roast Wolf", extra = 20, product = 2681 } end end }
t = W.tooltip(2672)
check(not t:find("Craft option:", 1, true), "no Cooking: meat craft hint hidden: " .. t)
W.skills[185] = 50
M.RefreshContext()
t = W.tooltip(2672)
check(t:find("You: Craft option: Roast Wolf", 1, true), "cook sees character meat craft hint: " .. t)
KennyDwarfExplorersBible = nil
IsShiftKeyDown = nil

-- Login stays quiet after the first-run line
W.prints = {}
W.fire("PLAYER_LOGIN")
local first = table.concat(W.prints, "\n")
W.prints = {}
W.fire("PLAYER_LOGIN")
check(#W.prints == 0, "second login prints nothing: " .. table.concat(W.prints, "\n"))
check(first:find("Welcome!", 1, true) or first == "", "first login is at most the one welcome line")

-- Conversion spread uses the same stale/faction rules as vendor advice
local now = W.now
db.marketPrices["TestRealm/Alliance"][2589] = { p = 10, t = now, market = "faction" }
db.marketPrices["TestRealm/Alliance"][2996] = { p = 50, t = now, market = "faction" }
local conv = M.ConversionSpread(2996, now, cfg)
check(conv and conv.buy == 50 and conv.craft == 20, "linen bolt craft cost is two cloth")
db.marketPrices["TestRealm/Alliance"][2589].t = now - 4 * 86400
check(M.ConversionSpread(2996, now, cfg) == nil, "stale reagent price hides craft-vs-buy")

W.done("MatTooltip context")
