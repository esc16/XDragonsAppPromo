Pod::Spec.new do |s|
  s.name             = 'XDragonsAppPromo'
  s.version          = '0.1.0'
  s.summary          = 'Cross-app promotion module for FiveDragon iOS and Flutter apps.'
  s.description      = <<-DESC
    Shared Swift Package and CocoaPods library for fetching active cross-app
    promotions from Supabase, enforcing frequency/cooldown guards, and
    presenting SKOverlay / SKStoreProductViewController.
  DESC
  s.homepage         = 'https://github.com/fivedragon/XDragonsAppPromo'
  s.license          = { :type => 'MIT', :file => 'LICENSE' }
  s.author           = { 'FiveDragon' => 'dev@fivedragon.app' }
  s.source           = { :git => 'https://github.com/fivedragon/XDragonsAppPromo.git', :tag => s.version.to_s }

  s.ios.deployment_target = '15.0'
  s.swift_version         = '5.9'

  s.source_files = 'Sources/XDragonsAppPromo/**/*.swift'
  s.frameworks   = 'Foundation', 'StoreKit', 'SwiftUI', 'UIKit'
end
