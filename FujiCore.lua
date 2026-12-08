--[[ FujiCore.lua — Lightroom side: run exiftool, apply settings. ]]

local LrApplication   = import 'LrApplication'
local LrDialogs       = import 'LrDialogs'
local LrFileUtils     = import 'LrFileUtils'
local LrPathUtils     = import 'LrPathUtils'
local LrProgressScope = import 'LrProgressScope'
local LrTasks         = import 'LrTasks'

local LrLogger        = import 'LrLogger'
local Map = require 'FujiMap'

-- Debug log: ~/Documents/LrClassicLogs/FujiSettings.log
local lrlog = LrLogger('FujiSettings')
lrlog:enable('logfile')
-- Also write our own copy into ~/Documents/LrClassicLogs (location is predictable)
local log = {}
function log:info(msg)
  lrlog:info(msg)
  local ok = pcall(function()
    local dir = LrPathUtils.child(LrPathUtils.getStandardFilePath("documents"), "LrClassicLogs")
    LrFileUtils.createAllDirectories(dir)
    local f = io.open(LrPathUtils.child(dir, "FujiSettings-debug.log"), "a")
    if f then f:write(os.date("%H:%M:%S "), msg, "\n") f:close() end
  end)
end

local function dump(v, depth)
  depth = depth or 0
  if type(v) ~= "table" then return tostring(v) end
  if depth > 2 then return "{...}" end
  local parts = {}
  for k, x in pairs(v) do
    local sv = type(x) == "table" and dump(x, depth + 1) or tostring(x)
    if #sv > 80 then sv = sv:sub(1, 80) .. "…" end
    parts[#parts + 1] = tostring(k) .. "=" .. sv
  end
  table.sort(parts)
  return "{" .. table.concat(parts, ", ") .. "}"
end

local function state(photo, label)
  local d = photo:getDevelopSettings() or {}
  log:info(label .. " | CameraProfile=" .. tostring(d.CameraProfile) .. " | Look=" .. dump(d.Look))
end

local M = {}
local prefs = (import "LrPrefs").prefsForPlugin()
local function blueEnabled() return prefs.blueBoost ~= false end
M.dump = dump

M.APPLIED_KEYWORD = "Fuji Settings Applied"

local function toolPath(platform,name)
  return LrPathUtils.child(LrPathUtils.child(LrPathUtils.child(_PLUGIN.path,"tools"),platform),name)
end

-- Order matters: output columns follow this list
M.TAGS = {
  "Directory", "FileName", "Model", "FilmMode", "Saturation", "HighlightTone", "ShadowTone",
  "DevelopmentDynamicRange", "AutoDynamicRange", "DynamicRangeSetting",
  "GrainEffectRoughness", "GrainEffectSize", "GrainEffect",
  "ColorChromeEffect", "ColorChromeFXBlue", "Clarity", "Rating", "ISO",
  "Sharpness", "NoiseReduction", "WhiteBalance", "WhiteBalanceFineTune", "ColorTemperature",
  "DRangePriority", "DRangePriorityAuto", "DRangePriorityFixed", "BWAdjustment", "BWMagentaGreen",
  "LensModulationOptimizer", "CropMode", "DynamicRange", "IQPriorityNoiseReduction",
}

function M.findExiftool()
  if WIN_ENV then
    local path=toolPath("win","exiftool.exe")
    if LrFileUtils.exists(path) and LrFileUtils.exists(toolPath("win","exiftool_files")) then return path end
  else
    local bundled=toolPath("mac","exiftool")
    if LrFileUtils.exists(bundled) and LrFileUtils.exists("/usr/bin/perl") then return bundled end
    for _,path in ipairs({"/opt/homebrew/bin/exiftool","/usr/local/bin/exiftool","/usr/bin/exiftool"}) do
      if LrFileUtils.exists(path) then return path end
    end
  end
end

function M.requireExiftool()
  local exe=M.findExiftool()
  if not exe then
    LrDialogs.message("ExifTool unavailable",
      "Extract the complete FujiSettings.lrplugin folder, including tools, then reload it in Plug-in Manager. " ..
      (WIN_ENV and "The bundled executable requires 64-bit Windows." or "The bundled Mac reader requires /usr/bin/perl. A Homebrew ExifTool installation also works."),"critical")
  end
  return exe
end

-- Photo names travel only in the UTF-8 argument file, never through a shell.
local function quote(path)
  assert(not path:find("[\r\n]"),"Unexpected newline in a tool path")
  if WIN_ENV then
    assert(not path:find('["%%!]'),"Move the plug-in to a path without percent signs, quotes or exclamation marks and check the Windows temporary folder.")
    return '"'..path..'"'
  end
  return "'"..path:gsub("'","'\\''").."'"
end

local function command(exe,args,out,err)
  local run=quote(exe)
  if not WIN_ENV and exe==toolPath("mac","exiftool") then run="/usr/bin/perl "..run end
  local cmd=run..' -config "" -charset filename=utf8 -@ '..quote(args).." > "..quote(out).." 2> "..quote(err)
  -- Lightroom passes Windows commands through cmd.exe, which strips the outer quotes.
  if WIN_ENV then return '"'..cmd..'"' end
  return cmd
end

local function pathKey(path)
  if WIN_ENV then
    path=path:gsub("\\","/"):lower()
    if path:sub(1,8)=="//?/unc/" then path="//"..path:sub(9)
    elseif path:sub(1,4)=="//?/" then path=path:sub(5) end
  end
  return path
end

local function isRaf(photo)
  local path = photo:getRawMetadata("path") or ""
  return path:lower():match("%.raf$") ~= nil
end

-- Read tags for a list of paths. Returns { [path] = { Tag = "value", ... } }
function M.readSettings(exe, paths)
  local tmp   = LrPathUtils.getStandardFilePath("temp")
  local stamp = tostring(os.time()) .. "_" .. tostring(math.random(100000, 999999))
  local argPath = LrPathUtils.child(tmp, "fujisettings_args_" .. stamp .. ".txt")
  local outPath = LrPathUtils.child(tmp, "fujisettings_out_" .. stamp .. ".txt")

  local errPath = LrPathUtils.child(tmp, "fujisettings_err_" .. stamp .. ".txt")
  local cmd=command(exe,argPath,outPath,errPath)
  local args={"-T","-lang","en"}
  local common={Directory=true,FileName=true,Model=true,Rating=true,ISO=true}
  for _,t in ipairs(M.TAGS) do
    args[#args+1]="-" .. (common[t] and "" or "FujiFilm:") .. t
  end
  local seen={}
  for _,path in ipairs(paths) do
    assert(not path:find("[\r\n\t]"),"A photo path contains a tab or newline. Rename the file or folder first.")
    if not seen[path] then args[#args+1]=path; seen[path]=true end
  end
  local f=assert(io.open(argPath,"wb"))
  local wrote,why=f:write(table.concat(args,"\n"),"\n")
  local closed,closeError=f:close()
  if not wrote or not closed then LrFileUtils.delete(argPath); error(why or closeError) end
  local ok,exitCode=LrTasks.pcall(function() return LrTasks.execute(cmd) end)
  if not ok then
    for _,path in ipairs({argPath,outPath,errPath}) do LrFileUtils.delete(path) end
    error(exitCode)
  end

  local results, rawLines = {}, {}
  local out = io.open(outPath, "r")
  if out then
    for line in out:lines() do
      line = line:gsub("\r$", "")
      if #rawLines < 3 then rawLines[#rawLines + 1] = line end
      local fields = {}
      for v in (line .. "\t"):gmatch("([^\t]*)\t") do fields[#fields + 1] = v end
      local r = {}
      for i, tag in ipairs(M.TAGS) do
        local v = fields[i]
        if v and v ~= "" and v ~= "-" then r[tag] = v end
      end
      if r.Directory and r.FileName then
        local dir=pathKey(r.Directory):gsub("/+$","")
        r.SourceFile=dir.."/"..r.FileName
        results[pathKey(r.SourceFile)]=r
      end
    end
    out:close()
  end
  local errText = ""
  local ef = io.open(errPath, "r")
  if ef then errText = ef:read("*a") or "" ef:close() end

  LrFileUtils.delete(argPath)
  LrFileUtils.delete(outPath)
  LrFileUtils.delete(errPath)

  -- A duplicate filename on another drive must never inherit this photo's recipe.
  local matched={}
  for _,path in ipairs(paths) do matched[path]=results[pathKey(path)] end

  local diag = { exitCode = exitCode, exe = exe, sent = paths[1],
                 lines = rawLines, err = errText, count = 0 }
  for _, p in ipairs(paths) do if matched[p] then diag.count = diag.count + 1 end end
  return matched, diag
end

function M.showDiagnostics(diag, nTargets)
  local msg = string.format(
    "Read settings for %d of %d photos.\n\nExifTool: %s\nExit code: %s\n\n" ..
    "First path sent:\n%s\n\nFirst output lines:\n%s\n\nErrors:\n%s",
    diag.count, nTargets, tostring(diag.exe), tostring(diag.exitCode),
    tostring(diag.sent), table.concat(diag.lines, "\n"),
    (diag.err or ""):sub(1, 600))
  LrDialogs.message("Fuji Settings — diagnostics", msg, "warning")
end

-- Lightroom returns "aborted" on timeout without raising a Lua error.
local function write(catalog, title, fn)
  local ran = false
  local status = catalog:withWriteAccessDo(title, function()
    ran = true
    fn()
  end, {timeout = 10, asynchronous = false})
  log:info(title .. " status=" .. tostring(status) .. " callback=" .. tostring(ran))
  if status ~= "executed" or not ran then
    error("Catalog write " .. tostring(status) .. " (" .. title .. "). Lightroom did not grant catalog access. Let other edits finish and retry. If this repeats, restart Lightroom Classic.", 0)
  end
end

local function active(d)
  local look = d.Look
  local name = type(look) == "table" and look.Name or look
  if type(name) == "table" then name = name["x-default"] end
  if type(name) == "string" and name ~= "" then return name end
  if type(look) == "table" and look.UUID and look.UUID ~= "" then return "Unknown Look " .. look.UUID end
  return d.CameraProfile or "(none)"
end

local function norm(n)
  return n:lower():gsub(" v%d+$",""):gsub("[^%w]","")
end

local function matches(d,film)
  if film=="grayBase" then return active(d)=="Adobe Standard" and d.ConvertToGrayscale==true end
  local actual = norm(active(d))
  for _,name in ipairs(Map.PROFILE_CANDIDATES[film] or {}) do
    if actual == norm(name) then return true end
  end
  return false
end

local function verify(photo,film)
  -- Lightroom can echo a requested name before resolving it against the camera.
  LrTasks.sleep(0.45)
  for i=1,6 do
    local d = photo:getDevelopSettings() or {}
    if matches(d,film) then return true, active(d) end
    if i == 6 then return false, active(d) end
    LrTasks.sleep(0.15)
  end
end

-- Only send individual controls. A broad defaults preset can reset unrelated edits.
local function protected(k)
  k=k:lower()
  return k:find("saturation",1,true) or k:match("^colorgrade.*sat$") or k:match("^splittone.*sat$")
end

local function apply(photo,settings,label,allowBlue)
  for k in pairs(settings) do assert(not protected(k) or (allowBlue and k=="SaturationAdjustmentBlue"),"Protected control: "..k) end
  photo:applyDevelopSettings(settings,label)
end

local function checkSaturation(before,after,blue)
  for _,d in ipairs({before,after}) do
    for k in pairs(d) do
      if protected(k) and not (blue and k=="SaturationAdjustmentBlue") and (before[k] or 0)~=(after[k] or 0) then
        error("Lightroom changed "..k.." unexpectedly. Stopped. Review History or undo.",0)
      end
    end
  end
end

local function differences(settings,d)
  local bad={}
  for k,v in pairs(settings) do
    local got=d[k]
    local same=got==v
    if type(v)=="table" then
      same=type(got)=="table" and #got==#v
      if same then for i,x in ipairs(v) do if got[i]~=x then same=false break end end end
    end
    -- Lightroom derives the curve label and may localise it.
    if not same and k~="ToneCurveName2012" then bad[#bad+1]=k end
  end
  table.sort(bad)
  return table.concat(bad,", ")
end

-- Some bodies lack a native Camera Sepia or Monochrome profile.
-- Give neutral midtones a warm cast without changing saturation controls.
local sepiaCurves={
  ToneCurvePV2012Red={0,0,64,74,128,141,192,200,255,255},
  ToneCurvePV2012Blue={0,0,64,51,128,110,192,179,255,255},
}
local function canTone(d)
  for k,v in pairs(sepiaCurves) do
    local old=d[k]
    if old and table.concat(old,",")~="0,0,255,255" and table.concat(old,",")~=table.concat(v,",") then return false end
  end
  return true
end

local function hasKeyword(photo, name)
  local kws = photo:getRawMetadata("keywords") or {}
  for _, kw in ipairs(kws) do
    if kw:getName() == name then return true end
  end
  return false
end

-- The keyword records a previous application. Untagged photos may still have manual edits.
function M.chooseTargets(photos)
  local all,fresh,other={},{},0
  for _,photo in ipairs(photos) do
    if isRaf(photo) then
      all[#all+1]=photo
      if not hasKeyword(photo,M.APPLIED_KEYWORD) then fresh[#fresh+1]=photo end
    else other=other+1 end
  end
  local tagged=#all-#fresh
  if #all==0 then
    LrDialogs.message("Select one or more Fujifilm RAF photos.")
    return
  end
  if tagged==0 then return all,0,other end
  local warning="Applying again replaces the recipe controls, including any later edits to them. Global Saturation stays unchanged."
  if #fresh==0 then
    local answer=LrDialogs.confirm("Apply Fuji settings again?",
      string.format("All selected RAFs (%d) already have the applied keyword.\n\n%s",tagged,warning),
      "Apply Again","Cancel")
    if answer=="ok" then return all,0,other end
  else
    local answer=LrDialogs.confirm("Some photos already have Fuji settings",
      string.format("%d of %d RAFs already have the applied keyword. Apply New Only skips those photos.\n\n%s",tagged,#all,warning),
      "Apply New Only","Cancel","Apply to All")
    if answer=="ok" then return fresh,tagged,other end
    if answer=="other" then return all,0,other end
  end
end

function M.run()
  LrTasks.startAsyncTask(function()
    local catalog=LrApplication.activeCatalog()
    if not catalog:getTargetPhoto() then LrDialogs.message("Select one or more RAF photos.") return end
    local targets,skipped,notRaf=M.chooseTargets(catalog:getTargetPhotos())
    if not targets then return end
    local exe=M.requireExiftool()
    if not exe then return end

    local progress = LrProgressScope { title = "Reading Fuji settings" }
    local allowBlue=blueEnabled()
    local BATCH, plans, lastDiag = 100, {}, nil
    for i = 1, #targets, BATCH do
      if progress:isCanceled() then break end
      local batch, paths = {}, {}
      for j = i, math.min(i + BATCH - 1, #targets) do
        batch[#batch + 1] = targets[j]
        paths[#paths + 1] = targets[j]:getRawMetadata("path")
      end
      local readOK,data,diag=LrTasks.pcall(function() return M.readSettings(exe,paths) end)
      if not readOK then progress:done(); LrDialogs.message("Could not read Fuji settings",tostring(data),"critical"); return end
      lastDiag = diag
      for k, photo in ipairs(batch) do
        local r = data[paths[k]]
        if r then
          local hasRating = (photo:getRawMetadata("rating") or 0) > 0
          plans[#plans + 1] = { photo = photo, plan = Map.developSettings(r,allowBlue), model = r.Model,
                                rating = (not hasRating) and Map.num(r.Rating) or nil }
        end
      end
      progress:setPortionComplete(math.min(i + BATCH - 1, #targets), #targets)
    end
    local canceled = progress:isCanceled()
    progress:done()
    if canceled then return end

    if #plans == 0 then
      if lastDiag then M.showDiagnostics(lastDiag, #targets) end
      return
    end

    local done, issues, toned, gray = 0, {}, 0, 0
    local progress2 = LrProgressScope {title="Applying Fuji settings"}
    local ok,err = LrTasks.pcall(function()
      for i,p in ipairs(plans) do
        if progress2:isCanceled() then break end
        local photo,film,settings = p.photo,p.plan.film,p.plan.settings
        local file = LrPathUtils.leafName(photo:getRawMetadata("path"))
        local expected = settings.CameraProfile
        local function issue(msg)
          log:info(file .. " " .. msg)
          issues[#issues+1] = file .. " — " .. msg
        end
        if not expected then
          issue("Unrecognised film simulation. Skipped.")
        else
          local before = photo:getDevelopSettings() or {}
          state(photo,file .. " expected=" .. expected)
          local changed=not matches(before,film)
          if changed then
            write(catalog,"Fuji film simulation",function()
              apply(photo,{CameraProfile=expected, Look={},
                ConvertToGrayscale=Map.isMono(film) and film~="sepia" or false}, "Fuji film simulation")
            end)
          end
          local targetFilm=film
          local matched,actual = verify(photo,film)
          if not matched and (film=="mono" or (film=="sepia" and canTone(before))) then
            targetFilm="grayBase"
            write(catalog,"Fuji monochrome approximation",function()
              apply(photo,{CameraProfile="Adobe Standard",Look={},ConvertToGrayscale=true},"Fuji monochrome base")
            end)
            matched,actual=verify(photo,targetFilm)
            if matched and film=="sepia" then
              for k,v in pairs(sepiaCurves) do settings[k]=v end
              settings.ToneCurveName2012="Custom"
            end
          end
          if not matched and changed then
            write(catalog,"Restore previous profile",function()
              apply(photo,{CameraProfile=before.CameraProfile,Look=before.Look or {},
                ConvertToGrayscale=before.ConvertToGrayscale or false},"Restore previous profile")
            end)
          end
          log:info("Resolved profile: "..actual)
          state(photo,"After profile")
          checkSaturation(before,photo:getDevelopSettings() or {})
          local mismatch=""
          if matched then
            settings.CameraProfile = nil
            if next(settings) then
              write(catalog,"Fuji adjustments",function()
                log:info("Recipe "..dump(settings))
                apply(photo,settings,"Fuji in-camera settings",allowBlue)
              end)
              matched,actual = verify(photo,targetFilm)
              local after=photo:getDevelopSettings() or {}
              mismatch=differences(settings,after)
              if mismatch~="" then
                LrTasks.sleep(0.25)
                after=photo:getDevelopSettings() or {}
                mismatch=differences(settings,after)
              end
              checkSaturation(before,after,settings.SaturationAdjustmentBlue)
              if mismatch~="" then matched=false end
            end
            if matched then
              write(catalog,"Tag Fuji settings",function()
                local root = catalog:createKeyword("Fuji",{},false,nil,true)
                local marker = catalog:createKeyword(M.APPLIED_KEYWORD,{},false,root,true)
                photo:addKeyword(catalog:createKeyword(Map.FILM_NAMES[film],{},true,root,true))
                if p.rating and p.rating >= 1 and p.rating <= 5 then photo:setRawMetadata("rating",p.rating) end
                photo:addKeyword(marker)
              end)
            end
          end
          if matched then
            done = done + 1
            if targetFilm~=film then
              if film=="sepia" then toned=toned+1 else gray=gray+1 end
            end
          elseif mismatch~="" then issue("Check Lightroom values for "..mismatch)
          else issue("Expected " .. expected .. ", Lightroom reports " .. actual .. ".") end
        end
        progress2:setPortionComplete(i,#plans)
      end
    end)
    progress2:done()
    local summary = string.format("%d of %d verified. %d already tagged and skipped. %d non-RAF skipped.",done,#targets,skipped,notRaf)
    if toned>0 then summary=summary.."\nSepia approximated with Adobe Standard B&W and warm channel curves on "..toned.." photo(s)." end
    if gray>0 then summary=summary.."\nMonochrome approximated with Adobe Standard B&W on "..gray.." photo(s)." end
    if #plans < #targets then summary = summary .. "\nUnreadable files: " .. (#targets-#plans) end
    if not ok then
      log:info("Stopped: " .. tostring(err))
      LrDialogs.message("Fuji settings stopped",summary .. "\n\n" .. tostring(err) .. "\nEarlier edits may remain.","warning")
    elseif done < #targets then
      local hint = "See Inspect in Plug-in Manager. For a profile mismatch, choose the profile in Develop and run Apply Fuji Settings again."
      LrDialogs.message("Fuji settings incomplete",summary .. "\n" .. table.concat(issues,"\n",1,math.min(5,#issues)) ..
        "\nSome edits may remain. " .. hint,"warning")
    elseif toned+gray>0 then LrDialogs.message("Fuji settings applied",summary)
    else LrDialogs.showBezel(summary) end
  end)
end

function M.inspect()
  LrTasks.startAsyncTask(function()
    local catalog = LrApplication.activeCatalog()
    local exe = M.requireExiftool()
    if not exe then return end

    if not catalog:getTargetPhoto() then LrDialogs.message("Select a photo before opening Plug-in Manager.") return end
    local photos = catalog:getTargetPhotos()
    local paths = {}
    for i = 1, math.min(#photos, 3) do paths[i] = photos[i]:getRawMetadata("path") end
    local readOK,data,diag=LrTasks.pcall(function() return M.readSettings(exe,paths) end)
    if not readOK then LrDialogs.message("Could not inspect photos",tostring(data),"critical"); return end
    if diag.count == 0 then M.showDiagnostics(diag, #paths) return end

    local lines = {}
    for i, path in ipairs(paths) do
      local r = data[path] or {}
      local current = photos[i]:getDevelopSettings() or {}
      lines[#lines + 1] = "■ " .. LrPathUtils.leafName(path)
      if photos[i]:getRawMetadata("isVirtualCopy") then lines[#lines+1]="Virtual copy: "..tostring(photos[i]:getFormattedMetadata("copyName")) end
      lines[#lines + 1] = "Active profile: " .. active(current) .. "\nBase profile: " .. tostring(current.CameraProfile)
      local look = current.Look
      lines[#lines + 1] = "Current Look: " .. ((type(look) == "table" and look.Name) and tostring(look.Name) or "none")
      lines[#lines+1]="Lightroom Saturation (preserved): "..tostring(current.Saturation or 0).."   Blue Saturation: "..tostring(current.SaturationAdjustmentBlue or 0)
      log:info("INSPECT " .. LrPathUtils.leafName(path) .. " | CameraProfile=" ..
        tostring(current.CameraProfile) .. " | Look=" .. dump(look))
      for _, t in ipairs(M.TAGS) do
        if t ~= "Directory" and t ~= "FileName" and r[t] then lines[#lines + 1] = "  " .. t .. ": " .. r[t] end
      end
      local plan = Map.developSettings(r,blueEnabled())
      if current.ConvertToGrayscale and active(current)=="Adobe Standard" and plan.film=="sepia" and differences(sepiaCurves,current)=="" then
        lines[#lines+1]="Current Sepia approximation verified (Adobe Standard B&W with warm red and blue curves)."
      end
      if plan.film=="sepia" then lines[#lines+1]="If Sepia is unavailable, full Apply can use Adobe Standard B&W and warm red/blue curves when those channels are linear." end
      if plan.film=="mono" then lines[#lines+1]="Full Apply can use Adobe Standard B&W if Camera Monochrome is unavailable." end
      if plan.dr then lines[#lines+1]="Recorded DR "..plan.dr.."% (no extra exposure correction)" end
      lines[#lines + 1] = "Planned settings (current values in brackets)"
      local keys = {}
      for k in pairs(plan.settings) do keys[#keys + 1] = k end
      table.sort(keys)
      for _, k in ipairs(keys) do
        local v = plan.settings[k]
        if type(v) == "table" then v = table.concat(v, ",") end
        local old=current[k]
        if k=="CameraProfile" then old=active(current) end
        if type(old)=="table" then old=table.concat(old,",") end
        lines[#lines + 1] = "  " .. k .. " = " .. tostring(v).."  ["..tostring(old).."]"
      end
      for _, n in ipairs(plan.notes) do lines[#lines + 1] = "  ! " .. n end
      lines[#lines + 1] = ""
    end
    if Map.CAL.provisional then
      lines[#lines + 1] = "Recipe conversions are approximate. FX Blue boost: " .. (blueEnabled() and "enabled" or "disabled") .. "."
    end
    local view=import "LrView"
    LrDialogs.presentModalDialog{title="Inspect Fuji Settings",cancelVerb="< exclude >",
      contents=view.osFactory():edit_field{value=table.concat(lines,"\n"),width_in_chars=82,height_in_lines=25,read_only=true}}

  end)
end

return M
