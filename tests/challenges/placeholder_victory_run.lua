-- Test-only challenge with no effect (used by the unit tests).
return {
    id = "placeholder_victory_run",
    name = "Placeholder: Win (whole run)",
    description = "Test challenge with no effect.",
    scope = "whole_run",
    activate = function(ctx) end,
    deactivate = function(ctx) end,
}
