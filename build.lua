-- Run: luajit build.lua [path/to/AddOns/ForeverAuras/]   (from this directory)
-- The ForeverAuras addon folder supplies LibSerialize + LibDeflate. Defaults to the standard Windows install;
-- override with the first argument or the FOREVERAURAS_DIR environment variable.
local ADDON = arg[1] or os.getenv("FOREVERAURAS_DIR")
  or "C:/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns/ForeverAuras/"
if not ADDON:match("[/\\]$") then ADDON = ADDON .. "/" end

-- Minimal LibStub shim (libs fall back to private tables if the lib exists already)
local libs = {}
LibStub = setmetatable({
  NewLibrary = function(self, major, minor)
    if libs[major] and libs[major].minor >= minor then return nil end
    local t = {}
    libs[major] = { lib = t, minor = minor }
    return t
  end,
  GetLibrary = function(self, major, silent)
    local l = libs[major]
    if l then return l.lib, l.minor end
  end,
}, { __call = function(self, major, silent) local l = libs[major]; return l and l.lib end })

local LibDeflate = dofile(ADDON .. "Libs/LibDeflate/LibDeflate.lua")
local LibSerialize = dofile(ADDON .. "Libs/LibSerialize/LibSerialize.lua")
assert(LibDeflate and LibSerialize, "libs failed to load")

local function read(p)
  local f = assert(io.open(p, "rb")); local s = f:read("*a"); f:close()
  return (s:gsub("\r\n", "\n"):gsub("%s+$", ""))
end
local init, trigger, text = read("src/init.lua"), read("src/trigger.lua"), read("src/text.lua")

-- syntax checks, wrapped like WA does
assert(loadstring("return function() " .. init .. "\n end", "init"))
assert(loadstring("return " .. trigger, "trigger"))
assert(loadstring("return " .. text, "text"))

-- Stable uid: ForeverAuras/Wago match updates to an installed aura by uid, so it must not change between builds.
local uid = "pAlAurAsRd1"

local data = {
  id = "Paladin Auras (Raid)",
  uid = uid,
  internalVersion = 93,
  tocversion = 16001,
  regionType = "text",
  displayText = "%c",
  customText = text,
  customTextUpdate = "update",
  customTextUpdateThrottle = 0.25,
  outline = "OUTLINE",
  color = { 1, 1, 1, 1 },
  justify = "LEFT",
  selfPoint = "BOTTOMLEFT", -- auto-width text: pin the left edge so longer lines grow to the right
  anchorPoint = "CENTER",
  anchorFrameType = "SCREEN",
  xOffset = 0,
  yOffset = 0,
  font = "Friz Quadrata TT",
  fontSize = 14,
  frameStrata = 1,
  automaticWidth = "Auto",
  fixedWidth = 200,
  wordWrap = "WordWrap",
  shadowColor = { 0, 0, 0, 1 },
  shadowXOffset = 1,
  shadowYOffset = -1,
  alpha = 1,
  width = 200,
  height = 20,
  config = {},
  authorOptions = {},
  information = {},
  subRegions = {},
  conditions = {},
  load = {
    size = { multi = {} },
    spec = { multi = {} },
    class = { multi = {} },
  },
  actions = {
    init = { do_custom = true, custom = init },
    start = {},
    finish = {},
  },
  animation = {
    start = { type = "none", duration_type = "seconds" },
    main = { type = "none", duration_type = "seconds" },
    finish = { type = "none", duration_type = "seconds" },
  },
  triggers = {
    activeTriggerMode = -10,
    {
      trigger = {
        type = "custom",
        custom_type = "status",
        check = "event",
        events = "GROUP_ROSTER_UPDATE PLAYER_ENTERING_WORLD UNIT_AURA:group UNIT_SPELLCAST_SUCCEEDED:group PLAYER_REGEN_ENABLED WA_SECRET_STATE_UPDATE",
        custom = trigger,
        event = "Health",
        subeventPrefix = "SPELL",
        subeventSuffix = "_CAST_START",
        spellIds = {},
        names = {},
        unit = "player",
        debuffType = "HELPFUL",
      },
      untrigger = {},
    },
  },
}

local transmit = { m = "d", d = data, v = 1421, s = "1.4.31" }
local serialized = LibSerialize:SerializeEx({ errorOnUnserializableType = false }, transmit)
local compressed = LibDeflate:CompressDeflate(serialized, { level = 9 })
local str = "!WA:2!" .. LibDeflate:EncodeForPrint(compressed)

os.execute('mkdir out 2>nul')
local f = assert(io.open("out/import.txt", "wb")); f:write(str); f:close()

-- round trip
local enc = str:match("^!WA:2!(.+)$")
local dec = assert(LibDeflate:DecodeForPrint(enc), "decode failed")
local dc = assert(LibDeflate:DecompressDeflate(dec), "decompress failed")
local ok, out = LibSerialize:Deserialize(dc)
assert(ok, "deserialize failed")

local function deepEq(a, b, path)
  if type(a) ~= type(b) then error("type mismatch at " .. path) end
  if type(a) ~= "table" then
    if a ~= b then error("value mismatch at " .. path) end
    return true
  end
  for k, v in pairs(a) do deepEq(v, b[k], path .. "." .. tostring(k)) end
  for k in pairs(b) do if a[k] == nil then error("extra key at " .. path .. "." .. tostring(k)) end end
  return true
end
deepEq(transmit, out, "root")

local function dump(v, indent, buf)
  indent = indent or ""
  if type(v) == "table" then
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(x, y)
      if type(x) == type(y) then return x < y end
      return type(x) == "number"
    end)
    buf[#buf + 1] = "{\n"
    for _, k in ipairs(keys) do
      buf[#buf + 1] = indent .. "  [" .. (type(k) == "string" and string.format("%q", k) or tostring(k)) .. "] = "
      dump(v[k], indent .. "  ", buf)
      buf[#buf + 1] = ",\n"
    end
    buf[#buf + 1] = indent .. "}"
  elseif type(v) == "string" then
    buf[#buf + 1] = string.format("%q", v)
  else
    buf[#buf + 1] = tostring(v)
  end
end
local buf = { "return " }
dump(out, "", buf)
local df = assert(io.open("out/decoded.lua", "wb")); df:write(table.concat(buf), "\n"); df:close()

print("OK: wrote out/import.txt, length " .. #str)
