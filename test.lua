package.path='./?.lua;'..package.path
local m=require'FujiMap'
local n=0
for i=-4,4 do for _,blue in ipairs({'Off','Weak','Strong','missing'}) do for _,enabled in ipairs({false,true}) do
 local s=m.developSettings({FilmMode='Provia',Saturation=tostring(i),Sharpness=tostring(i),NoiseReduction=tostring(i),ISO='1600',ColorChromeEffect='Strong',ColorChromeFXBlue=blue},enabled).settings
 assert(s.Vibrance==6*i and s.Sharpness==40+8*i and s.LuminanceSmoothing==4*(i+4))
 assert(s.LuminanceAdjustmentRed==-8 and not s.Saturation)
 assert(s.LuminanceAdjustmentBlue==({Off=0,Weak=-5,Strong=-10})[blue])
 assert(s.SaturationAdjustmentBlue==(enabled and ({Weak=3,Strong=6})[blue] or nil))
 for k in pairs(s) do assert(not k:find('Saturation') or k=='SaturationAdjustmentBlue') end
 n=n+1
end end end
for h=-2,4,0.5 do for sh=-2,4,0.5 do
 local s=m.developSettings({FilmMode='Classic Chrome',HighlightTone=h,ShadowTone=sh,AutoDynamicRange='400%'}).settings
 local t=s.ToneCurvePV2012
 assert(t[2]==0 and t[#t]==255 and not s.Exposure2012)
 for j=4,#t,2 do assert(t[j]>t[j-2]) end
 if h==0 and sh==0 then assert(#t==4) else assert(t[6]==math.floor(64-5*sh+0.5) and t[14]==math.floor(192+4*h+0.5)) end
 n=n+1
end end
local function plan(r)r.FilmMode='Provia';return m.developSettings(r,true).settings end
local a=plan{Saturation='Acros Green Filter',ColorChromeFXBlue='Strong',GrainEffectRoughness='Strong',GrainEffectSize='Large',BWAdjustment='+2'}
assert(a.CameraProfile:find('ACROS') and not a.Vibrance and not a.SaturationAdjustmentBlue and a.GrainAmount==50 and a.GrainSize==50 and a.GrainFrequency==60)
assert(plan{Clarity='-3000'}.Clarity2012==-18)
assert(plan{Clarity='0',GrainEffectRoughness='Off'}.GrainAmount==0)
assert(plan{DRangePriority='Auto',DRangePriorityAuto='Strong',HighlightTone='+4'}.ToneCurvePV2012[14]==188)
assert(plan{WhiteBalanceFineTune='Red +40, Blue -20'}.WhiteBalance=='As Shot')
assert(not next(m.developSettings({FilmMode='Unknown'}).settings))
assert(not plan{}.Sharpness and not plan{}.Vibrance and not plan{}.LuminanceSmoothing)
print(n,'colour/curve combinations plus edge cases passed')
