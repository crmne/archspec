# frozen_string_literal: true

require_relative 'test_helper'
require 'minitest/mock'

class IgnoreGlobbingTest < ArchSpecTest
  EXTENSIONS = ArchSpec::Analyzer::SOURCES.flat_map(&:extensions).freeze

  SOURCES = [
    'app/**/*.rb', 'lib/**/*.{rb,rake}', '**/*.rb', '{app,lib}/**/*', 'vendor/engines/*/app/**/*.rb',
    '.git/**/*.rb', 'app/**/*.erb', 'APP/**/*.rb', 'tmp/**/*.rb', 'app/[mv]*/**/*.rb'
  ].freeze

  IGNORES = [
    'app/models/legacy/**/*.rb', 'vendor/**/*', 'vendor/engines/legacy/**/*', 'tmp/**/*', '**/*_spec.rb',
    'lib/tasks/*.rake', '{tmp,node_modules}/**/*', 'app/.hidden/**/*', 'App/Models/**/*', 'lib/*.rb',
    'vendor/linked/**/*', './app/views/**/*', 'app/models/[!A-Z]*.rb', 'app/models/[a-z]*.rb',
    '{.,unused}/app/**/*.rb', 'app/{.,none}/models/*.rb', 'app/{models/,none}/*.rb', 'tmp/{..,none}/lib/*.rb',
    'node_modules/../lib/*.rb', '[a]pp/models/*.rb', 'app\\/models/*.rb', 'vendor/{engines,bundle}/**/*_spec.rb'
  ].freeze

  COMPONENTS = [
    ['vendor/engines/**/*.rb', nil], ['vendor/engines/*/app/**/*.rb', 'vendor/engines/*/spec/**/*.rb'],
    ['app/models/**/*.rb', 'app/models/legacy/**/*.rb'], ['**/*.rb', nil], ['tmp/cache/**/*.rb', nil],
    ['vendor/linked/**/*.rb', nil], ['{app,lib}/**/*.rb', '**/*_spec.rb'], ['.git/hooks/*.rb', nil],
    ['vendor/engines/*/app/**/[!A-Z]*.rb', nil], ['vendor/{.,none}/engines/**/*.rb', 'vendor/engines/{..,x}/engines/*/spec/*.rb'],
    ['vendor/engines/{billing/,none}/app/**/*.rb', nil]
  ].freeze

  def test_source_files_match_globbing_every_ignore_for_fixed_definitions
    with_tree do |root|
      SOURCES.product(IGNORES).each do |source, ignore|
        definition = ArchSpec.define do
          source source
          ignore ignore
        end

        assert_same_files definition, root, "source #{source}, ignore #{ignore}"
      end

      COMPONENTS.product(IGNORES).each do |(path, except), ignore|
        definition = ArchSpec.define do
          component :part, in: path, except: except
          ignore ignore
        end

        assert_same_files definition, root, "component #{path} except #{except}, ignore #{ignore}"
      end
    end
  end

  def test_source_files_match_globbing_every_ignore_for_random_definitions
    random = Random.new(20_261_221)

    with_tree do |root|
      500.times do |run|
        sources = SOURCES.sample(random.rand(0..2), random: random)
        ignores = IGNORES.sample(random.rand(0..3), random: random)
        components = COMPONENTS.sample(random.rand(0..3), random: random)

        definition = ArchSpec.define do
          source(*sources) unless sources.empty?
          ignore(*ignores) unless ignores.empty?
          components.each_with_index { |(path, except), index| component :"part#{index}", in: path, except: except }
        end

        assert_same_files definition, root, "run #{run}: #{sources} #{ignores} #{components}"
      end
    end
  end

  def test_an_ignored_directory_holding_no_candidate_is_not_walked
    with_tree do |root|
      definition = ArchSpec.define { source 'app/**/*.rb' }

      globbed = globbed_patterns { source_files(definition, root) }

      assert_equal ["#{root}/app/**/*.rb"], globbed
    end
  end

  def test_an_ignored_directory_holding_a_candidate_is_still_walked
    with_tree do |root|
      definition = ArchSpec.define { component :engines, in: 'vendor/engines/**/*.rb' }

      globbed = globbed_patterns { source_files(definition, root) }

      assert_includes globbed, "#{root}/vendor/**/*"
      refute_includes globbed, "#{root}/.git/**/*"
      refute_includes globbed, "#{root}/node_modules/**/*"
    end
  end

  def test_source_files_match_globbing_every_ignore_for_non_ascii_ignores
    with_tree do |root|
      # Decomposed, upper-case and literal spellings of app/modèles: a file
      # system may match the first two against the stored name.
      ["app/mode\u0300les/**/*", "app/MOD\u00c8LES/**/*", "app/mod\u00e8les/*.rb"].each do |ignore|
        definition = ArchSpec.define do
          source 'app/**/*.rb'
          ignore ignore
        end

        assert_same_files definition, root, "ignore #{ignore.inspect}"
        assert_includes globbed_patterns { source_files(definition, root) }, File.absolute_path(ignore, root),
          "ignore #{ignore.inspect} is globbed"
      end
    end
  end

  def test_a_candidate_path_that_is_not_valid_utf8_counts_as_under_every_directory
    path = "/project/app/models/legacy\xE9.rb".dup.force_encoding(Encoding::UTF_8)

    assert ArchSpec::Analyzer.send(:could_match_a_candidate?, '/project/vendor/**/*', [path])
  end

  def test_a_candidate_whose_name_is_not_valid_utf8_is_selected_as_before
    with_tree do |root|
      begin
        File.write(File.join(root, 'app', 'models', "legacy\xE9.rb".b), "# legacy\n")
      rescue Errno::EILSEQ
        skip 'this file system refuses a file name that is not valid UTF-8'
      end
      definition = ArchSpec.define do
        source 'app/**/*.rb'
        ignore 'vendor/**/*'
        ignore 'app/models/legacy*'
      end

      assert_same_files definition, root, 'a non-UTF-8 file name'
    end
  end

  def test_analyze_reports_the_same_files_with_a_large_ignored_directory
    with_tree do |root|
      200.times { |index| write "#{root}/.git/objects/#{format('%02x', index)}/object", 'blob' }
      definition = ArchSpec.define do
        source 'app/models/**/*.rb'
        component :models, in: 'app/models/**/*.rb'
      end

      graph = ArchSpec::Analyzer.analyze(definition, root: root)

      assert_equal %w[app/models/legacy/account.rb app/models/user.rb], graph.files.values.map(&:relative_path).sort
    end
  end

  private

  def with_tree
    with_project do |root|
      root = File.realpath(root)
      files = %w[
        app/models/user.rb app/models/legacy/account.rb app/views/users/index.html.erb app/views/users/show.rb
        app/.hidden/secret.rb app/modèles/chose.rb lib/report.rb lib/tasks/import.rake lib/tasks/nested/sync.rake
        lib/report_spec.rb .git/HEAD .git/hooks/pre_push.rb .git/objects/ab/cdef tmp/cache/generated.rb
        tmp/.hidden/x.rb node_modules/pkg/tool.rb vendor/bundle/gems/rack/lib/rack.rb
        vendor/engines/billing/app/models/invoice.rb vendor/engines/billing/spec/invoice_spec.rb
        vendor/engines/legacy/app/models/ledger.rb shared/engine/app/models/shared.rb
      ]
      files.each { |path| write "#{root}/#{path}", "# #{path}\n" }
      File.symlink("#{root}/shared/engine", "#{root}/vendor/linked")

      yield root
    end
  end

  def assert_same_files(definition, root, label)
    assert_equal globbing_every_ignore(definition, root), source_files(definition, root), label
  end

  def source_files(definition, root)
    ArchSpec::Analyzer.send(:source_files, definition, root, EXTENSIONS)
  end

  def globbed_patterns(&block)
    globbed = []
    glob = Dir.method(:glob)
    recording = lambda do |pattern, *rest, **options|
      globbed << pattern
      glob.call(pattern, *rest, **options)
    end
    Dir.stub(:glob, recording, &block)
    globbed
  end

  # The analyzer's file selection before it skipped unreachable ignores,
  # kept here as the reference the new selection must agree with.
  def globbing_every_ignore(definition, root)
    glob_files = lambda do |patterns|
      patterns.flat_map { |pattern| Dir.glob(File.absolute_path(pattern, root)) }
              .select { |path| File.file?(path) }.map { |path| File.expand_path(path) }.to_set
    end
    claimed = definition.component_specs.values.flat_map do |spec|
      patterns = spec.file_patterns.select { |pattern| definition.claims_default_ignored?(pattern) }
      next [] if patterns.empty?

      (glob_files.call(patterns) - glob_files.call(spec.exclude_patterns)).to_a
    end.to_set
    claimed -= glob_files.call(definition.user_ignore_patterns) unless claimed.empty?
    ignored = glob_files.call(definition.ignore_patterns) - claimed

    definition.analysis_patterns.flat_map { |pattern| Dir.glob(File.absolute_path(pattern, root)) }
              .select { |path| File.file?(path) && path.end_with?(*EXTENSIONS) }
              .map { |path| File.expand_path(path) }.uniq.reject { |path| ignored.include?(path) }.sort
  end
end
