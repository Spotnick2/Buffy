local H = dofile("tests/harness.lua")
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


local function shop(itemID, price, stock)
    WoW.merchantItems = { { itemID = itemID, price = price or 100,
        numAvailable = stock == nil and -1 or stock, stackCount = 1, isPurchasable = true } }
end

local B = H.load("DRUID")
shop(17021)
WoW.money = 100000
WoW.Know(21849, "Gift of the Wild", "Rank 1")
WoW.dispatch("SPELLS_CHANGED")
WoW.dispatch("MERCHANT_SHOW")
H.eq(#WoW.purchases, 0, "Druid restock disabled by default")
H.eq(B.Get("giftTarget"), 80, "Druid default target")
H.openSettings("Casting")
H.check(B.optionsPanel.controls.autoBuyGift and B.optionsPanel.controls.giftTarget,
    "Druid restock options present")
B.SetConfig("autoBuyGift", true)
B.SetConfig("trackMark", false)
WoW.dispatch("MERCHANT_SHOW")
H.eq(#WoW.purchases, 0, "disabled Mark prevents Gift restock")
B.SetConfig("trackMark", true)
WoW.itemCounts[17021] = 30
WoW.dispatch("MERCHANT_SHOW")
H.eq(Total(), 50, "Gift rank 1 buys Wild Berries to target")
WoW.itemCounts[17021] = 80
WoW.dispatch("BAG_UPDATE_DELAYED")
H.check(WoW.messages[#WoW.messages]:find("Restock: 50 more Wild Berries in your bags", 1, true),
    "Druid reports actual Berry gain")
WoW.dispatch("MERCHANT_SHOW")
H.eq(Total(), 50, "Druid repeat visit at target buys nothing")

B = H.load("DRUID")
B.SetConfig("autoBuyGift", true)
shop(17021)
WoW.money = 100000
WoW.dispatch("MERCHANT_SHOW")
H.eq(#WoW.purchases, 0, "unlearned Gift buys nothing")
WoW.Know(21849, "Gift of the Wild", "Unknown rank")
WoW.dispatch("SPELLS_CHANGED")
WoW.dispatch("MERCHANT_SHOW")
H.eq(#WoW.purchases, 0, "unreadable Gift rank buys nothing")

B = H.load("DRUID")
B.SetConfig("autoBuyGift", true)
WoW.Know(21849, "Gift of the Wild", "Rank 1")
WoW.Know(21850, "Gift of the Wild", "Rank 2")   -- each rank its own spell (measured)
WoW.dispatch("SPELLS_CHANGED")
shop(17021)
WoW.money = 100000
WoW.dispatch("MERCHANT_SHOW")
H.eq(#WoW.purchases, 0, "Gift rank 2 does not buy Berries")
shop(17026, 100, 7)
WoW.dispatch("MERCHANT_SHOW")
H.eq(WoW.purchases[1].quantity, 7, "Gift rank 2 buys Thornroot within stock")

B = H.load("MAGE")
shop(17020)
WoW.money = 100000
WoW.dispatch("MERCHANT_SHOW")
H.eq(#WoW.purchases, 0, "Mage restock disabled by default")
H.eq(B.Get("powderTarget"), 80, "Mage default target")
H.openSettings("Casting")
H.check(B.optionsPanel.controls.autoBuyPowder and B.optionsPanel.controls.powderTarget,
    "Mage restock options present")
B.SetConfig("autoBuyPowder", true)
WoW.dispatch("MERCHANT_SHOW")
H.eq(#WoW.purchases, 0, "Arcane Intellect alone buys no Powder")
WoW.Know(23028, "Arcane Brilliance", "Rank 1")
WoW.dispatch("SPELLS_CHANGED")
B.SetConfig("trackIntellect", false)
WoW.dispatch("MERCHANT_SHOW")
H.eq(#WoW.purchases, 0, "disabled Intellect prevents Powder restock")
B.SetConfig("trackIntellect", true)
WoW.itemCounts[17020] = 60
WoW.dispatch("MERCHANT_SHOW")
H.eq(WoW.purchases[1].quantity, 20, "Brilliance buys Powder to target")
WoW.itemCounts[17020] = 80
WoW.dispatch("BAG_UPDATE_DELAYED")
H.check(WoW.messages[#WoW.messages]:find("Restock: 20 more Arcane Powder in your bags", 1, true),
    "Mage reports actual Powder gain")
WoW.dispatch("MERCHANT_SHOW")
H.eq(#WoW.purchases, 1, "Mage repeat visit at target buys nothing")

B = H.load("MAGE")
B.SetConfig("autoBuyPowder", true)
WoW.Know(23028, "Arcane Brilliance", "Rank 1")
WoW.dispatch("SPELLS_CHANGED")
shop(17020, 100, 0)
WoW.money = 100000
WoW.dispatch("MERCHANT_SHOW")
H.eq(#WoW.purchases, 0, "sold-out Powder is ignored")
shop(17056)
WoW.dispatch("MERCHANT_SHOW")
H.eq(#WoW.purchases, 0, "Mage ignores unrelated vendor items")

-- A rank that wasn't read out of the spellbook buys nothing (Codex P2 on Wildly #103).
-- API.GetSpellRank answers 1, "unranked" for an empty rank text, which can't be told from a
-- rank 2 whose text was empty: Wild Berries bought then could be gold spent on the wrong
-- reagent. The footer spends nothing and still shows the rank-1 reagent.
for _, case in ipairs({ { sub = "", what = "an empty rank text" }, { sub = "Rang ?", what = "an unreadable rank text" } }) do
    B = H.load("DRUID")
    shop(17021)
    WoW.money = 100000
    WoW.Know(21849, "Gift of the Wild", case.sub)
    WoW.dispatch("SPELLS_CHANGED")
    B.SetConfig("autoBuyGift", true)
    WoW.itemCounts[17021] = 30
    WoW.dispatch("MERCHANT_SHOW")
    H.eq(Total(), 0, "Druid: " .. case.what .. " buys no Gift reagent")
    if case.sub == "" then
        local footer = B.class.footerItems()
        H.eq(footer[1] and footer[1].itemID, 17021, "Druid: the footer still shows Wild Berries for an empty rank text")
    end
end
B = H.load("DRUID")
shop(17021)
WoW.money = 100000
WoW.Know(21849, "Gift of the Wild", "Rank 1")
WoW.dispatch("SPELLS_CHANGED")
B.SetConfig("autoBuyGift", true)
WoW.itemCounts[17021] = 30
WoW.dispatch("MERCHANT_SHOW")
H.eq(Total(17021), 50, "Druid: a rank read as 1 still buys Wild Berries")

-- A "Rank 1" entry beside an empty one reads 1, "read" in r49 (it checks the number first),
-- yet rank 2 may be the empty one: the highest rank known by ID decides (Codex P2 on #146).
local function giftCase(entries, label, want)
    B = H.load("DRUID")
    WoW.merchantItems = {
        { itemID = 17021, price = 100, numAvailable = -1, stackCount = 1, isPurchasable = true },
        { itemID = 17026, price = 100, numAvailable = -1, stackCount = 1, isPurchasable = true },
    }
    WoW.money = 100000
    for _, e in ipairs(entries) do WoW.Know(e[1], "Gift of the Wild", e[2]) end
    WoW.dispatch("SPELLS_CHANGED")
    B.SetConfig("autoBuyGift", true)
    WoW.dispatch("MERCHANT_SHOW")
    H.eq(Total(17021) .. "," .. Total(17026), want, "Druid: " .. label)
end
giftCase({ { 21849, "Rank 1" }, { 21850, "" } }, "Rank 1, then an empty rank 2: nothing bought", "0,0")
giftCase({ { 21850, "" }, { 21849, "Rank 1" } }, "an empty rank 2, then Rank 1: nothing bought", "0,0")
giftCase({ { 21849, "Rank 2" } }, "text says rank 2, only rank 1 known by ID: nothing bought", "0,0")
giftCase({ { 21849, "Rank 1" }, { 21850, "Rank 2" } }, "both ranks read: Thornroot", "0,80")
giftCase({ { 21849, "Rank 1" } }, "rank 1 read and known by ID: Berries", "80,0")

-- The Priest: an unconfirmed Fortitude rank buys no Holy Candles, and Sacred Candles still
-- come from Spirit or Shadow Protection, which use them at every rank.
local function candleShop()
    WoW.merchantItems = {
        { itemID = 17028, price = 100, numAvailable = -1, stackCount = 1, isPurchasable = true },
        { itemID = 17029, price = 100, numAvailable = -1, stackCount = 1, isPurchasable = true },
    }
end
B = H.load("PRIEST")
candleShop()
WoW.money = 100000
WoW.Know(21562, "Prayer of Fortitude", "")
WoW.dispatch("SPELLS_CHANGED")
B.SetConfig("autoBuyCandles", true)
WoW.dispatch("MERCHANT_SHOW")
H.eq(Total(17028), 0, "Priest: an empty Fortitude rank text buys no Holy Candles")
H.eq(B.class.candleItems()[1], 17028, "Priest: the footer still shows Holy Candles for it")
B = H.load("PRIEST")
candleShop()
WoW.money = 100000
WoW.Know(21562, "Prayer of Fortitude", "")
WoW.Know(27681, "Prayer of Spirit", "Rank 1")
WoW.dispatch("SPELLS_CHANGED")
B.SetConfig("autoBuyCandles", true)
WoW.dispatch("MERCHANT_SHOW")
H.eq(Total(17028), 0, "Priest: still no Holy Candles with Spirit known")
H.check(Total(17029) > 0, "Priest: Sacred Candles for Spirit, whatever Fortitude's rank")
B = H.load("PRIEST")
candleShop()
WoW.money = 100000
WoW.Know(21562, "Prayer of Fortitude", "Rank 1")
WoW.dispatch("SPELLS_CHANGED")
B.SetConfig("autoBuyCandles", true)
WoW.dispatch("MERCHANT_SHOW")
H.check(Total(17028) > 0, "Priest: a Fortitude rank read as 1 still buys Holy Candles")
for _, case in ipairs({
    { { 21562, "Rank 1" }, { 21564, "" }, label = "Rank 1, then an empty rank 2" },
    { { 21564, "" }, { 21562, "Rank 1" }, label = "an empty rank 2, then Rank 1" },
}) do
    B = H.load("PRIEST")
    candleShop()
    WoW.money = 100000
    for _, e in ipairs(case) do WoW.Know(e[1], "Prayer of Fortitude", e[2]) end
    WoW.dispatch("SPELLS_CHANGED")
    B.SetConfig("autoBuyCandles", true)
    WoW.dispatch("MERCHANT_SHOW")
    H.eq(Total(17028) .. "," .. Total(17029), "0,0", "Priest: " .. case.label .. ": no candle bought for Fortitude")
end
B = H.load("PRIEST")
candleShop()
WoW.money = 100000
WoW.Know(21562, "Prayer of Fortitude", "Rank 1")
WoW.Know(21564, "Prayer of Fortitude", "Rank 2")
WoW.dispatch("SPELLS_CHANGED")
B.SetConfig("autoBuyCandles", true)
WoW.dispatch("MERCHANT_SHOW")
H.eq(Total(17028) .. "," .. tostring(Total(17029) > 0), "0,true", "Priest: both ranks read: Sacred Candles only")

H.done("merchant classes")
