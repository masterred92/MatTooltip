# Changelog

## 0.6.1
- Supports WoW: Forever 1.60.1 and 1.60.2.

## 0.6.0
- Tooltip hover still only appends lines; skill and Master Chef state are cached and are not refreshed in combat.
- Bagnon bag markers do not create new tags in combat. `/mattip bagnon` waits until combat ends.
- SELL ON AH / VENDOR / HOLD stays a labelled Market verdict. Shift shows craft-versus-buy for known bolt, bar and cured-hide conversions when prices are fresh, labelled You or Market from this character's professions.
- Optional Master Chef expected-yield multiplier (`/mattip proc`). Meat craft hints from Dwarf Explorer's Bible are hidden when this character has no Cooking.
- Download notes list GitHub and CurseForge.

## 0.5.2
- Documented a WoW: Forever limit: the client reports no realm name, so auction prices are kept in one price book per faction. Your characters of the same faction on different realms share it, and a scan on one realm replaces the other realm's prices.
- KennyShared 2.0.1: settings load safely after going back to an older version of the addon; saved data from a newer version no longer causes a Lua error on login.

## 0.5.1
- Isolate auction scans by realm and faction, cancel interrupted scans, and require classified prices for vendor advice.


## 0.5.0
- With compatible Dwarf Explorer's Bible and PriceLog installed, expanded tooltips show an optional learned crafting comparison against selling raw inputs; unknown or unclassified prices are excluded by the provider.
- Hold Shift for a fresh AH-versus-vendor per-item break-even comparison, after auction cut and excluding lost deposits.
- Explicitly unclassified legacy market prices never trigger vendor recommendations or opportunity-cost comparisons; invalid price records are ignored.

## 0.4.4
- Stale, undated or future-dated low auction prices now yield HOLD instead of an irreversible VENDOR recommendation.
- High auction-price recommendations explicitly warn when price age is unknown or old.
- Fresh data and never-vendor protection retain their existing behaviour.

## 0.4.3
- `/mattip toggle` says "tooltip lines on/off" instead of a bare "on"/"off".
- `/mattip margin` explains the new setting (e.g. "beats vendor by 10% or more").
- Description and Bagnon note updated: every Trade Goods item counts as a mat, not just leather and herbs.

## 0.4.2
- Prices PriceLog takes from Auctionator are labelled 'AH (Auctionator)' instead of 'AH (your scan)'.
- Prices of unknown age (e.g. from Auctionator) are no longer marked 'price is old'.
- Quieter: one-line first-login welcome, and no extra chat line after a scan when PriceLog already reports it.

## 0.4.1
- A scan that hits an error no longer leaves MatTooltip re-processing every later AH update.
- `/mattip margin` checks the value (0.5 to 10) and shows the current one.
- `/mattip list` shows item names, not just IDs.

## 0.4.0
- Every Trade Goods item now counts as a mat (cloth, herbs, ore, leather, and more).
- Uses PriceLog's prices when installed, instead of keeping a second copy, and shows PriceLog's 7-day trend.
- Tooltip: one block shared with NeutralFlip, so the AH price is never shown twice.
- A short guide on first login; one shared display-bar entry.
- `/mattooltip debug` checks your setup: client version, every game API the addon needs, and which of Kenny's other addons it is working with.
- A loud chat warning if this client is missing an API the addon needs, instead of failing silently.
- English text now lives in `Locales/enUS.lua`, ready for translations.
- Shared code (KennyShared) is identical in every addon of the family and checked in CI, along with every Blizzard API call (against the Forever UI source) and every DBM/BigWigs/Questie API call (against their source).

## 0.3.0
- Bagnon bag markers: SELL / VEND / ? on Skinning and Herbalism mats in Bagnon's bags (hooks BagBrother's item button update; `/mattip bagnon` toggles). Uses PriceLog prices too when installed.
- LibDataBroker display: AH value of your bag mats after the cut, with each mat's verdict in the tooltip. Click toggles the tooltip lines.
- Tests now fail CI on any luacheck warning, and the API check also covers Bagnon and LibDataBroker calls.

## 0.2.0 (first public release)
- Added the CurseForge project ID to the TOC for automatic packaging, and an icon for the AddOns list (`media/icon.tga`).
- Uses PriceLog prices when they're newer, adds a tooltip-provider plugin API and `/mattip report`. Settings migrate from 0.1.0 automatically.

## 0.1.0 (2026-10-14, GitHub only)
- AH/vendor price and a SELL ON AH / VENDOR / HOLD verdict for leather and herbs, plus a never-vendor flag.
- Game version: WoW: Forever 1.60.1 (Interface 16001).
