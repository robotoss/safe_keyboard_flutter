Pod::Spec.new do |s|
  s.name             = 'safe_keyboard_flutter'
  s.version          = '0.1.0'
  s.summary          = 'A privacy-focused keyboard input for Flutter.'
  s.description      = <<-DESC
Routes sensitive text entry past Flutter's text input channel so that passwords
and PINs are never kept in a native text buffer.
                       DESC
  s.homepage         = 'https://github.com/robotoss/safe_keyboard_flutter'
  s.license          = { :type => 'BSD-3-Clause', :file => '../LICENSE' }
  s.author           = 'robotoss'
  s.source           = { :path => '.' }
  s.source_files     = 'safe_keyboard_flutter/Sources/safe_keyboard_flutter/**/*.swift'
  s.resource_bundles = { 'safe_keyboard_flutter_privacy' => ['safe_keyboard_flutter/Sources/safe_keyboard_flutter/PrivacyInfo.xcprivacy'] }
  s.dependency 'Flutter'
  s.platform         = :ios, '15.0'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version    = '5.0'
end
