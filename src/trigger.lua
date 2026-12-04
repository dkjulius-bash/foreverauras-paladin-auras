function(event, ...)
  local env = aura_env
  if not env or not env.FullScan then return false end
  -- note: pcall/xpcall are blocked in the ForeverAuras sandbox; errors go to its own error handler
  -- while the client hides unit/aura data (combat, encounters) don't scan: keep showing the last known state.
  -- WA_SECRET_STATE_UPDATE / PLAYER_REGEN_ENABLED trigger a full rescan once it lifts.
  if env.Restricted() then
    if env.shown == nil then env.shown = env.BuildText() end
    return env.shown
  end
  if event == "UNIT_AURA" then
    local unit = ...
    if env.IsGroupUnit(unit) then env.ScanUnit(unit) end
  elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
    local unit, _, spellID = ...
    env.OnCast(unit, spellID)
  else
    -- STATUS (forced on load), GROUP_ROSTER_UPDATE, PLAYER_ENTERING_WORLD,
    -- PLAYER_REGEN_ENABLED, WA_SECRET_STATE_UPDATE, OPTIONS
    env.FullScan()
  end
  env.shown = env.BuildText()
  return env.shown
end
