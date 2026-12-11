-- Test-only challenge with no effect (used by the unit tests).
return {
    id = "placeholder_island3",
    name = "Placeholder: Clear Island 3",
    description = "Test challenge with no effect.",
    scope = "whole_run",
    goal = { island = 3 },
    activate = function(ctx) end,
    deactivate = function(ctx) end,
}
