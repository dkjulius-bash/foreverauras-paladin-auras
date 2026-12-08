-- mock harness: secrets are tables whose metatable errors on index/eq/concat/arith
local SECRET_MT = {}
local function boom() error("touched a secret value", 2) end
SECRET_MT.__index = boom; SECRET_MT.__newindex = boom; SECRET_MT.__eq = boom
SECRET_MT.__concat = boom; SECRET_MT.__lt = boom; SECRET_MT.__le = boom; SECRET_MT.__add = boom; SECRET_MT.__len = boom
local function secret() return setmetatable({}, SECRET_MT) end
issecretvalue = function(v) return type(v) == "table" and getmetatable(v) == SECRET_MT end
issecrettable = function() return false end

local MODE = "normal"   -- normal | auras | identity
local roster = {
  raid1 = { guid = "G1", name = "Crinqe", class = "PALADIN", auras = { { name = "Retribution Aura", icon = 1, src = "raid1" } } },
  raid2 = { guid = "G2", name = "Kalindra", class = "PALADIN", auras = { { name = "Concentration Aura", icon = 2, src = "raid2" } } },
  raid3 = { guid = "G3", name = "Snedur", class = "PALADIN", auras = { { name = "Devotion Aura", icon = 3, src = "raid4" } } },
  raid4 = { guid = "G4", name = "Athicuz", class = "PALADIN", auras = { { name = "Devotion Aura", icon = 3, src = "raid4" } } },
  raid5 = { guid = "G5", name = "Mage", class = "MAGE", auras = {} },
}
local function S(v) if MODE == "identity" then return secret() end return v end
IsInRaid = function() return true end
IsInGroup = function() return true end
GetNumGroupMembers = function() return 5 end
GetRaidRosterInfo = function(n)
  local sub = n <= 2 and 1 or 2
  return "raid" .. n, 0, S(sub)
end
UnitExists = function(u) return roster[u] ~= nil end
UnitClass = function(u) return "x", S(roster[u].class) end
UnitGUID = function(u) return S(roster[u].guid) end
UnitName = function(u) return S(roster[u].name) end
UnitIsConnected = function() return true end
UnitIsVisible = function() return true end
UnitIsUnit = function(a, b) if MODE == "identity" then return secret() end return a == b end
C_Secrets = {
  ShouldAurasBeSecret = function() return MODE == "auras" end,
  ShouldUnitIdentityBeSecret = function() return MODE == "identity" end,
  CanCompareUnitTokens = function() return MODE ~= "identity" end,
  ShouldUnitAuraIndexBeSecret = function() return MODE == "auras" end,
}
C_Spell = {
  GetSpellInfo = function(id) return nil end,
  GetSpellName = function(id) return ({[465]="Devotion Aura",[7294]="Retribution Aura"})[id] end,
}
C_UnitAuras = { GetAuraDataByIndex = function(u, i)
  local a = roster[u].auras[i]; if not a then return nil end
  if MODE == "auras" then return { name = secret(), icon = secret(), sourceUnit = secret() } end
  return { name = a.name, icon = a.icon, sourceUnit = a.src }
end }
WeakAuras = { IsOptionsOpen = function() return false end }

local dir = arg[1]
local function read(f) local h = assert(io.open(dir .. f)); local s = h:read("*a"); h:close(); return s end
aura_env = {}
assert(loadstring(read("src/init.lua")))()
local trigger = assert(loadstring("return " .. read("src/trigger.lua")))()
local function run(label, ev, ...)
  local ok, res = pcall(trigger, ev, ...)
  print(("[%s] %s ok=%s shown=%s"):format(MODE, label, tostring(ok), tostring(res)))
  if not ok then print("  ERROR:", res) end
  print("  " .. (aura_env.text:gsub("|T[^|]*|t", "[i]"):gsub("\n", "\n  ")))
end
run("status", "STATUS")
MODE = "auras";    run("unit_aura in combat", "UNIT_AURA", "raid2"); run("roster in combat", "GROUP_ROSTER_UPDATE")
MODE = "identity"; run("unit_aura identity", "UNIT_AURA", "raid1"); run("roster identity", "GROUP_ROSTER_UPDATE"); run("cast identity", "UNIT_SPELLCAST_SUCCEEDED", "raid3", "x", 465)
MODE = "normal";   run("regen", "PLAYER_REGEN_ENABLED"); run("cast", "UNIT_SPELLCAST_SUCCEEDED", "raid3", "x", 465)

-- ===== plain-mode scenario checks (party, fresh aura_env per scenario) =====
local failed = 0
local function check(label, cond)
  print((cond and "PASS " or "FAIL ") .. label)
  if not cond then failed = failed + 1 end
end
MODE = "normal"
local now, canCompare, visible = 100, true, {}
local party
IsInRaid = function() return false end
IsInGroup = function() return true end
GetTime = function() return now end
UnitExists = function(u) return party[u] ~= nil end
UnitClass = function(u) return "x", party[u].class end
UnitGUID = function(u) return party[u] and party[u].guid end
UnitName = function(u) return party[u].name end
UnitIsVisible = function(u) return visible[u] ~= false end
UnitIsUnit = function(a, b) return a == b end
C_Secrets.CanCompareUnitTokens = function() return canCompare end
C_Secrets.ShouldUnitIdentityBeSecret = function() return false end
C_Secrets.ShouldAurasBeSecret = function() return false end
C_Secrets.ShouldUnitAuraIndexBeSecret = function() return false end
C_UnitAuras.GetAuraDataByIndex = function(u, i)
  local a = party[u].auras[i]; if not a then return nil end
  return { name = a.name, icon = a.icon, sourceUnit = a.src }
end
local function pal(guid, name, auras) return { guid = guid, name = name, class = "PALADIN", auras = auras or {} } end
local function fresh(p)
  party, now, canCompare, visible = p, 100, true, {}
  aura_env = {}
  assert(loadstring(read("src/init.lua")))()
  aura_env.FullScan(); aura_env.BuildText()
end
local function plain() return (aura_env.text:gsub("|T[^|]*|t ", "")) end
local function lineFor(name) for l in plain():gmatch("[^\n]+") do if l:find(name, 1, true) then return l end end end
local DEV = { name = "Devotion Aura", icon = 3 }

-- (a) own buff, tokens not comparable -> GUID fallback / same-token shortcut
do
  fresh({ player = pal("P", "Me"), party1 = pal("A", "Alleth", { { name = "Concentration Aura", icon = 2, src = "party1" } }) })
  canCompare = false
  aura_env.FullScan()
  local e = aura_env.cache["A"]
  check("(a) own resolved when CanCompareUnitTokens=false", e.auraIdx == aura_env.byName["Concentration Aura"] and e.src == "own")
end
-- (b) only the player's Devotion carried -> shared
do
  fresh({ player = pal("P", "Me", { { name = "Devotion Aura", icon = 3, src = "player" } }),
          party1 = pal("A", "Alleth", { { name = "Devotion Aura", icon = 3, src = "player" } }) })
  local e = aura_env.cache["A"]
  check("(b) shared inference idx", e.auraIdx == aura_env.byName["Devotion Aura"])
  check("(b) shared src", e.src == "shared")
  check("(b) no lastCast written", aura_env.lastCast["A"] == nil)
  aura_env.BuildText()
  check("(b) listed", lineFor("Alleth") ~= nil)
end
-- (c) two different foreign auras -> unknown
do
  fresh({ player = pal("P", "Me"), party2 = pal("B", "Other"),
          party1 = pal("A", "Alleth", { { name = "Devotion Aura", icon = 3, src = "player" }, { name = "Retribution Aura", icon = 1, src = "party2" } }) })
  local e = aura_env.cache["A"]
  check("(c) ambiguous stays unknown", e.auraIdx == nil)
  check("(c) undetected left out", lineFor("Alleth") == nil and not plain():find("?", 1, true))
  check("(c) detected-nothing hides", aura_env.BuildText() == (lineFor("Me") ~= nil))
end
-- (d) not visible first, then visible; throttled retry
do
  party = { player = pal("P", "Me"), party1 = pal("A", "Alleth") }
  now, canCompare, visible = 100, true, { party1 = false }
  aura_env = {}
  assert(loadstring(read("src/init.lua")))()
  aura_env.FullScan(); aura_env.BuildText()
  check("(d) unresolved initially, not listed", aura_env.cache["A"].auraIdx == nil and lineFor("Alleth") == nil)
  party.party1.auras = { { name = "Concentration Aura", icon = 2, src = "party1" } }
  visible.party1 = true
  now = 101; aura_env.RetryUnresolved()          -- first call: lastRetry=0 so it fires
  check("(d) resolved after retry", aura_env.cache["A"].auraIdx == aura_env.byName["Concentration Aura"])
  -- throttle: make it unresolved again and call <2s later
  aura_env.cache["A"].auraIdx = nil
  now = 102; aura_env.RetryUnresolved()
  check("(d) no rescan within 2s", aura_env.cache["A"].auraIdx == nil)
  now = 103.5; aura_env.RetryUnresolved()
  check("(d) rescan after >=2s", aura_env.cache["A"].auraIdx ~= nil)
end

-- (e) raid path: per-party lines. raid units raid1..raidN; `raidPlayer` says which one is "player"
local raidMode, raidPlayer, raidN = false, "raid1", 0
local function resolve(u) if u == "player" then u = raidPlayer end; return party[u] end
do
  local partyExists, partyClass, partyGUID, partyName = UnitExists, UnitClass, UnitGUID, UnitName
  local partyIsUnit, partyAuras = UnitIsUnit, C_UnitAuras.GetAuraDataByIndex
  local partyInRaid, partyNum = IsInRaid, GetNumGroupMembers
  IsInRaid = function() if raidMode then return true end return partyInRaid() end
  GetNumGroupMembers = function() if raidMode then return raidN end return partyNum() end
  GetRaidRosterInfo = function(n)
    local p = party["raid" .. n]; if not p then return nil end
    return p.name, 0, p.subSecret and secret() or p.sub
  end
  UnitExists = function(u) if raidMode then return resolve(u) ~= nil end return partyExists(u) end
  UnitClass = function(u) if raidMode then return "x", resolve(u).class end return partyClass(u) end
  UnitGUID = function(u) if raidMode then return resolve(u).guid end return partyGUID(u) end
  UnitName = function(u) if raidMode then return resolve(u).name end return partyName(u) end
  UnitIsUnit = function(a, b)
    if raidMode then
      local x, y = resolve(a), resolve(b)
      return x ~= nil and x == y
    end
    return partyIsUnit(a, b)
  end
  C_UnitAuras.GetAuraDataByIndex = function(u, i)
    if not raidMode then return partyAuras(u, i) end
    local a = resolve(u).auras[i]; if not a then return nil end
    return { name = a.name, icon = a.icon, sourceUnit = a.src }
  end
end
local RET = { name = "Retribution Aura", icon = 1 }
local CON = { name = "Concentration Aura", icon = 2 }
-- list of { name, sub, aura, subSecret }; unit i = raid<i>; own aura buff sourced from the paladin itself
local function raid(list, player)
  local p = {}
  for i, e in ipairs(list) do
    local u = "raid" .. i
    local auras = e.aura and { { name = e.aura.name, icon = e.aura.icon, src = u } } or {}
    p[u] = { guid = "R" .. i, name = e.name, class = e.class or "PALADIN", auras = auras, sub = e.sub, subSecret = e.subSecret }
  end
  raidMode, raidPlayer, raidN = true, player or "raid1", #list
  fresh(p)
end
local function lines() local t = {}; for l in plain():gmatch("[^\n]+") do t[#t + 1] = l end; return t end
local function noColour(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

-- e1: same aura, different subgroups
do
  raid({ { name = "Crinqe", sub = 1, aura = DEV }, { name = "Athicuz", sub = 2, aura = DEV } })
  local l = lines()
  check("(e1) two lines", #l == 2)
  check("(e1) G1 first with Crinqe", l[1] and noColour(l[1]) == "G1 Crinqe")
  check("(e1) G2 second with Athicuz", l[2] and noColour(l[2]) == "G2 Athicuz")
end
-- e2: same subgroup, different auras -> one line, AURAS order, two-space separators
do
  raid({ { name = "Kalindra", sub = 3, aura = CON }, { name = "Gejladin", sub = 3, aura = RET }, { name = "Snedur", sub = 3, aura = DEV } })
  local l = lines()
  check("(e2) single line", #l == 1)
  check("(e2) AURAS order, two-space separated", l[1] and noColour(l[1]) == "G3 Snedur  Gejladin  Kalindra")
end
-- e3: own subgroup gold, others grey
do
  raid({ { name = "Crinqe", sub = 1, aura = DEV }, { name = "Athicuz", sub = 2, aura = DEV } }, "raid2")
  check("(e3) myGroup detected", aura_env.myGroup == 2)
  local l = lines()
  check("(e3) other group grey", l[1] and l[1]:find("|cffaaaaaaG1|r", 1, true) == 1)
  check("(e3) own group gold", l[2] and l[2]:find("|cffffd100G2|r", 1, true) == 1)
end
-- e4: secret subgroup -> G? line, last
do
  raid({ { name = "Crinqe", sub = 1, aura = DEV }, { name = "Mystery", subSecret = true, aura = RET }, { name = "Athicuz", sub = 2, aura = DEV } })
  local l = lines()
  check("(e4) three lines", #l == 3)
  check("(e4) G? is last and holds the paladin", l[3] and noColour(l[3]) == "G? Mystery")
end
-- e5: subgroup move picked up by FullScan
do
  raid({ { name = "Crinqe", sub = 1, aura = DEV }, { name = "Athicuz", sub = 2, aura = DEV } })
  party.raid1.sub = 4
  aura_env.FullScan(); aura_env.BuildText()
  local l = lines()
  check("(e5) moved to G4", l[2] and noColour(l[2]) == "G4 Crinqe" and noColour(l[1]) == "G2 Athicuz")
end
-- e6: party path has no group labels
do
  raidMode = false
  fresh({ player = pal("P", "Me", { { name = "Devotion Aura", icon = 3, src = "player" } }),
          party1 = pal("A", "Alleth", { { name = "Concentration Aura", icon = 2, src = "party1" } }) })
  check("(e6) party text has lines", plain() ~= "")
  check("(e6) no G<n> label in party path", not plain():find("G%d") and not plain():find("G?", 1, true))
end
if failed > 0 then print(failed .. " scenario check(s) FAILED"); os.exit(1) end
print("all scenario checks passed")
