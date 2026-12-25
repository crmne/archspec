# frozen_string_literal: true

module ArchSpec
  module Rules
    # Backs ArchSpec::DSL::ComponentProxy#must_be_empty. Flags every file in a
    # component that is meant to hold none.
    class MustBeEmptyRule
      attr_reader :source

      def initialize(source)
        @source = source.to_sym
      end

      def merge_key
        [self.class, source]
      end

      def id
        'components.empty'
      end

      def evaluate(graph)
        component = graph.components[source]
        return [] unless component

        component.files.sort.map do |path|
          relative = graph.files[path]&.relative_path || path

          Diagnostic.new(
            rule: id,
            message: "#{source} must stay empty",
            location: SourceLocation.point(path, 1, 1),
            evidence: "#{relative} belongs to #{source}"
          )
        end
      end
    end

    # Backs ArchSpec::DSL::Context#no_unmatched_paths. Flags every exact path in
    # a component's +in:+ that matches no analyzed file.
    class UnmatchedPathsRule
      attr_reader :definition

      def initialize(definition)
        @definition = definition
      end

      def id
        'components.unmatched_path'
      end

      def evaluate(graph)
        definition.component_specs.each_value.flat_map do |spec|
          spec.file_locations.filter_map do |pattern, location|
            next if pattern.strip.empty?
            next if pattern.match?(Graph::GLOB_CHARACTERS)
            next if graph.files.key?(File.absolute_path(pattern, graph.root))

            Diagnostic.new(
              rule: id,
              message: "#{pattern} in #{spec.name} matches no analyzed file",
              location: SourceLocation.point(location.path, location.lineno, 1),
              evidence: pattern
            )
          end
        end
      end
    end
  end
end
