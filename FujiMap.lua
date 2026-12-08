--[[ FujiMap.lua — pure mapping logic (no Lightroom imports, so it can be tested
     outside Lightroom). Turns exiftool readings into a Develop settings table.

     Everything in CAL marked PROVISIONAL is a starting guess. The calibration
     shoot replaces those numbers; nothing else in the plugin needs to change. ]]

local M = {}

---------------------------------------------------------------------------
-- Lightroom Camera Matching profile names.
-- The active Look can override the underlying camera profile.
M.PROFILE_CANDIDATES = {
  forte_chrome = { "Camera FORTE CHROME" },
  provia         = { "Camera PROVIA/Standard", "Camera PROVIA/STANDARD" },
  velvia         = { "Camera Velvia/Vivid", "Camera Velvia/VIVID", "Camera VELVIA/Vivid" },
  astia          = { "Camera ASTIA/Soft", "Camera ASTIA/SOFT" },
  classic_chrome = { "Camera CLASSIC CHROME", "Camera Classic Chrome" },
  pro_neg_hi     = { "Camera PRO Neg. Hi", "Camera PRO Neg Hi" },
  pro_neg_std    = { "Camera PRO Neg. Std", "Camera PRO Neg Std" },
  classic_neg    = { "Camera CLASSIC Neg.", "Camera Classic Neg.", "Camera CLASSIC NEG." },
  eterna         = { "Camera ETERNA/Cinema", "Camera ETERNA/CINEMA", "Camera ETERNA" },
  eterna_bb      = { "Camera BLEACH BYPASS", "Camera ETERNA BLEACH BYPASS", "Camera ETERNA Bleach Bypass" },
  nostalgic_neg  = { "Camera NOSTALGIC Neg.", "Camera Nostalgic Neg.", "Camera NOSTALGIC NEG." },
  reala_ace      = { "Camera REALA ACE", "Camera Reala Ace" },
  acros          = { "Camera ACROS" },
  acros_r        = { "Camera ACROS+R FILTER", "Camera ACROS+R Filter", "Camera ACROS+R" },
  acros_ye       = { "Camera ACROS+Ye FILTER", "Camera ACROS+Ye Filter", "Camera ACROS+Ye" },
  acros_g        = { "Camera ACROS+G FILTER", "Camera ACROS+G Filter", "Camera ACROS+G" },
  mono           = { "Camera MONOCHROME", "Camera Monochrome" },
  mono_r         = { "Camera MONOCHROME+R FILTER", "Camera MONOCHROME+R Filter", "Camera MONOCHROME+R" },
  mono_ye        = { "Camera MONOCHROME+Ye FILTER", "Camera MONOCHROME+Ye Filter", "Camera MONOCHROME+Ye" },
  mono_g         = { "Camera MONOCHROME+G FILTER", "Camera MONOCHROME+G Filter", "Camera MONOCHROME+G" },
  sepia          = { "Camera Sepia" },
}

-- Full ordered list for a film sim: each name, then its " v2" variant
function M.profileCandidates(film)
  local out = {}
  for _, n in ipairs(M.PROFILE_CANDIDATES[film] or {}) do
    out[#out + 1] = n
    out[#out + 1] = n .. " v2"
  end
  return out
end

M.FILM_NAMES = {
  forte_chrome = "Forte Chrome",
  provia = "Provia", velvia = "Velvia", astia = "Astia",
  classic_chrome = "Classic Chrome", pro_neg_hi = "Pro Neg Hi",
  pro_neg_std = "Pro Neg Std", classic_neg = "Classic Neg",
  eterna = "Eterna", eterna_bb = "Eterna Bleach Bypass",
  nostalgic_neg = "Nostalgic Neg", reala_ace = "Reala Ace",
  acros = "Acros", acros_r = "Acros R", acros_ye = "Acros Ye", acros_g = "Acros G",
  mono = "Monochrome", mono_r = "Monochrome R", mono_ye = "Monochrome Ye",
  mono_g = "Monochrome G", sepia = "Sepia",
}

---------------------------------------------------------------------------
-- Calibration. Units:
--   curve offsets: output change (0–255) at each CURVE_INPUTS point,
--                  for the given step. Positive step = "harder".
--   Steps not listed are interpolated / extrapolated linearly; 0 is implied.
---------------------------------------------------------------------------
M.CURVE_INPUTS = { 0, 32, 64, 96, 128, 160, 192, 224, 255 }

M.CAL = {
  provisional = true,

  -- PROVISIONAL: replaced by fitted values from the calibration shoot
  highlight = {
    [ 1] = { 0, 0, 0, 0, 0,  2,  4,  4, 0 },
    [-1] = { 0, 0, 0, 0, 0, -2, -4, -4, 0 },
  },
  shadow = {
    [ 1] = { 0, -3, -5, -3, 0, 0, 0, 0, 0 },
    [-1] = { 0,  3,  5,  3, 0, 0, 0, 0, 0 },
  },

  vibrancePerStep = 6,   -- PROVISIONAL: Fuji Color step -> LR Vibrance
  clarityPerStep  = 6,   -- PROVISIONAL: Fuji Clarity step -> LR Clarity

  -- Starting points for comparison with matching camera JPEGs.
  sharpBase = 40, sharpStep = 8,
  nrPerStop = 4, nrMax = 40,
  priority = {Weak=-0.5, Strong=-1, Plus=-1.5},
  chrome = {Off=0, Weak=0.5, Strong=1},
  grainAmount = { Off=0, Weak=25, Strong=50 },
  grainSize = { Small=25, Large=50 },
  grainRoughness = { Weak=40, Strong=60 },
}

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
local function round(x) return math.floor(x + 0.5) end
local function clamp(x, lo, hi) if x < lo then return lo elseif x > hi then return hi end return x end

-- Leading signed number from strings like "+2 (hard)", "-1.5", "200%"
function M.num(s)
  if s == nil then return nil end
  if type(s) == "number" then return s end
  local n = tostring(s):match("^%s*([%+%-]?%d+%.?%d*)")
  return n and tonumber(n) or nil
end

local function word(s)  -- "Strong", "Weak", "Small", "Large", or nil
  if not s then return nil end
  local l = s:lower()
  if l == "off" then return "Off" end
  if l:find("strong") then return "Strong" end
  if l:find("weak") then return "Weak" end
  if l:find("large") then return "Large" end
  if l:find("small") then return "Small" end
  return nil
end

-- Offsets for a (possibly fractional) step from a sparse table, linear
-- between known steps, linear extrapolation beyond them. Step 0 = zeros.
function M.offsetsFor(tbl, step)
  local n = #M.CURVE_INPUTS
  local zeros = {}
  for i = 1, n do zeros[i] = 0 end
  if not step or step == 0 then return zeros end
  if tbl[step] then return tbl[step] end

  local keys = { 0 }
  for k in pairs(tbl) do keys[#keys + 1] = k end
  table.sort(keys)
  local function at(k) return k == 0 and zeros or tbl[k] end

  local a, b
  if step < keys[1] then a, b = keys[1], keys[2]
  elseif step > keys[#keys] then a, b = keys[#keys - 1], keys[#keys]
  else
    for i = 1, #keys - 1 do
      if step >= keys[i] and step <= keys[i + 1] then a, b = keys[i], keys[i + 1] break end
    end
  end
  if not a or not b then return zeros end
  local t = (step - a) / (b - a)
  local out, A, B = {}, at(a), at(b)
  for i = 1, n do out[i] = A[i] + (B[i] - A[i]) * t end
  return out
end

-- Point curve for LR (ToneCurvePV2012 = {x1,y1,x2,y2,...}); nil if flat
function M.buildCurve(hlStep, shStep)
  local hl = M.offsetsFor(M.CAL.highlight, hlStep)
  local sh = M.offsetsFor(M.CAL.shadow, shStep)
  local pts, flat, prevY = {}, true, -1
  for i, x in ipairs(M.CURVE_INPUTS) do
    local d = hl[i] + sh[i]
    if math.abs(d) >= 0.5 then flat = false end
    local y = clamp(round(x + d), 0, 255)
    if y <= prevY and x > 0 then y = math.min(prevY + 1, 255) end  -- keep monotonic
    prevY = y
    pts[#pts + 1] = x
    pts[#pts + 1] = y
  end
  if flat then return nil end
  return pts
end

---------------------------------------------------------------------------
-- Film simulation from exiftool FilmMode + Saturation (mono lives there)
---------------------------------------------------------------------------
function M.filmKey(filmMode, saturation)
  local sat = (saturation or ""):lower()
  local function filt(base)
    if sat:find("red") then return base .. "_r" end
    if sat:find("yellow") then return base .. "_ye" end
    if sat:find("green") then return base .. "_g" end
    return base
  end
  if sat:find("acros") then return filt("acros") end
  if sat:find("sepia") then return "sepia" end
  if sat:find("b&w") or sat:find("mono") then return filt("mono") end

  local f = (filmMode or ""):lower()
  if f == "" then return nil end
  if f:find("forte chrome") then return "forte_chrome" end
  if f:find("bleach") then return "eterna_bb" end
  if f:find("eterna") then return "eterna" end
  if f:find("nostalgic") then return "nostalgic_neg" end
  if f:find("reala") then return "reala_ace" end
  if f:find("classic chrome") then return "classic_chrome" end
  if f:find("classic neg") then return "classic_neg" end
  if f:find("pro neg") and f:find("hi") then return "pro_neg_hi" end
  if f:find("pro neg") then return "pro_neg_std" end
  if f:find("velvia") then return "velvia" end
  if f:find("astia") then return "astia" end
  if f:find("provia") or f == "standard" or f == "f0/standard" then return "provia" end
  return nil
end

function M.isMono(key) return key and (key:find("^acros") or key:find("^mono") or key == "sepia") and true or false end

local function step(value,lo,hi)
  local n=M.num(value)
  if n and n>=lo and n<=hi then return n end
end

function M.drValue(r)
  local v=M.num(r.DevelopmentDynamicRange) or M.num(r.AutoDynamicRange)
  if not v then v=M.num((r.DynamicRangeSetting or ""):match("(%d+)%%")) end
  return v
end

function M.developSettings(r,allowBlue)
  local C,s,notes=M.CAL,{},{}
  local function note(t) notes[#notes+1]=t end
  local film=M.filmKey(r.FilmMode,r.Saturation)
  if not film then
    note("Unknown film simulation. This file will be skipped.")
    return {settings=s,notes=notes}
  end
  s.CameraProfile=M.PROFILE_CANDIDATES[film][1]
  -- Use the camera multipliers once. Kelvin and the R/B grid are not LR units.
  if r.WhiteBalance or r.WhiteBalanceFineTune then s.WhiteBalance="As Shot" end

  -- Lightroom interprets the RAF exposure. Do not stack a fixed DR correction.
  local hl=step(r.HighlightTone,-2,4)
  local sh=step(r.ShadowTone,-2,4)
  local priority=r.DRangePriorityAuto or r.DRangePriorityFixed
  if C.priority[priority] then
    hl,sh=C.priority[priority],C.priority[priority]
    note("D Range Priority overrides the individual tone settings. Curve is approximate.")
  elseif r.DRangePriority and r.DRangePriority~="Off" then
    hl,sh=nil,nil
    note("Unknown D Range Priority strength. Curve left alone.")
  end
  if hl or sh then
    local curve=M.buildCurve(hl or 0,sh or 0)
    s.ToneCurvePV2012=curve or {0,0,255,255}
    s.ToneCurveName2012=curve and "Custom" or "Linear"
  end

  if not M.isMono(film) then
    -- Saturation is the Fuji input tag, also used for mono/filter identification.
    local col=step(r.Saturation,-4,4)
    if col then s.Vibrance=round(col*C.vibrancePerStep)
    elseif r.Saturation then note("Unrecognised Fuji Colour level. Vibrance left alone.") end
    local chrome=C.chrome[word(r.ColorChromeEffect)]
    if chrome then
      for channel,depth in pairs({Red=8,Orange=6,Yellow=6,Green=6}) do
        s["LuminanceAdjustment"..channel]=-depth*chrome
      end
    end
    local blue=C.chrome[word(r.ColorChromeFXBlue)]
    if blue then s.LuminanceAdjustmentBlue=-10*blue end
    if allowBlue==true and blue and blue>0 then s.SaturationAdjustmentBlue=6*blue end
  elseif (M.num(r.BWAdjustment) or 0)~=0 or (M.num(r.BWMagentaGreen) or 0)~=0 then
    note("Monochrome tint recorded only. Colour grading saturation is protected.")
  end

  local cl=M.num(r.Clarity)
  if cl and math.abs(cl)>=1000 then cl=cl/1000 end
  if step(cl,-5,5) then s.Clarity2012=round(cl*C.clarityPerStep) end
  local sharp=step(r.Sharpness,-4,4)
  if sharp then s.Sharpness=clamp(round(C.sharpBase+sharp*C.sharpStep),0,150) end

  -- Provisional ISO-dependent luminance smoothing. Leave chroma NR and AI alone.
  local nr=step(r.NoiseReduction,-4,4)
  local iso=M.num(r.ISO)
  if nr and iso and iso>0 then
    local stops=math.max(0,math.log(iso/100)/math.log(2))
    s.LuminanceSmoothing=clamp(round(stops*C.nrPerStop*(nr+4)/4),0,C.nrMax)
  elseif r.NoiseReduction then note("No usable ISO or numeric NR level. Noise reduction left alone.") end

  local raw=r.GrainEffectRoughness or r.GrainEffect
  local rough=word(raw)
  s.GrainAmount=C.grainAmount[rough]
  if s.GrainAmount and s.GrainAmount>0 then
    local size=word(r.GrainEffectSize) or word(raw:match("/(.+)$"))
    s.GrainSize=C.grainSize[size] or C.grainSize.Small
    s.GrainFrequency=C.grainRoughness[rough]
  end
  if r.LensModulationOptimizer=="On" then note("Fuji lens modulation has no direct Lightroom equivalent.") end
  return {settings=s,film=film,notes=notes,dr=M.drValue(r),hl=hl,sh=sh}
end

return M
