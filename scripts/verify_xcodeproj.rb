#!/usr/bin/env ruby
# frozen_string_literal: true

# 用 ruby xcodeproj 打开并校验 QApp.xcodeproj 的 target、构建配置、本地 Swift Package 引用、
# 源文件/资源引用与共享 scheme，同时核对磁盘上的工程结构与资源。
#
#   ruby Swift/scripts/verify_xcodeproj.rb

require 'json'
require 'pathname'
require 'rexml/document'

begin
  require 'xcodeproj'
rescue LoadError
  abort 'verify_xcodeproj: 需要 ruby xcodeproj gem（gem install --user-install xcodeproj）'
end

ROOT = Pathname.new(__dir__).parent.expand_path
PROJECT_PATH = ROOT + 'QApp.xcodeproj'
APP_TARGET = 'QApp'
TEST_TARGET = 'QAppTests'
CORE_PACKAGE = 'QAppCore'
BUNDLE_ID = 'org.cy.qna'
DISPLAY_NAME = 'Q&A'
DEPLOYMENT_TARGET = '17.0'

@failures = []

def check(label, condition, detail = nil)
  suffix = detail ? " — #{detail}" : ''
  if condition
    puts "  ok   #{label}#{suffix}"
  else
    puts "  FAIL #{label}#{suffix}"
    @failures << label
  end
end

def relative(root, path)
  Pathname.new(path).expand_path.relative_path_from(root).to_s
end

def phase_file_refs(phase)
  phase.files.filter_map(&:file_ref)
end

def swift_files_under(root, *dirs)
  dirs.flat_map { |dir| Dir.glob((root + dir + '**/*.swift').to_s) }.map { |path| relative(root, path) }.sort
end

puts "校验 #{PROJECT_PATH}"

unless PROJECT_PATH.exist?
  abort "verify_xcodeproj: 工程不存在，先运行 ruby scripts/generate_xcodeproj.rb"
end

begin
  project = Xcodeproj::Project.open(PROJECT_PATH)
rescue StandardError => e
  abort "verify_xcodeproj: xcodeproj 无法打开工程：#{e.class}: #{e.message}"
end
puts '  ok   xcodeproj 可加载工程'

targets = project.targets
check 'target 集合为 QApp / QAppTests', targets.map(&:name).sort == [APP_TARGET, TEST_TARGET].sort, targets.map(&:name).join(', ')
app = targets.find { |target| target.name == APP_TARGET }
tests = targets.find { |target| target.name == TEST_TARGET }
abort 'verify_xcodeproj: 缺少目标' if app.nil? || tests.nil?

check 'QApp 为 iOS Application target', app.product_type == 'com.apple.product-type.application', app.product_type
check 'QAppTests 为 Unit Test Bundle target', tests.product_type == 'com.apple.product-type.bundle.unit-test', tests.product_type
check 'QAppTests 依赖 QApp', tests.dependencies.any? { |dependency| dependency.target == app }

# 构建配置
config_names = app.build_configurations.map(&:name).sort
check 'QApp 有 Debug/Release 配置', config_names == %w[Debug Release], config_names.join(', ')
app.build_configurations.each do |config|
  settings = config.build_settings
  name = config.name
  check "QApp[#{name}] bundle id = #{BUNDLE_ID}", settings['PRODUCT_BUNDLE_IDENTIFIER'] == BUNDLE_ID, settings['PRODUCT_BUNDLE_IDENTIFIER'].to_s
  check "QApp[#{name}] 显示名 Q&A", settings['INFOPLIST_KEY_CFBundleDisplayName'] == DISPLAY_NAME, settings['INFOPLIST_KEY_CFBundleDisplayName'].to_s
  check "QApp[#{name}] 最低 iOS 17", settings['IPHONEOS_DEPLOYMENT_TARGET'] == DEPLOYMENT_TARGET, settings['IPHONEOS_DEPLOYMENT_TARGET'].to_s
  check "QApp[#{name}] Swift 5 语言模式", settings['SWIFT_VERSION'] == '5.0', settings['SWIFT_VERSION'].to_s
  check "QApp[#{name}] 支持 iPhone/iPad", settings['TARGETED_DEVICE_FAMILY'].to_s == '1,2', settings['TARGETED_DEVICE_FAMILY'].to_s
  check "QApp[#{name}] 自动生成 Info.plist", settings['GENERATE_INFOPLIST_FILE'] == 'YES'
  check "QApp[#{name}] AppIcon = AppIcon", settings['ASSETCATALOG_COMPILER_APPICON_NAME'] == 'AppIcon'
  check "QApp[#{name}] AccentColor = AccentColor", settings['ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME'] == 'AccentColor'
  iphone = settings['INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone'].to_s.split
  ipad = settings['INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad'].to_s.split
  check "QApp[#{name}] iPhone 竖横屏",
        iphone.include?('UIInterfaceOrientationPortrait') && iphone.include?('UIInterfaceOrientationLandscapeLeft') && iphone.include?('UIInterfaceOrientationLandscapeRight'), iphone.join(' ')
  check "QApp[#{name}] iPad 四方向",
        %w[UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight].all? { |orientation| ipad.include?(orientation) }, ipad.join(' ')
end
tests.build_configurations.each do |config|
  settings = config.build_settings
  check "QAppTests[#{config.name}] TEST_HOST 指向 QApp", settings['TEST_HOST'].to_s.include?('QApp.app') && settings['BUNDLE_LOADER'] == '$(TEST_HOST)'
  check "QAppTests[#{config.name}] bundle id", settings['PRODUCT_BUNDLE_IDENTIFIER'] == "#{BUNDLE_ID}.tests", settings['PRODUCT_BUNDLE_IDENTIFIER'].to_s
  check "QAppTests[#{config.name}] 最低 iOS 17", settings['IPHONEOS_DEPLOYMENT_TARGET'] == DEPLOYMENT_TARGET
end

# 本地 Swift Package 引用
package_refs = project.root_object.package_references
local_refs = package_refs.select { |ref| ref.is_a?(Xcodeproj::Project::Object::XCLocalSwiftPackageReference) }
check '工程引用本地 Swift Package QAppCore', local_refs.any? { |ref| ref.relative_path == CORE_PACKAGE }, local_refs.map(&:relative_path).join(', ')
check 'QAppCore/Package.swift 存在', (ROOT + CORE_PACKAGE + 'Package.swift').file?
package_manifest = (ROOT + CORE_PACKAGE + 'Package.swift').read
check 'Package.swift 声明 QAppCore 库产品', package_manifest.include?('.library(name: "QAppCore"')
check 'Package.swift 声明 QAppCoreTests 测试 target', package_manifest.include?('name: "QAppCoreTests"')
[app, tests].each do |target|
  dependencies = target.package_product_dependencies
  check "#{target.name} 链接 QAppCore 产品", dependencies.any? { |dependency| dependency.product_name == CORE_PACKAGE }
  framework_products = target.frameworks_build_phase.files.filter_map(&:product_ref).map(&:product_name)
  check "#{target.name} Frameworks 阶段包含 QAppCore", framework_products.include?(CORE_PACKAGE), framework_products.join(', ')
end
check 'CSQLite 模块映射存在', (ROOT + CORE_PACKAGE + 'Sources/CSQLite/module.modulemap').file? && (ROOT + CORE_PACKAGE + 'Sources/CSQLite/shim.h').file?

# 源文件 / 资源引用完整性
check '工程无写死 SDK 路径的 Foundation.framework 引用',
      project.files.none? { |ref| ref.path.to_s.end_with?('Foundation.framework') }
source_refs = phase_file_refs(app.source_build_phase)
test_source_refs = phase_file_refs(tests.source_build_phase)
resource_refs = phase_file_refs(app.resources_build_phase)

source_rels = source_refs.map { |ref| relative(ROOT, ref.real_path) }.sort
test_source_rels = test_source_refs.map { |ref| relative(ROOT, ref.real_path) }.sort
resource_rels = resource_refs.map { |ref| relative(ROOT, ref.real_path) }.sort

expected_app_sources = swift_files_under(ROOT, APP_TARGET)
expected_test_sources = swift_files_under(ROOT, "#{CORE_PACKAGE}/Tests/QAppCoreTests", TEST_TARGET)
check 'QApp Sources 与 QApp/**/*.swift 一致', source_rels == expected_app_sources,
      "工程 #{source_rels.size} 个 / 磁盘 #{expected_app_sources.size} 个；缺失 #{(expected_app_sources - source_rels).join(', ')}；多余 #{(source_rels - expected_app_sources).join(', ')}"
check 'QAppTests Sources 覆盖核心测试与 App 测试', test_source_rels == expected_test_sources,
      "工程 #{test_source_rels.size} 个 / 磁盘 #{expected_test_sources.size} 个；缺失 #{(expected_test_sources - test_source_rels).join(', ')}；多余 #{(test_source_rels - expected_test_sources).join(', ')}"
check 'QApp 包含 Assets.xcassets 资源', resource_rels.include?("#{APP_TARGET}/Resources/Assets.xcassets"), resource_rels.join(', ')
check 'QApp 资源文件类型为 asset catalog',
      resource_refs.any? { |ref| ref.path == 'Assets.xcassets' && ref.last_known_file_type == 'folder.assetcatalog' }

missing_files = project.files.reject { |ref| ref.source_tree.to_s == 'BUILT_PRODUCTS_DIR' }.reject { |ref| ref.real_path.exist? }
check '所有 PBXFileReference 在磁盘上存在', missing_files.empty?, missing_files.map(&:path).join(', ')
check 'App 源文件均为已存在的 .swift', source_refs.all? { |ref| ref.real_path.exist? && ref.real_path.extname == '.swift' }
check '测试源文件均为已存在的 .swift', test_source_refs.all? { |ref| ref.real_path.exist? && ref.real_path.extname == '.swift' }

# 共享 scheme
scheme_path = PROJECT_PATH + 'xcshareddata/xcschemes' + "#{APP_TARGET}.xcscheme"
check '共享 scheme QApp.xcscheme 存在', scheme_path.file?
if scheme_path.file?
  begin
    scheme_xml = REXML::Document.new(scheme_path.read)
  rescue REXML::ParseException => e
    check 'QApp.xcscheme 为合法 XML', false, e.message.lines.first.to_s.strip
    scheme_xml = nil
  end
  if scheme_xml
    ids_for = lambda do |xpath|
      REXML::XPath.match(scheme_xml, xpath).map { |element| element.attributes['BlueprintIdentifier'] }
    end
    build_ids = ids_for.call('//BuildAction/BuildActionEntries/BuildActionEntry/BuildableReference')
    test_ids = ids_for.call('//TestAction/Testables/TestableReference/BuildableReference')
    launch_ids = ids_for.call('//LaunchAction/BuildableProductRunnable/BuildableReference')
    check 'scheme BuildAction 构建 QApp', build_ids.include?(app.uuid), build_ids.join(', ')
    check 'scheme TestAction 运行 QAppTests', test_ids.include?(tests.uuid), test_ids.join(', ')
    check 'scheme LaunchAction/ProfileAction 启动 QApp', launch_ids.include?(app.uuid), launch_ids.join(', ')
    check 'scheme 引用同一工程容器', scheme_path.read.include?('container:QApp.xcodeproj')
    check 'scheme 仍为共享位置', scheme_path.relative_path_from(ROOT).to_s == 'QApp.xcodeproj/xcshareddata/xcschemes/QApp.xcscheme'
  end
end

# 资源目录内容
assets = ROOT + APP_TARGET + 'Resources' + 'Assets.xcassets'
icon_png = assets + 'AppIcon.appiconset' + 'AppIcon-1024.png'
icon_json = assets + 'AppIcon.appiconset' + 'Contents.json'
icon_size = icon_png.file? ? icon_png.binread(24).byteslice(16, 8).unpack('NN') : nil
check 'AppIcon PNG 存在且为 1024x1024',
      icon_size == [1024, 1024],
      icon_size ? icon_size.join('x') : '缺失'
check 'AppIcon Contents.json 引用 AppIcon-1024.png',
      icon_json.file? && JSON.parse(icon_json.read).fetch('images', []).any? { |image| image['filename'] == 'AppIcon-1024.png' }
miiuix_tokens = ROOT + APP_TARGET + 'Miuix' + 'MiuixTokens.swift'
check 'MiuixTokens.swift 已纳入 QApp Sources', source_rels.include?("#{APP_TARGET}/Miuix/MiuixTokens.swift")
check 'Miuix primary token 为 #3482FF/#277AF7',
      miiuix_tokens.file? && miiuix_tokens.read.include?('primary = miuixColor(light: 0xFF3482FF, dark: 0xFF277AF7)')
check '设计 token 源文件存在', (ROOT + 'design/miuix-tokens.json').file?

def colorset_hex(color_entry)
  components = color_entry.fetch('color').fetch('components')
  format('#%02X%02X%02X', *%w[red green blue].map { |key| (components.fetch(key).to_f * 255).round })
rescue StandardError
  nil
end

accent_path = assets + 'AccentColor.colorset' + 'Contents.json'
accent_valid = accent_path.file? && begin
  data = JSON.parse(accent_path.read)
  data.fetch('colors').all? { |entry| entry.dig('color', 'components') }
rescue StandardError
  false
end
check '颜色资源 AccentColor.colorset 有效', accent_valid
if accent_valid
  entries = JSON.parse(accent_path.read).fetch('colors')
  light = entries.find { |entry| entry['appearances'].nil? }
  dark = entries.find { |entry| entry.dig('appearances', 0, 'value') == 'dark' }
  check 'AccentColor 浅色 = Miuix primary #3482FF', light && colorset_hex(light) == '#3482FF', light ? colorset_hex(light).to_s : '缺失'
  check 'AccentColor 深色 = Miuix primary #277AF7', dark && colorset_hex(dark) == '#277AF7', dark ? colorset_hex(dark).to_s : '缺失'
end
check 'Assets.xcassets 根 Contents.json 有效', JSON.parse((assets + 'Contents.json').read).fetch('info').fetch('version') == 1

# 结论
puts
if @failures.empty?
  puts '校验通过：工程结构、目标配置、源码/资源引用、本地 Swift Package 与共享 scheme 均完整。'
  puts '注意：本脚本仅使用 ruby xcodeproj 做静态校验；当前 Linux 环境未执行 xcodebuild。'
else
  warn "校验失败（#{@failures.size} 项）：#{@failures.join('；')}"
  exit 1
end
