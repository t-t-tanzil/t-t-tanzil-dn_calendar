#
# The pod an app's `pod install` adds for this plugin: `dn pub get` lists the
# plugin in the app's .dn-plugins-dependencies and the Podfile picks it up
# from there. `dn plugin build` reads this file too, so keep s.platform,
# s.frameworks and any s.dependency lines in this plain one-per-line form.
#
Pod::Spec.new do |s|
  s.name             = 'dn_calendar'
  s.version          = '0.1.0'
  s.summary          = 'Add events to the system calendar from DartNative apps.'
  s.description      = <<-DESC
Add events to the system calendar from DartNative apps.
                       DESC
  s.homepage         = 'https://github.com/t-t-tanzil/t-t-tanzil-dn_calendar'
  s.license          = { :type => 'MIT', :file => '../LICENSE' }
  s.author           = { 'Taqi Tahmid' => 'https://github.com/t-t-tanzil' }
  s.source           = { :path => '.' }

  # Every Swift file under Classes/ is compiled into the app. The @_cdecl
  # functions in them are what lib/src/dn_calendar_bindings.dart looks up.
  s.source_files     = 'Classes/**/*.swift'
  s.swift_version    = '5.9'
  s.platform = :ios, '15.0'
  s.frameworks       = 'Foundation', 'UIKit', 'EventKit', 'EventKitUI'

  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
end
