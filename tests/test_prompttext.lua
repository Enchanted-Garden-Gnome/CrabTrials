-- core/prompttext.lua: the "CAN'T ... (CHALLENGE)" text that replaces a blocked interaction's prompt.
local t = require("lib.t")
local prompttext = require("core.prompttext")

t.test("prompttext: verb by kind, challenge name from the reason", function()
    t.eq(prompttext.text("portal", "Realist: equip a military weapon to start"), "CAN'T ENTER (REALIST)")
    t.eq(prompttext.text("pickup", "Ninja: no weapon mods"), "CAN'T PICK UP (NINJA)")
    t.eq(prompttext.text("shop", "Miser: no spending"), "CAN'T BUY (MISER)")
    t.eq(prompttext.text("chest", "Miser: no spending"), "CAN'T OPEN (MISER)")
    t.eq(prompttext.text("totem", "Realist: no enhancing"), "CAN'T USE (REALIST)")
end)

t.test("prompttext: multi-line reasons use the first line; no colon uses it whole; nil and unknown kinds", function()
    t.eq(prompttext.text("portal", "Gangster: equip the Minigun\nTeflon: unequip Hammer"), "CAN'T ENTER (GANGSTER)")
    t.eq(prompttext.text("portal", "Locked by the portal test"), "CAN'T ENTER (LOCKED BY THE PORTAL TEST)")
    t.eq(prompttext.text("portal", nil), "CAN'T ENTER (CHALLENGE)")
    t.eq(prompttext.text("rock", "X: y"), "CAN'T (X)")
end)

return t.run()
