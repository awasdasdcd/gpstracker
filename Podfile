# 高德导航 SDK（智能巡航 / 电子狗能力）
# 若 pod install 失败，工程仍可编译：巡航功能会自动降级为“不可用”，仪表盘和地图正常。
platform :ios, '15.0'

install! 'cocoapods', :deterministic_uuids => false

target 'GPSTracker' do
  use_frameworks!

  # 【LITE 简单版】不集成任何高德 SDK。
  # 地图/导航/巡航电子狗为运行时反射接入，无 SDK 时自动不可用；
  # 仪表盘、皮肤、歌词、四季特效、速度校准等全部照常工作。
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
