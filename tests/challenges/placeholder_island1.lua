-- Test-only challenge with no effect (used by the unit tests).
return {
    id = "placeholder_island1",
    name = "Placeholder: Clear Island 1",
    description = "Test challenge with no effect.",
    scope = "active_islands",
    goal = { island = 1 },
    activate = function(ctx) end,
    deactivate = function(ctx) end,
}
