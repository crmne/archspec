# frozen_string_literal: true

module ArchSpec
  # The result of evaluating an +Archspec.rb+ file: the project settings,
  # declared components, and rules. ArchSpec::DSL::Context is mixed into an
  # instance to provide the DSL, and the analyzer and evaluator read it to run
  # the checks. Build one with ArchSpec.define.
  class Definition
    DEFAULT_SOURCE_PATTERNS = [
      'app/**/*.rb',
      'lib/**/*.rb',
      'packs/*/app/**/*.rb',
      'engines/*/app/**/*.rb'
    ].freeze

    DEFAULT_IGNORE_PATTERNS = [
      '.git/**/*',
      '.bundle/**/*',
      'node_modules/**/*',
      'tmp/**/*',
      'vendor/**/*'
    ].freeze

    attr_accessor :name, :root_path, :todo_path, :facts_path, :base_dir
    attr_reader :source_patterns, :ignore_patterns, :user_ignore_patterns, :component_specs, :rules

    # Project macros that define methods, mapped to the arguments that name
    # them: +:all_arguments+ or +:first_argument+.
    attr_reader :method_macros

    def initialize(name = nil)
      @name = name
      @root_path = '.'
      @todo_path = nil
      @facts_path = nil
      @base_dir = nil
      @source_patterns = []
      @ignore_patterns = DEFAULT_IGNORE_PATTERNS.dup
      @user_ignore_patterns = []
      @component_specs = {}
      @rules = []
      @method_macros = {}
      @producers = {}
      @auto_producers = []
    end

    # Producer names mapped to the file that registers them, or nil for a
    # built-in producer. Declaring facts without producers selects Rails.
    def producers
      @producers.empty? ? { 'rails' => nil } : @producers
    end

    # Producers named by +reflect+, whose documents a check requires.
    def declared_producers
      @producers.keys
    end

    # Producers whose facts a check refreshes on its own when they are
    # missing or stale.
    attr_reader :auto_producers

    def add_producer(name, require: nil, auto: false)
      @producers[name.to_s] = require&.to_s
      @auto_producers |= [name.to_s] if auto
      @facts_path ||= 'archspec_facts'
    end

    def add_source_patterns(patterns)
      @source_patterns |= Array(patterns).flatten.compact.map(&:to_s)
    end

    def add_ignore_patterns(patterns)
      patterns = Array(patterns).flatten.compact.map(&:to_s)
      @user_ignore_patterns |= patterns
      @ignore_patterns |= patterns
    end

    def add_component(spec)
      if component_specs.key?(spec.name)
        component_specs.fetch(spec.name).merge!(spec)
      else
        component_specs[spec.name] = spec
      end
    end

    def component?(name)
      component_specs.key?(name.to_sym)
    end

    def add_rule(rule)
      rules << rule
    end

    def add_method_macro(name, from: :all_arguments)
      raise Error, "defines_methods needs a symbol or string, got #{name.inspect}" unless name.is_a?(Symbol) || name.is_a?(String)

      name = name.to_sym
      unless %i[all_arguments first_argument].include?(from)
        raise Error, "defines_methods #{name} from: must be :all_arguments or :first_argument"
      end

      method_macros[name] = from
    end

    # The directory file patterns resolve against: root_path expanded from the
    # directory the Archspec.rb was loaded from (base_dir), or the working
    # directory when built without a file.
    def absolute_root(base = base_dir || Dir.pwd)
      File.expand_path(root_path, base)
    end

    def analysis_patterns
      patterns = source_patterns.empty? ? DEFAULT_SOURCE_PATTERNS.dup : source_patterns.dup
      patterns | component_specs.values.flat_map(&:file_patterns)
    end

    # Whether a component file pattern explicitly reaches into a directory that
    # only a default ignore excludes: its literal leading directories, before
    # any glob character, sit inside that ignore. +vendor/engines/*/**/*.rb+
    # does; a broad +**/*.rb+ does not. Ignores the user declared always win.
    def claims_default_ignored?(pattern)
      directory = pattern.sub(%r{\A\./}, '')[/\A[^*?\[{]*/].sub(%r{[^/]*\z}, '')

      (DEFAULT_IGNORE_PATTERNS - user_ignore_patterns).any? do |ignore|
        File.fnmatch?(ignore, "#{directory}_", File::FNM_PATHNAME | File::FNM_DOTMATCH)
      end
    end
  end
end
