Pod::Spec.new do |s|
  s.name             = 'akshar_stt'
  s.version          = '1.0.0'
  s.summary          = 'Native Cactus bridge for offline AksharSTT speech-to-text.'
  s.license          = { :type => 'Apache-2.0' }
  s.author           = { 'Personal Life Manager' => 'dev@example.com' }
  s.homepage         = 'https://huggingface.co/byteknotlabs/AksharSTT-V4'
  s.source           = { :path => '.' }
  s.platform         = :ios, '16.4'

  s.source_files     = '../../native/akshar_stt/akshar_stt.{c,h}', '../../native/akshar_stt/cactus.h'
  s.public_header_files = '../../native/akshar_stt/akshar_stt.h'

  s.pod_target_xcconfig = {
    'HEADER_SEARCH_PATHS' => '"$(PODS_TARGET_SRCROOT)/../../native/akshar_stt"',
    'GCC_PREPROCESSOR_DEFINITIONS' => '$(inherited) AKSHAR_HAS_CACTUS=1',
    'LIBRARY_SEARCH_PATHS[sdk=iphoneos*]' => '"$(PODS_TARGET_SRCROOT)/../../third_party/cactus/ios-arm64"',
    'LIBRARY_SEARCH_PATHS[sdk=iphonesimulator*]' => '"$(PODS_TARGET_SRCROOT)/../../third_party/cactus/ios-sim-arm64"',
    'OTHER_LDFLAGS' => '$(inherited) -lcactus -lc++',
  }
  s.libraries = 'c++', 'm'
end
