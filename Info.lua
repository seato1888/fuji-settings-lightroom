--[[ Fuji In-Camera Settings — Lightroom Classic plugin
     Reads the Fujifilm in-camera settings from each RAF and applies an
     approximation of them as Develop settings. ]]

return {
  LrSdkVersion        = 10.0,
  LrSdkMinimumVersion = 6.0,
  LrToolkitIdentifier = "au.oddball.fujisettings",
  LrPluginName        = "Fuji In-Camera Settings",
  LrPluginInfoProvider = "CameraSettings.lua",
  LrLibraryMenuItems = {
    { title = "Apply Fuji Settings", file = "ApplyFujiSettings.lua", enabledWhen = "photosSelected" },
  },

  VERSION = { major = 0, minor = 4, revision = 0 },
}
