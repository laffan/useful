#!/usr/bin/env ruby
# Regenerates Useful.xcodeproj from the source folders. Run it after adding or
# removing source files:
#
#   gem install xcodeproj
#   ruby scripts/generate_project.rb
#
# Signing settings live in Config/Signing.xcconfig, not in the project.

require 'fileutils'
require 'xcodeproj'

# Object IDs from a counter instead of at random, then replaced with IDs
# derived from each object's place in the project (predictabilize_uuids
# below), so regenerating changes only what changed.
module Xcodeproj
  class Project
    def generate_available_uuid_list(count = 100)
      @uuid_counter ||= 0
      new_uuids = (1..count).map { format('%024X', @uuid_counter += 1) }
      uniques = new_uuids - (@generated_uuids + uuids)
      @generated_uuids += uniques
      @available_uuids += uniques
    end
  end
end

ROOT = File.expand_path('..', __dir__)
PROJECT_PATH = File.join(ROOT, 'Useful.xcodeproj')
DEPLOYMENT_TARGET = '17.0'

FileUtils.rm_rf(PROJECT_PATH)
project = Xcodeproj::Project.new(PROJECT_PATH, false, 56)
project.root_object.attributes['LastSwiftUpdateCheck'] = '1600'
project.root_object.attributes['LastUpgradeCheck'] = '1600'
project.root_object.attributes['BuildIndependentTargetsInParallel'] = '1'
project.root_object.preferred_project_object_version = '56'
project.root_object.development_region = 'en'
project.root_object.known_regions = %w[en Base]

# Groups mirror the folders on disk.
def add_group(project, path)
  project.main_group.new_group(File.basename(path), path)
end

def swift_files(dir)
  Dir.glob('**/*.swift', base: File.join(ROOT, dir)).sort
end

def add_files(group, relative_paths)
  relative_paths.map do |relative|
    parent = group
    File.dirname(relative).split('/').reject { |part| part == '.' }.each do |part|
      parent = parent.children.find { |child| child.display_name == part && child.isa == 'PBXGroup' } ||
               parent.new_group(part, part)
    end
    parent.new_reference(File.basename(relative))
  end
end

config_group = add_group(project, 'Config')
signing = config_group.new_reference('Signing.xcconfig')

project.build_configurations.each do |config|
  config.base_configuration_reference = signing
  settings = config.build_settings
  settings['IPHONEOS_DEPLOYMENT_TARGET'] = DEPLOYMENT_TARGET
  settings['SWIFT_VERSION'] = '5.0'
  settings['ENABLE_USER_SCRIPT_SANDBOXING'] = 'YES'
  settings['LOCALIZATION_PREFERS_STRING_CATALOGS'] = 'YES'
  settings['ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS'] = 'YES'
  settings['ENABLE_STRICT_OBJC_MSGSEND'] = 'YES'
  settings['CLANG_ENABLE_MODULES'] = 'YES'
  if config.name == 'Debug'
    settings['SWIFT_ACTIVE_COMPILATION_CONDITIONS'] = 'DEBUG $(inherited)'
    settings['SWIFT_OPTIMIZATION_LEVEL'] = '-Onone'
    settings['DEBUG_INFORMATION_FORMAT'] = 'dwarf'
  else
    settings['SWIFT_COMPILATION_MODE'] = 'wholemodule'
    settings['DEBUG_INFORMATION_FORMAT'] = 'dwarf-with-dsym'
  end
end

shared_group = add_group(project, 'Shared')
shared_sources = add_files(shared_group, swift_files('Shared'))

def configure(target, settings)
  target.build_configurations.each do |config|
    config.build_settings.merge!(settings)
    # Inherit the deployment target and Swift version from the project.
    config.build_settings.delete('IPHONEOS_DEPLOYMENT_TARGET')
    config.build_settings.delete('SWIFT_VERSION')
    config.build_settings.delete('CLANG_ENABLE_OBJC_WEAK')
  end
end

common_target_settings = {
  'CODE_SIGN_STYLE' => 'Automatic',
  'CURRENT_PROJECT_VERSION' => '1',
  'MARKETING_VERSION' => '1.0',
  'GENERATE_INFOPLIST_FILE' => 'YES',
  'TARGETED_DEVICE_FAMILY' => '2',
  'SUPPORTS_MACCATALYST' => 'NO',
  'SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD' => 'NO',
  'SUPPORTS_XR_DESIGNED_FOR_IPHONE_IPAD' => 'NO',
  'SWIFT_EMIT_LOC_STRINGS' => 'YES',
  'PRODUCT_NAME' => '$(TARGET_NAME)',
}

# The app.
app_group = add_group(project, 'Useful')
app = project.new_target(:application, 'Useful', :ios, DEPLOYMENT_TARGET)
app_sources = add_files(app_group, swift_files('Useful'))
app.add_file_references(app_sources + shared_sources)
assets = app_group.new_reference('Assets.xcassets')
app.resources_build_phase.add_file_reference(assets)
app_group.new_reference('Info.plist')
app_group.new_reference('Useful.entitlements')
configure(app, common_target_settings.merge(
  'PRODUCT_BUNDLE_IDENTIFIER' => '$(USEFUL_BUNDLE_ID_PREFIX).useful',
  'INFOPLIST_FILE' => 'Useful/Info.plist',
  'CODE_SIGN_ENTITLEMENTS' => 'Useful/Useful.entitlements',
  'INFOPLIST_KEY_CFBundleDisplayName' => 'useful',
  'INFOPLIST_KEY_LSApplicationCategoryType' => 'public.app-category.productivity',
  'INFOPLIST_KEY_UIApplicationSceneManifest_Generation' => 'YES',
  'INFOPLIST_KEY_UILaunchScreen_Generation' => 'YES',
  'INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad' =>
    'UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown ' \
    'UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight',
  'ASSETCATALOG_COMPILER_APPICON_NAME' => 'AppIcon',
  'ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME' => 'AccentColor',
  'ENABLE_PREVIEWS' => 'YES',
  'LD_RUNPATH_SEARCH_PATHS' => ['$(inherited)', '@executable_path/Frameworks'],
))

extension_settings = common_target_settings.merge(
  'SKIP_INSTALL' => 'YES',
  'LD_RUNPATH_SEARCH_PATHS' => ['$(inherited)', '@executable_path/Frameworks', '@executable_path/../../Frameworks'],
)

# Lifts a lock when its time is up, even if the app isn't running.
monitor_group = add_group(project, 'UsefulMonitor')
monitor = project.new_target(:app_extension, 'UsefulMonitor', :ios, DEPLOYMENT_TARGET)
monitor.add_file_references(add_files(monitor_group, swift_files('UsefulMonitor')) + shared_sources)
monitor_group.new_reference('Info.plist')
monitor_group.new_reference('UsefulMonitor.entitlements')
configure(monitor, extension_settings.merge(
  'PRODUCT_BUNDLE_IDENTIFIER' => '$(USEFUL_BUNDLE_ID_PREFIX).useful.monitor',
  'INFOPLIST_FILE' => 'UsefulMonitor/Info.plist',
  'CODE_SIGN_ENTITLEMENTS' => 'UsefulMonitor/UsefulMonitor.entitlements',
  'INFOPLIST_KEY_CFBundleDisplayName' => 'useful Monitor',
))

# Offline mode's packet tunnel.
offline_group = add_group(project, 'UsefulOffline')
offline = project.new_target(:app_extension, 'UsefulOffline', :ios, DEPLOYMENT_TARGET)
offline.add_file_references(add_files(offline_group, swift_files('UsefulOffline')))
offline_group.new_reference('Info.plist')
offline_group.new_reference('UsefulOffline.entitlements')
configure(offline, extension_settings.merge(
  'PRODUCT_BUNDLE_IDENTIFIER' => '$(USEFUL_BUNDLE_ID_PREFIX).useful.offline',
  'INFOPLIST_FILE' => 'UsefulOffline/Info.plist',
  'CODE_SIGN_ENTITLEMENTS' => 'UsefulOffline/UsefulOffline.entitlements',
  'INFOPLIST_KEY_CFBundleDisplayName' => 'useful Offline',
))

# The extensions are built with the app and embedded in it.
embed = app.new_copy_files_build_phase('Embed Foundation Extensions')
embed.symbol_dst_subfolder_spec = :plug_ins
[monitor, offline].each do |extension|
  app.add_dependency(extension)
  build_file = embed.add_file_reference(extension.product_reference, true)
  build_file.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
end

# Swift links system frameworks itself; drop the frameworks new_target adds.
[app, monitor, offline].each do |target|
  target.frameworks_build_phase.files.dup.each(&:remove_from_project)
end
frameworks_group = project.frameworks_group
frameworks_group.recursive_children.dup.each(&:remove_from_project)
frameworks_group.remove_from_project if frameworks_group.children.empty?

project.predictabilize_uuids
project.save

scheme = Xcodeproj::XCScheme.new
scheme.configure_with_targets(app, nil, launch_target: true)
scheme.save_as(PROJECT_PATH, 'Useful', true)

puts "Wrote #{PROJECT_PATH}"
