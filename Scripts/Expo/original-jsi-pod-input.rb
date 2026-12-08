# Original ExpoModulesJSI binary-consumer composition. Native production stays
# in the original JSI manufacturer; no substitute module or stub is produced.
require 'cocoapods'
require 'digest'
require 'json'
require 'pathname'
require 'uri'

module HanlinOriginalJSIPodInput
  module_function

  def require!(condition, message)
    raise "Original JSI Pod input: #{message}" unless condition
  end

  def active?
    !@input.nil?
  end

  def inventory(directory)
    directory = Pathname.new(directory)
    require!(directory.directory? && !directory.symlink?, 'Missing original JSI XCFramework')
    result = {}
    walk = lambda do |current|
      current.children.sort.each do |path|
        relative = path.relative_path_from(directory).to_s
        if path.symlink?
          require!(path.realpath.to_s.start_with?(directory.realpath.to_s + '/'), 'Escaping JSI native symlink')
          result[relative] = { 'symlink' => path.readlink.to_s }
        elsif path.directory?
          walk.call(path)
        else
          require!(path.file?, 'Special JSI framework member')
          result[relative] = { 'bytes' => path.size, 'sha256' => Digest::SHA256.file(path).hexdigest }
        end
      end
    end
    walk.call(directory)
    require!(!result.empty?, 'Empty JSI native inventory')
    result
  end

  # archive contains the complete Products/ExpoModulesJSI.xcframework tree.
  # expected_inventory comes from actual source-native/canonical admission,
  # not from the installed Pod being checked later.
  def configure!(root:, original_podspec:, podspec_sha256:, archive:, archive_sha256:,
                 expected_inventory:, output:)
    root = Pathname.new(root).realpath
    original = Pathname.new(original_podspec).realpath
    archive = Pathname.new(archive).realpath
    output = Pathname.new(output).expand_path(root)
    require!(!active? || @input.fetch('root') == root.to_s, 'Another application owns this Pod process')
    require!(original.file? && Digest::SHA256.file(original).hexdigest == podspec_sha256,
             'Original JSI podspec changed')
    require!(archive.file? && Digest::SHA256.file(archive).hexdigest == archive_sha256,
             'Original JSI native archive changed')
    require!(expected_inventory.is_a?(Hash) && !expected_inventory.empty?, 'No admitted JSI native inventory')
    spec = Pod::Specification.from_file(original)
    require!(spec.name == 'ExpoModulesJSI' && spec.version.to_s == '58.0.23', 'Unexpected original JSI package')
    before = JSON.parse(spec.to_pretty_json)
    require!(before.fetch('vendored_frameworks') == ['Products/ExpoModulesJSI.xcframework'],
             'Original JSI vendored product path changed')
    facade = Marshal.load(Marshal.dump(before))
    uri = URI::Generic.build(scheme: 'file', path: URI::DEFAULT_PARSER.escape(archive.to_s)).to_s
    facade['source'] = { 'http' => uri, 'sha256' => archive_sha256, 'flatten' => false }
    facade['preserve_paths'] = 'Products/ExpoModulesJSI.xcframework'
    # Keep original metadata, platform minimums, module settings and every
    # dependency. Source production/tests remain with the native manufacturer.
    %w[static_framework header_dir prepare_command script_phase script_phases testspecs].each { |key| facade.delete(key) }
    require!(facade.fetch('dependencies') == before.fetch('dependencies'), 'Original JSI dependencies changed')
    rendered = Pod::Specification.from_json(JSON.generate(facade)).to_pretty_json + "\n"
    require!(output.parent.directory? && !output.symlink?, 'JSI facade owner is missing or linked')
    if output.exist?
      require!(output.read == rendered, 'Existing JSI facade belongs to different native inputs')
    else
      File.write(output, rendered, mode: 'wx')
    end
    @input = { 'root' => root.to_s, 'originalPodspec' => original.to_s,
               'originalPodspecSHA256' => podspec_sha256, 'archive' => archive.to_s,
               'archiveSHA256' => archive_sha256, 'facade' => output.to_s,
               'facadeSHA256' => Digest::SHA256.file(output).hexdigest,
               'expectedInventory' => Marshal.load(Marshal.dump(expected_inventory)) }
    Pod::Podfile.prepend(OriginalDeclaration)
    Pod::Installer.prepend(OriginalInstalledInput)
    @input.reject { |key, _| key == 'expectedInventory' }
  end

  def declaration(requirements)
    copy = requirements.dup
    indexes = copy.each_index.select { |index| copy[index].is_a?(Hash) }
    require!(indexes.length == 1, 'Original JSI source declaration is missing or ambiguous')
    index = indexes.first
    options = copy[index]
    source = options[:path] || options[:podspec]
    original = Pathname.new(@input.fetch('originalPodspec'))
    declared = Pathname.new(source).expand_path(@input.fetch('root')) if source
    canonical = declared.realpath if declared && declared.exist?
    require!([original, original.dirname].include?(canonical),
             'Another JSI source producer was declared')
    copy[index] = options.reject { |key, _| %i[path podspec].include?(key) }
                        .merge(podspec: @input.fetch('facade'))
    copy
  end

  def verify_installed!(installer)
    require!(active?, 'No original native JSI input')
    require!(Digest::SHA256.file(@input.fetch('facade')).hexdigest == @input.fetch('facadeSHA256'),
             'Original JSI facade changed')
    targets = installer.pod_targets.select { |item| item.pod_name == 'ExpoModulesJSI' }
    require!(targets.length == 1, 'Original JSI binary must have one CocoaPods owner')
    directory = installer.sandbox.pod_dir('ExpoModulesJSI').join('Products/ExpoModulesJSI.xcframework')
    require!(inventory(directory) == @input.fetch('expectedInventory'),
             'Installed original JSI differs from the complete admitted native tree')
    require!(Array(targets.first.root_spec.script_phases).empty?, 'A second JSI compiler was introduced')
    true
  end

  module OriginalDeclaration
    def pod(name, *requirements)
      if HanlinOriginalJSIPodInput.active? && name == 'ExpoModulesJSI'
        requirements = HanlinOriginalJSIPodInput.declaration(requirements)
      end
      super(name, *requirements)
    end
  end

  module OriginalInstalledInput
    private

    def ensure_expo_modules_jsi_stub_xcframework
      return super unless HanlinOriginalJSIPodInput.active?
      # Upstream's helper rewrites Info.plist and adds other-platform stubs even
      # when iOS binaries exist. Preserve actual bytes and reject missing ones.
      HanlinOriginalJSIPodInput.verify_installed!(self)
    end
  end
end
