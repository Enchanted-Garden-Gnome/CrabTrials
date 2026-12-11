-- The text that replaces a blocked interaction's prompt: "CAN'T PICK UP (NINJA)" (game prompts are
-- capitals). kind: pickup / shop / chest / totem / portal. reason: the block message, e.g.
-- "Ninja: no weapon mods" - the challenge name is what's before the colon on its first line.
local prompttext = {}

local VERB = { pickup = "Can't pick up", shop = "Can't buy", chest = "Can't open", totem = "Can't use", portal = "Can't enter" }

-- "Ninja: no weapon mods" -> "Ninja" (multi-line reasons: the first)
function prompttext.challengeOf(reason)
    if type(reason) ~= "string" then return "challenge" end
    reason = reason:match("^[^\n]+") or reason
    return reason:match("^([^:]+)") or reason
end

function prompttext.text(kind, reason)
    return string.format("%s (%s)", VERB[kind] or "Can't", prompttext.challengeOf(reason)):upper()
end

return prompttext
