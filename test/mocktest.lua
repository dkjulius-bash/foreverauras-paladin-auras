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
