local H = dofile("tests/harness.lua")

local B = H.load("PRIEST")
-- What was bought, in all calls: a purchase over the vendor's maximum is split into calls of
-- at most it (run #892, #130), so a test counts the total, and each call's size apart.
local function Total(itemID)
    local n = 0
    for _, p in ipairs(WoW.purchases) do
        local item = WoW.merchantItems[p.index]
        if itemID == nil or (item and item.itemID == itemID) then n = n + p.quantity end
    end
    return n
end

local function shop(itemID, price, stock, pack)
    WoW.merchantItems = { { itemID = itemID, price = price, numAvailable = stock or -1,
        stackCount = pack or 1, isPurchasable = true } }
end

shop(17028, 100, -1, 1)
WoW.money = 100000
WoW.dispatch("MERCHANT_SHOW")
H.eq(#WoW.purchases, 0, "restock disabled by default")
H.eq(B.Get("candleTarget"), 80, "default target")
B.SetConfig("autoBuyCandles", true)
WoW.dispatch("MERCHANT_SHOW")
H.eq(#WoW.purchases, 0, "unlearned Prayer buys nothing")

WoW.Know(21562, "Prayer of Fortitude", "Rank 1")
WoW.itemCounts[17028] = 20
WoW.dispatch("MERCHANT_SHOW")
H.check(#WoW.purchases > 0, "known Fortitude buys Holy Candles")
H.eq(Total(), 60, "buys only to target")
WoW.dispatch("MERCHANT_SHOW")
H.eq(Total(), 60, "pending purchase is not repeated")
local messageCount = #WoW.messages
WoW.dispatch("BAG_UPDATE_DELAYED")
H.eq(#WoW.messages, messageCount, "attempt does not report a purchase")
WoW.itemCounts[17028] = 80
WoW.dispatch("MERCHANT_SHOW")
H.eq(Total(), 60, "repeated open after restock does not buy")
WoW.dispatch("BAG_UPDATE_DELAYED")
H.check(WoW.messages[#WoW.messages]:find("Restock: 60 more Holy Candles in your bags", 1, true), "reported once all 60 arrived")
WoW.dispatch("BAG_UPDATE_DELAYED")
WoW.flushTimers()
H.eq(#WoW.messages, messageCount + 1, "a settled purchase is reported once")
messageCount = #WoW.messages

WoW.purchases = {}
WoW.itemCounts[17028] = 80
WoW.dispatch("MERCHANT_SHOW")
H.eq(#WoW.purchases, 0, "already stocked")

WoW.itemCounts[17028] = 20
WoW.money = 550
WoW.dispatch("MERCHANT_SHOW")
H.eq(WoW.purchases[1].quantity, 5, "limited by money")
WoW.flushTimers()
H.eq(#WoW.messages, messageCount, "nothing arrived by the timeout: nothing said")
WoW.purchases = {}
WoW.money = 100000
shop(17028, 100, 7, 1)
WoW.dispatch("MERCHANT_SHOW")
H.eq(WoW.purchases[1].quantity, 7, "limited by merchant stock")
WoW.flushTimers()
WoW.purchases = {}
WoW.bagFree[0] = 0
WoW.dispatch("MERCHANT_SHOW")
H.eq(#WoW.purchases, 0, "full bags skip purchase")
WoW.bagFree[0] = 16

WoW.Know(27683, "Prayer of Shadow Protection", "Rank 1")
WoW.dispatch("SPELLS_CHANGED")
H.eq(#B.class.candleItems(), 2, "Shadow Prayer needs Sacred alongside Holy")
shop(17029, 100, -1, 1)
WoW.dispatch("MERCHANT_SHOW")
H.eq(Total(17029), 80, "Shadow Prayer buys Sacred Candles")
WoW.itemCounts[17029] = 80
WoW.dispatch("BAG_UPDATE_DELAYED")
H.check(WoW.messages[#WoW.messages]:find("Restock: 80 more Sacred Candles in your bags", 1, true), "reports actual gain")
H.eq(#B.class.footerItems(), 2, "footer shows both candle types")
WoW.purchases = {}
WoW.merchantItems[1].hasExtendedCost = true
WoW.dispatch("MERCHANT_SHOW")
H.eq(#WoW.purchases, 0, "extended cost skipped")

WoW.purchases = {}
WoW.itemCounts[17028] = 72
shop(17028, 200, 15, 5)
WoW.dispatch("MERCHANT_SHOW")
H.eq(WoW.purchases[1].quantity, 5, "batch purchase stays below target")
WoW.flushTimers(3)
H.eq(#WoW.messages, messageCount + 1, "unconfirmed batch is not reported")
WoW.purchases = {}
shop(17056, 100, -1, 1)
WoW.dispatch("MERCHANT_SHOW")
H.eq(#WoW.purchases, 0, "wrong vendor is ignored")

B = H.load("PRIEST")
B.SetConfig("autoBuyCandles", true)
WoW.Know(21562, "Prayer of Fortitude", "Rank 1")
WoW.Know(21564, "Prayer of Fortitude", "Rank 2")   -- each rank its own spell (measured)
WoW.dispatch("SPELLS_CHANGED")
H.eq(B.class.candleItems()[1], 17029, "Fortitude rank 2 needs Sacred Candle")
shop(17028, 100, -1, 1)
WoW.money = 100000
WoW.dispatch("MERCHANT_SHOW")
H.eq(#WoW.purchases, 0, "rank 2 does not buy Holy Candles")
shop(17029, 100, 0, 1)
WoW.dispatch("MERCHANT_SHOW")
H.eq(#WoW.purchases, 0, "sold-out merchant is ignored")
shop(17029, 100, -1, 1)
WoW.money = 0
WoW.dispatch("MERCHANT_SHOW")
H.eq(#WoW.purchases, 0, "no money makes no purchase")

B = H.load("PRIEST")
B.SetConfig("autoBuyCandles", true)
WoW.Know(27681, "Prayer of Spirit", "Rank 1")
H.eq(B.class.candleItems()[1], 17029, "Spirit alone needs Sacred Candle")

-- #91: a known Spirit or Shadow Prayer whose rank text can't be read still needs
-- Sacred Candles, and its rank isn't read at all (only Fortitude's picks a candle).
for _, prayer in ipairs({ { 27681, "Prayer of Spirit" }, { 27683, "Prayer of Shadow Protection" } }) do
    B = H.load("PRIEST")
    WoW.Know(prayer[1], prayer[2], "Unknown rank")
    WoW.dispatch("SPELLS_CHANGED")
    local items = B.class.candleItems()
    H.eq(#items, 1, prayer[2] .. " with an unreadable rank: one candle")
    H.eq(items[1], 17029, prayer[2] .. " with an unreadable rank: Sacred Candle")
    H.eq(#B.class.footerItems(), 1, prayer[2] .. " with an unreadable rank: footer counts it")
    H.eq(B.API.rankUnreadable[prayer[2]], nil, prayer[2] .. ": no unreadable-rank warning")
end

B = H.load("PRIEST")
B.SetConfig("autoBuyCandles", true)
WoW.Know(21562, "Prayer of Fortitude", "Rank 1")
WoW.Know(27683, "Prayer of Shadow Protection", "Rank 1")
WoW.merchantItems = {
    { itemID = 17028, price = 100, numAvailable = -1, stackCount = 1, isPurchasable = true },
    { itemID = 17029, price = 100, numAvailable = -1, stackCount = 1, isPurchasable = true },
}
WoW.money = 1000
WoW.dispatch("MERCHANT_SHOW")
H.eq(Total(17029), 0, "shared money budget prevents overspending on second candle")
H.eq(Total(17028), 10, "first candle uses affordable amount")

B = H.load("PRIEST")
B.SetConfig("autoBuyCandles", true)
B.SetConfig("trackFort", false)
WoW.Know(21562, "Prayer of Fortitude", "Rank 1")
shop(17028, 100, -1, 1)
WoW.money = 100000
WoW.dispatch("MERCHANT_SHOW")
H.eq(#WoW.purchases, 0, "disabled Fortitude buys no Holy Candles")
H.eq(#B.class.candleItems(), 0, "disabled Fortitude contributes no candle")

B = H.load("PRIEST")
B.SetConfig("autoBuyCandles", true)
B.SetConfig("trackSpirit", false)
WoW.Know(27681, "Prayer of Spirit", "Rank 1")
shop(17029, 100, -1, 1)
WoW.money = 100000
WoW.dispatch("MERCHANT_SHOW")
H.eq(#WoW.purchases, 0, "disabled Spirit buys no Sacred Candles")
H.eq(#B.class.candleItems(), 0, "disabled Spirit contributes no candle")

B = H.load("DRUID")
shop(17028, 100, -1, 1)
WoW.money = 100000
WoW.dispatch("MERCHANT_SHOW")
H.eq(#WoW.purchases, 0, "other classes do not buy candles")
-- #130: one pending record per item, { before, requested }, with its own timeout.
local function HolyShop()
    local P = H.load("PRIEST")
    P.SetConfig("autoBuyCandles", true)
    WoW.Know(21562, "Prayer of Fortitude", "Rank 1")
    shop(17028, 100, -1, 1)
    WoW.money = 100000
    WoW.itemCounts[17028] = 20
    WoW.itemCounts[17029] = nil
    return P
end
local function Said(text)
    for _, m in ipairs(WoW.messages) do if m:find(text, 1, true) then return true end end
    return false
end

do -- A bag update from something else before the candles arrive keeps the record.
    HolyShop()
    WoW.dispatch("MERCHANT_SHOW")
    H.eq(Total(), 60, "#130: buys 60")
    WoW.dispatch("BAG_UPDATE_DELAYED")
    WoW.dispatch("MERCHANT_SHOW")
    H.eq(Total(), 60, "#130: an unrelated bag update doesn't allow a second purchase")
    WoW.itemCounts[17028] = 80
    WoW.dispatch("BAG_UPDATE_DELAYED")
    H.check(Said("Restock: 60 more Holy Candles in your bags"), "#130: the delivery after it is still reported")
end

do -- Part of the purchase arrives: reported at the timeout, with what arrived.
    HolyShop()
    WoW.dispatch("MERCHANT_SHOW")
    WoW.itemCounts[17028] = 50
    WoW.dispatch("BAG_UPDATE_DELAYED")
    H.check(not Said("Restock:"), "#130: 30 of 60 arrived: not reported yet")
    WoW.flushTimers()
    H.check(Said("Restock: 30 more Holy Candles in your bags"), "#130: at the timeout, the 30 that arrived")
end

do -- An older purchase's timer doesn't settle a newer one.
    HolyShop()
    WoW.dispatch("MERCHANT_SHOW")
    WoW.itemCounts[17028] = 80
    WoW.dispatch("BAG_UPDATE_DELAYED")
    H.check(Said("Restock: 60 more Holy Candles in your bags"), "#130: the first purchase is reported")
    WoW.flushTimers(3)
    WoW.itemCounts[17028] = 40
    WoW.messages, WoW.purchases = {}, {}
    WoW.dispatch("MERCHANT_SHOW")
    H.eq(Total(), 40, "#130: a second purchase 3 s later")
    -- To 10.5 s from the first purchase: its timer (10 s) has run, the second's (13 s) hasn't
    -- (Codex P3 on #137).
    WoW.flushTimers(7.5)
    WoW.dispatch("MERCHANT_SHOW")
    H.eq(Total(), 40, "#130: the first purchase's timer left the second's record")
    H.check(not Said("Restock:"), "#130: and said nothing for it")
    WoW.itemCounts[17028] = 80
    WoW.dispatch("BAG_UPDATE_DELAYED")
    H.check(Said("Restock: 40 more Holy Candles in your bags"), "#130: the second purchase is reported when it arrives")
end

do -- The client doesn't say which purchase an item came from, so the report is the bags'
    -- gain, never "Bought": candles bought by hand count in it (Codex on Magely #114).
    HolyShop()
    WoW.dispatch("MERCHANT_SHOW")
    WoW.itemCounts[17028] = 85
    WoW.dispatch("BAG_UPDATE_DELAYED")
    H.check(Said("Restock: 65 more Holy Candles in your bags"), "#130: the 60 bought and 5 by hand: the bags' gain")
    H.check(not Said("Bought"), "#130: never says Buffy bought them")
end

do -- 40 of Buffy's 60 arrived and 20 bought by hand: the record settles on the bags' 60,
    -- and the report says what the bags gained, not that Buffy bought 60.
    HolyShop()
    WoW.dispatch("MERCHANT_SHOW")
    WoW.itemCounts[17028] = 20 + 40 + 20
    WoW.dispatch("BAG_UPDATE_DELAYED")
    H.check(Said("Restock: 60 more Holy Candles in your bags"), "#130: 40 bought and 20 by hand: the bags' gain")
    H.check(not Said("Bought"), "#130: not Bought 60")
end

do -- Two candle types: each settles on its own.
    local P = HolyShop()
    WoW.Know(27683, "Prayer of Shadow Protection", "Rank 1")
    WoW.merchantItems = {
        { itemID = 17028, price = 100, numAvailable = -1, stackCount = 1, isPurchasable = true },
        { itemID = 17029, price = 100, numAvailable = -1, stackCount = 1, isPurchasable = true },
    }
    WoW.dispatch("MERCHANT_SHOW")
    H.check(Total(17028) == 60 and Total(17029) == 80, "#130: Holy and Sacred bought")
    WoW.itemCounts[17029] = 80
    WoW.dispatch("BAG_UPDATE_DELAYED")
    H.check(Said("Restock: 80 more Sacred Candles in your bags"), "#130: Sacred reported when it arrives")
    H.check(not Said("Holy Candles"), "#130: Holy, still on its way, isn't")
    WoW.itemCounts[17028] = 80
    WoW.dispatch("BAG_UPDATE_DELAYED")
    WoW.flushTimers()
    H.check(Said("Restock: 60 more Holy Candles in your bags"), "#130: Holy reported when it arrives")
    local n = 0
    for _, m in ipairs(WoW.messages) do if m:find("Restock:", 1, true) then n = n + 1 end end
    H.eq(n, 2, "#130: one report each")
end

-- #130 step 4: the two candles share the empty slots (Family/'s F.PlanRestock over LibGroupBuffs
-- r49's API.BagRoom). One empty slot holds one stack: Holy fills it, Sacred gets nothing.
do
    local P = HolyShop()
    WoW.Know(27683, "Prayer of Shadow Protection", "Rank 1")
    WoW.merchantItems = {
        { itemID = 17028, price = 100, numAvailable = -1, stackCount = 1, isPurchasable = true },
        { itemID = 17029, price = 100, numAvailable = -1, stackCount = 1, isPurchasable = true },
    }
    WoW.bagFree[0] = 1
    WoW.dispatch("MERCHANT_SHOW")
    H.eq(Total(17028) .. "," .. Total(17029), "20,0", "#130: one empty slot: 20 Holy, no Sacred")
    WoW.bagFree[0] = 16
end

do -- Gold the client hides (a secret: r49's API.Money gives nil) buys nothing.
    local P = HolyShop()
    local real = P.API.Money
    P.API.Money = function() return nil end
    WoW.dispatch("MERCHANT_SHOW")
    P.API.Money = real
    H.eq(#WoW.purchases, 0, "#130: unknown gold buys nothing")
end

do -- Bag room the client can't read (r49's API.BagRoom gives nil) buys nothing.
    local P = HolyShop()
    local real = P.API.BagRoom
    P.API.BagRoom = function() return nil end
    WoW.dispatch("MERCHANT_SHOW")
    P.API.BagRoom = real
    H.eq(#WoW.purchases, 0, "#130: unknown bag room buys nothing")
end

-- #130: one call over the vendor's maximum buys nothing (run #892), several calls of up to it
-- all deliver (run #895). So a purchase is split into calls of at most the maximum, in packs.
WoW.allowGlobal("GetMerchantItemMaxStack")
local vendorMax
GetMerchantItemMaxStack = function() return vendorMax end
local function Calls()
    local q = {}
    for _, p in ipairs(WoW.purchases) do q[#q + 1] = p.quantity end
    return table.concat(q, ",")
end

do -- A shortfall of 60 with a maximum of 20: three calls, one record, one report.
    HolyShop()
    vendorMax = 20
    WoW.dispatch("MERCHANT_SHOW")
    H.eq(Calls(), "20,20,20", "#130: 60 in calls of the vendor's maximum")
    WoW.dispatch("MERCHANT_SHOW")
    H.eq(Calls(), "20,20,20", "#130: one record for all three: no second purchase")
    WoW.itemCounts[17028] = 60
    WoW.dispatch("BAG_UPDATE_DELAYED")
    H.check(not Said("Restock:"), "#130: 40 of 60 arrived: not reported yet")
    WoW.itemCounts[17028] = 80
    WoW.dispatch("BAG_UPDATE_DELAYED")
    H.check(Said("Restock: 60 more Holy Candles in your bags"), "#130: reported once all three arrived")
end

do -- Packs: a maximum that isn't a whole number of packs is rounded down to one.
    HolyShop()
    shop(17028, 500, -1, 5)
    vendorMax = 18
    WoW.itemCounts[17028] = 33
    WoW.dispatch("MERCHANT_SHOW")
    H.eq(Calls(), "15,15,15", "#130: 47 short in packs of 5 (45), a maximum of 18 sends 15s")
end

do -- A maximum smaller than one pack: nothing fits it, so nothing is asked (Codex P2 on #137).
    HolyShop()
    shop(17028, 500, -1, 5)
    vendorMax = 4
    WoW.dispatch("MERCHANT_SHOW")
    H.eq(Calls(), "", "#130: a maximum of 4 with packs of 5: no call")
end

do -- No maximum from the vendor: the item's own stack size (20 here).
    HolyShop()
    vendorMax = nil
    WoW.dispatch("MERCHANT_SHOW")
    H.eq(Calls(), "20,20,20", "#130: unreadable maximum, the stack size")
end

do -- A call that raises a Lua error ends the purchase; the record is for what was asked before
   -- it. (A refusal the client reports as a UI error after a call that returned doesn't stop
   -- the later calls; the record settles on what arrives.)
    HolyShop()
    vendorMax = 20
    local real, n = BuyMerchantItem, 0
    BuyMerchantItem = function(index, quantity)
        n = n + 1
        if n == 2 then error("refused") end
        return real(index, quantity)
    end
    WoW.dispatch("MERCHANT_SHOW")
    BuyMerchantItem = real
    H.eq(Calls(), "20", "#130: no call after one that raised an error")
    WoW.itemCounts[17028] = 40
    WoW.dispatch("BAG_UPDATE_DELAYED")
    H.check(Said("Restock: 20 more Holy Candles in your bags"), "#130: the record is for the 20 asked")
end
vendorMax = nil

H.done("merchant")
