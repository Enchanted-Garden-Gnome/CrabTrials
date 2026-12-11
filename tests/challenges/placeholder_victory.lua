-- Test-only challenge with no effect (used by the unit tests).
return {
    id = "placeholder_victory",
    name = "Placeholder: Win (active islands)",
    description = "Test challenge with no effect.",
    scope = "active_islands",
    activate = function(ctx) end,
    deactivate = function(ctx) end,
}
