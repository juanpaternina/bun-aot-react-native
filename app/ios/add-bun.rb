# Adds the Bun engine to the app target.
require 'xcodeproj'
pr = Xcodeproj::Project.open('BunApp.xcodeproj')
t = pr.targets.find { |x| x.name == 'BunApp' }
g = pr.main_group.find_subpath('Bun', true); g.set_source_tree('SOURCE_ROOT')
%w[Bun/BunRuntime.mm Bun/NodeApiJsiRuntime.cpp Bun/ApiLoaders/JSRuntimeApi.cpp Bun/ApiLoaders/NodeApi.cpp].each do |f|
  next if g.files.any? { |r| r.path == f }
  t.add_file_references([g.new_reference(f)])
end
t.build_configurations.each do |c|
  s = c.build_settings
  s['SWIFT_OBJC_BRIDGING_HEADER'] = 'Bun/BunRuntime.h'
  s['HEADER_SEARCH_PATHS'] = ['$(inherited)', '$(SRCROOT)/Bun', '$(SRCROOT)/Bun/node-api']
  s['OTHER_LDFLAGS'] = ['$(inherited)', '-Wl,-export_dynamic']
  s['STRIP_INSTALLED_PRODUCT'] = 'NO'
  s['DEAD_CODE_STRIPPING'] = 'NO'
  s['ENABLE_USER_SCRIPT_SANDBOXING'] = 'NO'
  s['DEVELOPMENT_TEAM'] = ENV['TEAM'].to_s
  s['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.example.BunApp'
end
unless t.shell_script_build_phases.any? { |p| p.name == 'Embed Bun' }
  ph = t.new_shell_script_build_phase('Embed Bun')
  ph.shell_script = <<~SH
    D="$TARGET_BUILD_DIR/$FRAMEWORKS_FOLDER_PATH"; mkdir -p "$D"
    cp "$SRCROOT/Bun/out/$PLATFORM_NAME/libaot.dylib" "$SRCROOT/Bun/out/$PLATFORM_NAME/bridge.dylib" "$D/"
    if [ "$CODE_SIGNING_ALLOWED" != NO ]; then codesign -f -s "$EXPANDED_CODE_SIGN_IDENTITY" "$D/libaot.dylib" "$D/bridge.dylib"; else codesign -f -s - "$D/libaot.dylib" "$D/bridge.dylib"; fi
  SH
  ph.always_out_of_date = '1'
end
pr.save
# React Native does not number its JSI: the adapter has to be told it is version 21.
t.source_build_phase.files.each do |bf|
  n = bf.file_ref && bf.file_ref.path.to_s
  bf.settings = { 'COMPILER_FLAGS' => '-DJSI_VERSION=21' } if n =~ /NodeApiJsiRuntime|BunRuntime/
end
pr.save
