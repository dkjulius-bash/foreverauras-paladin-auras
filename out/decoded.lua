return {
  ["d"] = {
    ["actions"] = {
      ["finish"] = {
      },
      ["init"] = {
        ["custom"] = "local isSecret = issecretvalue or function() return false end\
\
aura_env.isSecret = isSecret\
\
-- secret-safe boolean: a secret value counts as \"unknown\" (returns nil) instead of erroring on test\
local function B(v)\
  if v == nil or isSecret(v) then return nil end\
  return v and true or false\
end\
aura_env.B = B\
\
-- true while the client hides aura/unit data from addons (combat, encounters)\
function aura_env.Restricted()\
  if C_Secrets and C_Secrets.ShouldAurasBeSecret then\
    local s = C_Secrets.ShouldAurasBeSecret()\
    if s == nil or isSecret(s) then return true end\
    return s and true or false\
  end\
  if WeakAuras and WeakAuras.IsSecretStateActive then\
    local s = WeakAuras.IsSecretStateActive()\
    if s ~= nil and not isSecret(s) then return s and true or false end\
  end\
  return false\
end\
aura_env.AURAS = {\
  { id = 465,   name = \"Devotion Aura\" },\
  { id = 7294,  name = \"Retribution Aura\" },\
  { id = 19746, name = \"Concentration Aura\" },\
  { id = 19876, name = \"Shadow Resistance Aura\" },\
  { id = 19888, name = \"Frost Resistance Aura\" },\
  { id = 19891, name = \"Fire Resistance Aura\" },\
  { id = 20218, name = \"Sanctity Aura\" },\
  { id = 32223, name = \"Crusader Aura\" },\
}\
\
aura_env.names = {}\
aura_env.icons = {}\
aura_env.byName = {}\
aura_env.cache = {}\
aura_env.lastCast = {}\
aura_env.text = \"\"\
\
local function SpellNameIcon(id)\
  if C_Spell and C_Spell.GetSpellInfo then\
    local info = C_Spell.GetSpellInfo(id)\
    if info then return info.name, info.iconID end\
  elseif GetSpellInfo then\
    local name, _, icon = GetSpellInfo(id)\
    return name, icon\
  end\
end\
\
for i, a in ipairs(aura_env.AURAS) do\
  local name, icon = SpellNameIcon(a.id)\
  if name and isSecret(name) then name = nil end\
  if icon and isSecret(icon) then icon = nil end\
  name = name or a.name\
  aura_env.names[i] = name\
  aura_env.icons[i] = icon\
  aura_env.byName[name] = i\
  aura_env.byName[a.name] = aura_env.byName[a.name] or i\
end\
\
local QUESTION = \"Interface\\\\Icons\\\\INV_Misc_QuestionMark\"\
\
function aura_env.Units()\
  local i, mode, n = 0, \"solo\", 0\
  if IsInRaid() then\
    mode, n = \"raid\", GetNumGroupMembers()\
  elseif IsInGroup() then\
    mode, n = \"party\", 5\
  end\
  return function()\
    i = i + 1\
    if mode == \"raid\" then\
      if i <= n then return \"raid\" .. i end\
    elseif mode == \"party\" then\
      if i == 1 then return \"player\" end\
      if i <= n then return \"party\" .. (i - 1) end\
    else\
      if i == 1 then return \"player\" end\
    end\
  end\
end\
\
-- true if the unit token belongs to the group iteration set\
function aura_env.IsGroupUnit(unit)\
  if type(unit) ~= \"string\" or isSecret(unit) then return false end\
  if IsInRaid() then\
    return unit:find(\"^raid%d+$\") ~= nil\
  elseif IsInGroup() then\
    return unit == \"player\" or unit:find(\"^party%d$\") ~= nil\
  end\
  return unit == \"player\"\
end\
\
local function IsPaladin(unit)\
  if B(UnitExists(unit)) ~= true then return false end\
  local _, class = UnitClass(unit)\
  if class == nil or isSecret(class) then return false end\
  return class == \"PALADIN\"\
end\
\
local function UnitGuidName(unit)\
  local guid = UnitGUID(unit)\
  if guid == nil or isSecret(guid) then return nil end\
  local name = UnitName(unit)\
  if name == nil or isSecret(name) then return guid, nil end\
  name = name:gsub(\"%-.*$\", \"\")\
  return guid, name\
end\
\
function aura_env.ScanUnit(unit)\
  if not IsPaladin(unit) then return end\
  local guid, name = UnitGuidName(unit)\
  if not guid then return end\
  local entry = aura_env.cache[guid]\
  if not entry then\
    if not name then return end\
    entry = { name = name }\
    aura_env.cache[guid] = entry\
  elseif name then\
    entry.name = name\
  end\
\
  if B(UnitIsConnected(unit)) ~= true or B(UnitIsVisible(unit)) ~= true then return end\
\
  local own, sawSecret\
  local foreign = {}\
  for i = 1, 40 do\
    local aura\
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then\
      aura = C_UnitAuras.GetAuraDataByIndex(unit, i, \"HELPFUL\")\
    else\
      local bname, bicon, _, _, _, _, bsource = UnitBuff(unit, i)\
      if bname then aura = { name = bname, icon = bicon, sourceUnit = bsource } end\
    end\
    if not aura then break end\
    if isSecret(aura) or isSecret(aura.name) then\
      sawSecret = true\
    else\
      local idx = aura_env.byName[aura.name]\
      if idx then\
        local icon = aura.icon\
        if icon and not isSecret(icon) and not aura_env.icons[idx] then\
          aura_env.icons[idx] = icon\
        end\
        local src = aura.sourceUnit\
        if src and not isSecret(src) and B(UnitIsUnit(src, unit)) == true then\
          own = idx\
          break\
        else\
          foreign[idx] = true\
        end\
      end\
    end\
  end\
\
  if own then\
    entry.auraIdx, entry.src = own, \"own\"\
    aura_env.lastCast[guid] = own\
  elseif sawSecret then\
    return -- keep last known\
  else\
    local last = aura_env.lastCast[guid]\
    if last and foreign[last] then\
      entry.auraIdx, entry.src = last, \"cast\"\
    elseif last then\
      entry.auraIdx, entry.src = last, \"cast\"\
    else\
      entry.auraIdx, entry.src = nil, nil\
    end\
  end\
end\
\
function aura_env.FullScan()\
  local present = {}\
  local units = {}\
  for unit in aura_env.Units() do\
    if IsPaladin(unit) then\
      local guid = UnitGuidName(unit)\
      if guid then\
        present[guid] = true\
        units[#units + 1] = unit\
      end\
    end\
  end\
  for guid in pairs(aura_env.cache) do\
    if not present[guid] then aura_env.cache[guid] = nil end\
  end\
  for guid in pairs(aura_env.lastCast) do\
    if not present[guid] then aura_env.lastCast[guid] = nil end\
  end\
  for _, unit in ipairs(units) do aura_env.ScanUnit(unit) end\
end\
\
function aura_env.OnCast(unit, spellID)\
  if not aura_env.IsGroupUnit(unit) or not IsPaladin(unit) then return end\
  if spellID == nil or isSecret(spellID) then return end\
  local name\
  if C_Spell and C_Spell.GetSpellName then\
    name = C_Spell.GetSpellName(spellID)\
  elseif GetSpellInfo then\
    name = GetSpellInfo(spellID)\
  end\
  if not name or isSecret(name) then return end\
  local idx = aura_env.byName[name]\
  if not idx then return end\
  local guid, pname = UnitGuidName(unit)\
  if not guid then return end\
  aura_env.lastCast[guid] = idx\
  local entry = aura_env.cache[guid]\
  if not entry then\
    if not pname then return end\
    entry = { name = pname }\
    aura_env.cache[guid] = entry\
  end\
  entry.auraIdx, entry.src = idx, \"cast\"\
end\
\
function aura_env.BuildText()\
  local byIdx, unknown, any = {}, {}, false\
  for _, entry in pairs(aura_env.cache) do\
    any = true\
    if entry.auraIdx then\
      local t = byIdx[entry.auraIdx]\
      if not t then t = {}; byIdx[entry.auraIdx] = t end\
      t[#t + 1] = entry.name\
    else\
      unknown[#unknown + 1] = entry.name\
    end\
  end\
  local lines = {}\
  for i = 1, #aura_env.AURAS do\
    local t = byIdx[i]\
    if t then\
      table.sort(t)\
      lines[#lines + 1] = \"|T\" .. (aura_env.icons[i] or QUESTION) .. \":16:16:0:0:64:64:4:60:4:60|t \" .. table.concat(t, \", \")\
    end\
  end\
  if #unknown > 0 then\
    table.sort(unknown)\
    lines[#lines + 1] = \"|T\" .. QUESTION .. \":16:16:0:0:64:64:4:60:4:60|t |cff9d9d9d\" .. table.concat(unknown, \", \") .. \"|r\"\
  end\
  aura_env.text = table.concat(lines, \"\\n\")\
  return any\
end",
        ["do_custom"] = true,
      },
      ["start"] = {
      },
    },
    ["alpha"] = 1,
    ["anchorFrameType"] = "SCREEN",
    ["anchorPoint"] = "CENTER",
    ["animation"] = {
      ["finish"] = {
        ["duration_type"] = "seconds",
        ["type"] = "none",
      },
      ["main"] = {
        ["duration_type"] = "seconds",
        ["type"] = "none",
      },
      ["start"] = {
        ["duration_type"] = "seconds",
        ["type"] = "none",
      },
    },
    ["authorOptions"] = {
    },
    ["automaticWidth"] = "Auto",
    ["color"] = {
      [1] = 1,
      [2] = 1,
      [3] = 1,
      [4] = 1,
    },
    ["conditions"] = {
    },
    ["config"] = {
    },
    ["customText"] = "function() return aura_env.text or \"\" end",
    ["customTextUpdate"] = "update",
    ["customTextUpdateThrottle"] = 0.25,
    ["displayText"] = "%c",
    ["fixedWidth"] = 200,
    ["font"] = "Friz Quadrata TT",
    ["fontSize"] = 14,
    ["frameStrata"] = 1,
    ["height"] = 20,
    ["id"] = "Paladin Auras (Raid)",
    ["information"] = {
    },
    ["internalVersion"] = 93,
    ["justify"] = "LEFT",
    ["load"] = {
      ["class"] = {
        ["multi"] = {
        },
      },
      ["size"] = {
        ["multi"] = {
        },
      },
      ["spec"] = {
        ["multi"] = {
        },
      },
    },
    ["outline"] = "OUTLINE",
    ["regionType"] = "text",
    ["selfPoint"] = "BOTTOM",
    ["shadowColor"] = {
      [1] = 0,
      [2] = 0,
      [3] = 0,
      [4] = 1,
    },
    ["shadowXOffset"] = 1,
    ["shadowYOffset"] = -1,
    ["subRegions"] = {
    },
    ["tocversion"] = 16001,
    ["triggers"] = {
      [1] = {
        ["trigger"] = {
          ["check"] = "event",
          ["custom"] = "function(event, ...)\
  local env = aura_env\
  if not env or not env.FullScan then return false end\
  -- note: pcall/xpcall are blocked in the ForeverAuras sandbox; errors go to its own error handler\
  -- while the client hides unit/aura data (combat, encounters) don't scan: keep showing the last known state.\
  -- WA_SECRET_STATE_UPDATE / PLAYER_REGEN_ENABLED trigger a full rescan once it lifts.\
  if env.Restricted() then\
    if env.shown == nil then env.shown = env.BuildText() end\
    return env.shown\
  end\
  if event == \"UNIT_AURA\" then\
    local unit = ...\
    if env.IsGroupUnit(unit) then env.ScanUnit(unit) end\
  elseif event == \"UNIT_SPELLCAST_SUCCEEDED\" then\
    local unit, _, spellID = ...\
    env.OnCast(unit, spellID)\
  else\
    -- STATUS (forced on load), GROUP_ROSTER_UPDATE, PLAYER_ENTERING_WORLD,\
    -- PLAYER_REGEN_ENABLED, WA_SECRET_STATE_UPDATE, OPTIONS\
    env.FullScan()\
  end\
  env.shown = env.BuildText()\
  return env.shown\
end",
          ["custom_type"] = "status",
          ["debuffType"] = "HELPFUL",
          ["event"] = "Health",
          ["events"] = "GROUP_ROSTER_UPDATE PLAYER_ENTERING_WORLD UNIT_AURA:group UNIT_SPELLCAST_SUCCEEDED:group PLAYER_REGEN_ENABLED WA_SECRET_STATE_UPDATE",
          ["names"] = {
          },
          ["spellIds"] = {
          },
          ["subeventPrefix"] = "SPELL",
          ["subeventSuffix"] = "_CAST_START",
          ["type"] = "custom",
          ["unit"] = "player",
        },
        ["untrigger"] = {
        },
      },
      ["activeTriggerMode"] = -10,
    },
    ["uid"] = "pAlAurAsRd1",
    ["width"] = 200,
    ["wordWrap"] = "WordWrap",
    ["xOffset"] = 0,
    ["yOffset"] = 0,
  },
  ["m"] = "d",
  ["s"] = "1.4.31",
  ["v"] = 1421,
}
