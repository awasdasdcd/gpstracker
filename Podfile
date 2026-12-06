# 高德导航 SDK（智能巡航 / 电子狗能力）
# 若 pod install 失败，工程仍可编译：巡航功能会自动降级为“不可用”，仪表盘和地图正常。
platform :ios, '15.0'

install! 'cocoapods', :deterministic_uuids => false

target 'GPSTracker' do
  use_frameworks!

  # 巡航（电子眼/限速/拥堵）核心 SDK
  pod 'AMapNavi'
end

post_install do |installer|
  installer.pods_project.targets.each do |t|
    t.build_configurations.each do |c|
      c.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '15.0'
      c.build_settings['CODE_SIGNING_ALLOWED'] = 'NO'
      c.build_settings['CODE_SIGNING_REQUIRED'] = 'NO'
      c.build_settings['CODE_SIGN_IDENTITY'] = ''
      c.build_settings['ENABLE_BITCODE'] = 'NO'
      c.build_settings['EXCLUDED_ARCHS[sdk=iphonesimulator*]'] = 'arm64'
    end
  end
end
