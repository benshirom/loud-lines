# Adds the BoardWidget extension target to the iOS Runner project, once (Phase 1 spike S5, Phase 5 step 11).
# Owns only the project change: the widget target, the view file shared with the app (for saving and for the
# RunnerTests snapshot checks), the App Group entitlements of both targets. Widget code: apps/client/ios/BoardWidget/.
# Used by .github/workflows/s5-ios-widget.yml on macOS (the xcodeproj gem ships with CocoaPods).
# Usage: ruby add_ios_widget_target.rb apps/client/ios

require 'xcodeproj'

ios_dir = ARGV.fetch(0)
project_path = File.join(ios_dir, 'Runner.xcodeproj')
project = Xcodeproj::Project.open(project_path)

if project.targets.any? { |target| target.name == 'BoardWidget' }
  puts 'BoardWidget target already exists; nothing to do.'
  exit 0
end

app = project.targets.find { |target| target.name == 'Runner' }
widget = project.new_target(:app_extension, 'BoardWidget', :ios, '17.0', nil, :swift)

# Files of the extension, in their own group.
group = project.main_group.new_group('BoardWidget', 'BoardWidget')
swift_file = group.new_reference('BoardWidget.swift')
view_file = group.new_reference('BoardWidgetView.swift')
group.new_reference('Info.plist')
group.new_reference('BoardWidget.entitlements')
widget.add_file_references([swift_file, view_file])
# The app saves images with the same store, and RunnerTests renders the same view.
app.add_file_references([view_file])
widget.add_system_frameworks(%w[WidgetKit SwiftUI])

widget.build_configurations.each do |config|
  settings = config.build_settings
  settings['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.benshirom.loudlines.BoardWidget'
  settings['PRODUCT_NAME'] = '$(TARGET_NAME)'
  settings['INFOPLIST_FILE'] = 'BoardWidget/Info.plist'
  settings['GENERATE_INFOPLIST_FILE'] = 'NO'
  settings['SWIFT_VERSION'] = '5.0'
  settings['IPHONEOS_DEPLOYMENT_TARGET'] = '17.0'
  settings['TARGETED_DEVICE_FAMILY'] = '1,2'
  settings['MARKETING_VERSION'] = '1.0'
  settings['CURRENT_PROJECT_VERSION'] = '1'
  settings['SKIP_INSTALL'] = 'YES'
  settings['LD_RUNPATH_SEARCH_PATHS'] = '$(inherited) @executable_path/Frameworks @executable_path/../../Frameworks'
  settings['CODE_SIGN_ENTITLEMENTS'] = 'BoardWidget/BoardWidget.entitlements'
end

# The App Group both share (BoardImageStore.appGroup).
app.build_configurations.each do |config|
  config.build_settings['CODE_SIGN_ENTITLEMENTS'] = 'Runner/Runner.entitlements'
end
# The snapshot checks use ImageRenderer (iOS 16 and later).
tests = project.targets.find { |target| target.name == 'RunnerTests' }
tests&.build_configurations&.each do |config|
  config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '17.0'
end

# The app carries the extension in its PlugIns folder.
embed = app.new_copy_files_build_phase('Embed Foundation Extensions')
embed.symbol_dst_subfolder_spec = :plug_ins
build_file = embed.add_file_reference(widget.product_reference)
build_file.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
app.add_dependency(widget)

# Flutter's "Thin Binary" script must run after the embed step, or Xcode reports
# a build cycle. Move the embed step in front of it.
thin_binary = app.build_phases.find { |phase| phase.respond_to?(:name) && phase.name == 'Thin Binary' }
if thin_binary
  app.build_phases.delete(embed)
  app.build_phases.insert(app.build_phases.index(thin_binary), embed)
end

project.save
puts 'BoardWidget target added.'
