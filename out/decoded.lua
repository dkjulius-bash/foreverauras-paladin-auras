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
local isSecretTable = issecrettable or function() return false end\
\
-- Secret check that runs BEFORE any other use of a value (even `v == nil` or `if v` can error on a\
-- secret). type() is safe on secrets (it reports the underlying type).\
local function S(v)\
  if isSecret(v) then return true end\
  if type(v) == \"table\" and isSecretTable(v) then return true end\
  return false\
end\
aura_env.S = S\
\
-- typed, secret-safe readers: return the plain value, or nil if secret / wrong type\
local function B(v)\
  if S(v) or type(v) ~= \"boolean\" then return nil end\
  return v\
end\
local function Str(v)\
  if S(v) or type(v) ~= \"string\" then return nil end\
  return v\
end\
local function Num(v)\
  if S(v) or type(v) ~= \"number\" then return nil end\
  return v\
end\
aura_env.B = B\
\
-- per-unit identity restriction (instances): UnitClass/UnitGUID/UnitIsUnit may be secret or refuse\
local function IdentityHidden(unit)\
  local f = C_Secrets and C_Secrets.ShouldUnitIdentityBeSecret\
  if not f then return false end\
  local r = f(unit)\
  if S(r) then return true end\
  return r == true\
end\
\
-- per-slot aura restriction\
local function AuraSlotHidden(unit, index)\
  local f = C_Secrets and C_Secrets.ShouldUnitAuraIndexBeSecret\
  if not f then return false end\
  local r = f(unit, index, \"HELPFUL\")\
  if S(r) then return true end\
  return r == true\
end\
\
-- \"is aura source `src` this same unit?\" -> true / false / nil (unknown)\
local function SameUnit(src, unit)\
  if src == unit then return true end\
  local r\
  local can = C_Secrets and C_Secrets.CanCompareUnitTokens\
  local ok = true\
  if can then\
    ok = can(src, unit)\
    if S(ok) or ok ~= true then ok = false end\
  end\
  if ok then r = B(UnitIsUnit(src, unit)) end\
  if r ~= nil then return r end\
  if not IdentityHidden(src) and not IdentityHidden(unit) then\
    local a, b = Str(UnitGUID(src)), Str(UnitGUID(unit))\
    if a and b then return a == b end\
  end\
  return nil\
end\
\
-- true while the client hides aura/unit data from addons (combat, encounters)\
function aura_env.Restricted()\
  if C_Secrets and C_Secrets.ShouldAurasBeSecret then\
    local s = C_Secrets.ShouldAurasBeSecret()\
    if S(s) then return true end\
    return s == true\
  end\
  if WeakAuras and WeakAuras.IsSecretStateActive then\
    local s = WeakAuras.IsSecretStateActive()\
    if not S(s) then return s == true end\
    return true\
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
-- aura_env.myGroup: the player's own raid subgroup, set by FullScan\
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
  name = Str(name) or a.name\
  icon = Num(icon) or Str(icon)\
  aura_env.names[i] = name\
  aura_env.icons[i] = icon\
  aura_env.byName[name] = i\
  aura_env.byName[a.name] = aura_env.byName[a.name] or i\
end\
\
function aura_env.Units()\
  local i, mode, n = 0, \"solo\", 0\
  if IsInRaid() then\
    mode, n = \"raid\", Num(GetNumGroupMembers()) or 0\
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
  if S(unit) or type(unit) ~= \"string\" then return false end\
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
  return Str(class) == \"PALADIN\"\
end\
\
local function UnitGuidName(unit)\
  local guid = Str(UnitGUID(unit))\
  if not guid then return nil end\
  local name = Str(UnitName(unit))\
  if not name then return guid, nil end\
  name = name:gsub(\"%-.*$\", \"\")\
  return guid, name\
end\
\
-- raid subgroup (party number 1-8) of a raid unit token; nil outside a raid or when unknown\
local function UnitSubgroup(unit)\
  if not IsInRaid() or not GetRaidRosterInfo then return nil end\
  local n = type(unit) == \"string\" and tonumber(unit:match(\"^raid(%d+)$\"))\
  if not n then return nil end\
  local _, _, sub = GetRaidRosterInfo(n)\
  return Num(sub)\
end\
\
function aura_env.ScanUnit(unit)\
  -- identity hidden: we can't tell who this is or whose buffs are whose; keep the cache as-is\
  if IdentityHidden(unit) then return end\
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
  local g = UnitSubgroup(unit); if g then entry.group = g end\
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
      if S(bname) then aura = bname\
      elseif bname ~= nil then aura = { name = bname, icon = bicon, sourceUnit = bsource } end\
    end\
    if S(aura) then\
      sawSecret = true\
    elseif aura == nil then\
      break\
    elseif type(aura) ~= \"table\" or AuraSlotHidden(unit, i) then\
      sawSecret = true\
    else\
      local aname = aura.name\
      if S(aname) then\
        sawSecret = true\
      else\
        local idx = type(aname) == \"string\" and aura_env.byName[aname]\
        if idx then\
          local icon = Num(aura.icon) or Str(aura.icon)\
          if icon and not aura_env.icons[idx] then\
            aura_env.icons[idx] = icon\
          end\
          local src = Str(aura.sourceUnit)\
          local same = src and SameUnit(src, unit)\
          if same == true then\
            own = idx\
            break\
          elseif same == nil and src then\
            sawSecret = true -- can't attribute this buff; don't overwrite cache from it\
          else\
            foreign[idx] = true -- different unit (same == false) or no source\
          end\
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
    if last then\
      entry.auraIdx, entry.src = last, \"cast\"\
    else\
      -- auras are party-wide and the same aura type doesn't stack: a paladin carrying exactly one other paladin's aura (necessarily a party member's) is assumed to run that type too\
      local only, count = nil, 0\
      for idx in pairs(foreign) do only, count = idx, count + 1 end\
      if count == 1 then\
        entry.auraIdx, entry.src = only, \"shared\"\
      else\
        entry.auraIdx, entry.src = nil, nil\
      end\
    end\
  end\
end\
\
function aura_env.FullScan()\
  local present = {}\
  local units = {}\
  local anyHidden = false\
  for unit in aura_env.Units() do\
    if IdentityHidden(unit) then\
      anyHidden = true\
    else\
      if IsInRaid() and SameUnit(unit, \"player\") == true then\
        local g = UnitSubgroup(unit)\
        if g then aura_env.myGroup = g end\
      end\
      if IsPaladin(unit) then\
        local guid = UnitGuidName(unit)\
        if guid then\
          present[guid] = true\
          units[#units + 1] = unit\
        end\
      end\
    end\
  end\
  -- only prune departed paladins when every group member was identifiable\
  if not anyHidden then\
    for guid in pairs(aura_env.cache) do\
      if not present[guid] then aura_env.cache[guid] = nil end\
    end\
    for guid in pairs(aura_env.lastCast) do\
      if not present[guid] then aura_env.lastCast[guid] = nil end\
    end\
  end\
  for _, unit in ipairs(units) do aura_env.ScanUnit(unit) end\
end\
\
function aura_env.OnCast(unit, spellID)\
  if not aura_env.IsGroupUnit(unit) or IdentityHidden(unit) or not IsPaladin(unit) then return end\
  spellID = Num(spellID)\
  if not spellID then return end\
  local name\
  if C_Spell and C_Spell.GetSpellName then\
    name = C_Spell.GetSpellName(spellID)\
  elseif GetSpellInfo then\
    name = GetSpellInfo(spellID)\
  end\
  name = Str(name)\
  if not name then return end\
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
  local g = UnitSubgroup(unit); if g then entry.group = g end\
  entry.auraIdx, entry.src = idx, \"cast\"\
end\
\
local function AuraLabel(i)\
  local icon = aura_env.icons[i]\
  return icon and (\"|T\" .. icon .. \":16:16:0:0:64:64:4:60:4:60|t \") or (aura_env.names[i] .. \": \")\
end\
\
-- only paladins whose aura was detected are listed; undetected ones are left out (no \"?\" line).\
-- returns true when at least one aura line exists, so the display hides when nothing is detected.\
-- in a raid: one line per party (auras are party-wide); otherwise one line per aura.\
function aura_env.BuildText()\
  local lines = {}\
  if IsInRaid() then\
    local byGroup, groups = {}, {}\
    for _, entry in pairs(aura_env.cache) do\
      if entry.auraIdx then\
        local g = entry.group or 0\
        local byIdx = byGroup[g]\
        if not byIdx then\
          byIdx = {}; byGroup[g] = byIdx\
          groups[#groups + 1] = g\
        end\
        local t = byIdx[entry.auraIdx]\
        if not t then t = {}; byIdx[entry.auraIdx] = t end\
        t[#t + 1] = entry.name\
      end\
    end\
    -- ascending group number, unknown (0) last\
    table.sort(groups, function(a, b)\
      if a == 0 then return false end\
      if b == 0 then return true end\
      return a < b\
    end)\
    for _, g in ipairs(groups) do\
      local byIdx = byGroup[g]\
      local segs = {}\
      for i = 1, #aura_env.AURAS do\
        local t = byIdx[i]\
        if t then\
          table.sort(t)\
          segs[#segs + 1] = AuraLabel(i) .. table.concat(t, \", \")\
        end\
      end\
      local colour = (g ~= 0 and g == aura_env.myGroup) and \"|cffffd100\" or \"|cffaaaaaa\"\
      local tag = g == 0 and \"G?\" or (\"G\" .. g)\
      lines[#lines + 1] = colour .. tag .. \"|r \" .. table.concat(segs, \"  \")\
    end\
    aura_env.text = table.concat(lines, \"\\n\")\
    return #lines > 0\
  end\
  local byIdx = {}\
  for _, entry in pairs(aura_env.cache) do\
    if entry.auraIdx then\
      local t = byIdx[entry.auraIdx]\
      if not t then t = {}; byIdx[entry.auraIdx] = t end\
      t[#t + 1] = entry.name\
    end\
  end\
  for i = 1, #aura_env.AURAS do\
    local t = byIdx[i]\
    if t then\
      table.sort(t)\
      lines[#lines + 1] = AuraLabel(i) .. table.concat(t, \", \")\
    end\
  end\
  aura_env.text = table.concat(lines, \"\\n\")\
  return #lines > 0\
end\
\
aura_env.lastRetry = 0\
\
-- re-scan while some paladin is unresolved (e.g. was out of range when the group formed)\
function aura_env.RetryUnresolved()\
  local now = Num(GetTime()) or 0\
  if now - aura_env.lastRetry < 2 then return end\
  aura_env.lastRetry = now\
  if aura_env.Restricted() then return end\
  for _, entry in pairs(aura_env.cache) do\
    if entry.auraIdx == nil then\
      aura_env.FullScan()\
      aura_env.shown = aura_env.BuildText()\
      return\
    end\
  end\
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
    ["customText"] = "function() if aura_env.RetryUnresolved then aura_env.RetryUnresolved() end return aura_env.text or \"\" end",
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
    ["selfPoint"] = "BOTTOMLEFT",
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
