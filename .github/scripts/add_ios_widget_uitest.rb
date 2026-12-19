# Adds the WidgetUITests UI test target and a shared scheme for it, once.
# Owns only these project changes; the test is apps/client/ios/WidgetUITests/WidgetUITests.swift.
# Used by .github/workflows/s5-ios-widget.yml on macOS (spike S5: screenshot of the widget).
# Usage: ruby add_ios_widget_uitest.rb apps/client/ios

require 'xcodeproj'

ios_dir = ARGV.fetch(0)
project_path = File.join(ios_dir, 'Runner.xcodeproj')
project = Xcodeproj::Project.open(project_path)
app = project.targets.find { |target| target.name == 'Runner' }

test = project.targets.find { |target| target.name == 'WidgetUITests' }
unless test
  test = project.new_target(:ui_test_bundle, 'WidgetUITests', :ios, '17.0', nil, :swift)
  group = project.main_group.new_group('WidgetUITests', 'WidgetUITests')
  test.add_file_references([group.new_reference('WidgetUITests.swift')])
  test.add_dependency(app)
  test.build_configurations.each do |config|
    settings = config.build_settings
    settings['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.benshirom.loudlines.WidgetUITests'
    # Without a product name Xcode builds '-Runner.app/PlugIns/.xctest' and fails (ATTEMPTS.md).
    settings['PRODUCT_NAME'] = '$(TARGET_NAME)'
    settings['TEST_TARGET_NAME'] = 'Runner'
    # UI tests run in their own runner app, so no host app or bundle loader.
    settings.delete('TEST_HOST')
    settings.delete('BUNDLE_LOADER')
    settings['SWIFT_VERSION'] = '5.0'
    settings['GENERATE_INFOPLIST_FILE'] = 'YES'
    settings['IPHONEOS_DEPLOYMENT_TARGET'] = '17.0'
    settings['TARGETED_DEVICE_FAMILY'] = '1,2'
  end
  project.save
  puts 'WidgetUITests target added.'
end

scheme = Xcodeproj::XCScheme.new
scheme.add_build_target(app)
scheme.add_test_target(test)
scheme.set_launch_target(app)
# Like Flutter's own Runner scheme: prepare the Flutter framework before building. Without it,
# plugins built as Swift packages (url_launcher_ios, since Phase 4 step 10) cannot find the Flutter module.
# In xcodeproj 1.28 the script, its title and target live on a ShellScriptActionContent.
content = Xcodeproj::XCScheme::ShellScriptActionContent.new
content.title = 'Run Prepare Flutter Framework Script'
content.script_text = "/bin/sh \"$FLUTTER_ROOT/packages/flutter_tools/bin/xcode_backend.sh\" prepare\n"
content.buildable_reference = Xcodeproj::XCScheme::BuildableReference.new(app)
prepare = Xcodeproj::XCScheme::ExecutionAction.new(nil, :shell_script)
prepare.action_content = content
scheme.build_action.add_pre_action(prepare)
scheme.save_as(project_path, 'WidgetUITests', true)
puts 'WidgetUITests scheme saved.'
