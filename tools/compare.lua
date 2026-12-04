-- Compare two ForeverAuras import strings (files): luajit tools/compare.lua out/import.txt live.txt [addonDir]
-- Wago re-encodes on save (adds url/version/semver), so compare decoded code, not bytes.
local ADDON = arg[3] or os.getenv("FOREVERAURAS_DIR") or "C:/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns/ForeverAuras/"
if not ADDON:match("[/\\]$") then ADDON = ADDON .. "/" end
local libs = {}
LibStub = setmetatable({ NewLibrary = function(_, m, n) local t = {}; libs[m] = t; return t end,
  GetLibrary = function(_, m) return libs[m] end }, { __call = function(_, m) return libs[m] end })
dofile(ADDON .. "Libs/LibDeflate/LibDeflate.lua"); dofile(ADDON .. "Libs/LibSerialize/LibSerialize.lua")
local LD, LS = libs["LibDeflate"], libs["LibSerialize"]
local function decode(path)
  local s = io.open(path):read("*a"):gsub("%s+$", "")
  local enc = s:match("^!WA:%d+!(.+)$")
  local ok, t = LS:Deserialize(LD:DecompressDeflate(LD:DecodeForPrint(enc)))
  assert(ok, t); return t
end
local a, b = decode(arg[1]), decode(arg[2])
local function same(x, y) return x == y and "same" or "DIFFERENT" end
print("uid", a.d.uid, b.d.uid)
print("init code", same(a.d.actions.init.custom, b.d.actions.init.custom))
print("trigger code", same(a.d.triggers[1].trigger.custom, b.d.triggers[1].trigger.custom))
print("events", same(a.d.triggers[1].trigger.events, b.d.triggers[1].trigger.events))
print("wago fields", b.d.url, b.d.version, b.d.semver)
