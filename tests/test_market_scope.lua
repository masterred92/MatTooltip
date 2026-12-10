package.path = "tests/?.lua;" .. package.path
local W = require("mock_wow"); W.install()
local ns = W.loadAddon(".", "MatTooltip")
local M = KennyMatTooltip
local db = KennyMatTooltipDB
local cfg = { ahCut = 0.05, sellMargin = 1.1, staleDays = 3 }
W.check(M.Verdict(2447,100,{p=10,t=W.now},W.now,cfg,false) ~= "VENDOR", "unclassified price must not authorize vendor advice")
W.check(M.Verdict(2447,100,{p=10,t=W.now,market="neutral"},W.now,cfg,false) ~= "VENDOR", "neutral price must not authorize faction vendor advice")
W.check(M.SaleComparison(100,{p=10,t=W.now,market="neutral"},W.now,cfg) == nil, "neutral price must not authorize faction comparison")
W.zone = "Ironforge"
W.fire("AUCTION_HOUSE_SHOW")
SlashCmdList.KENNYMATTOOLTIP("scan")
W.replicate = {{2447,1,3}}
W.fire("REPLICATE_ITEM_LIST_UPDATE")
W.fire("AUCTION_HOUSE_CLOSED")
W.runTimers()
W.check(M.GetPriceRecord(2447) == nil, "close before callback must not save obsolete scan")
W.fire("AUCTION_HOUSE_SHOW")
W.fire("REPLICATE_ITEM_LIST_UPDATE")
W.runTimers()
W.check(M.GetPriceRecord(2447).market == "faction", "recognized faction scan is scoped")
GetRealmName = function() return "AnotherRealm" end
W.check(M.GetPriceRecord(2447) == nil, "realm switch cannot read prior realm")
GetRealmName = function() return "" end
W.check(M.GetPriceRecord(2447) == nil, "Forever's empty realm name cannot read a named realm's scan")
W.fire("AUCTION_HOUSE_SHOW")
W.fire("REPLICATE_ITEM_LIST_UPDATE")
W.runTimers()
W.check(M.GetPriceRecord(2447) and M.GetPriceRecord(2447).market == "faction", "Forever's empty realm name still scans and scopes")
W.check(db.marketPrices["/Alliance"] and db.marketPrices["TestRealm/Alliance"], "empty-realm scan kept apart from the named realm's")
GetRealmName = function() return "AnotherRealm" end
W.zone = "Gadgetzan"
W.fire("AUCTION_HOUSE_SHOW")
W.fire("REPLICATE_ITEM_LIST_UPDATE")
W.runTimers()
W.check(M.GetPriceRecord(2447) == nil, "neutral scan cannot populate faction cache")
W.done("MatTooltip issue repro")
