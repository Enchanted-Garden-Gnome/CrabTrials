-- Test-only challenge with no effect (used by the unit tests).
return {
    id = "placeholder_folder",
    name = "Placeholder: Folder Challenge",
    description = "Test challenge with no effect.",
    scope = "active_islands",
    goal = { island = 2 },
    activate = function(ctx) end,
    deactivate = function(ctx) end,
}
