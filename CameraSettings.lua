-- Plug-in Manager controls. Keep the Library menu to one command.
local LrView=import "LrView"
local prefs=(import "LrPrefs").prefsForPlugin()
return {
  sectionsForTopOfDialog=function(f, properties)
    if prefs.blueBoost==nil then prefs.blueBoost=true end
    return {{
      title="Fuji settings",
      f:static_text{title="Select RAF files and choose Library > Plug-in Extras > Apply Fuji Settings."},
      f:static_text{title="For previously processed photos you can skip them or apply again."},
      f:checkbox{title="Include Blue Saturation for Colour Chrome FX Blue",
        value=LrView.bind{key="blueBoost",object=prefs}},
      f:static_text{title="Weak sets blue to +3 and Strong to +6. Fuji Colour always uses Vibrance."},
      f:push_button{title="Inspect selected photos…",action=function() require("FujiCore").inspect() end},
      f:static_text{title="Inspect compares the first three selected photos with their camera settings."},
    }}
  end,
}
