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

    class PartitionRule
      def initialize(among)
        @among = among.map(&:to_sym)
      end

      def id
        'components.partition'
      end

      def evaluate(graph)
        graph.files.filter_map do |path, file|
          owners = (graph.component_names_for_path(path).to_a & @among).sort
          next if owners.size == 1

          if owners.empty?
            message = "#{file.relative_path} belongs to no component in the partition"
          else
            message = "#{file.relative_path} belongs to more than one component in the partition: #{owners.join(', ')}"
          end

          Diagnostic.new(
            rule: id,
            message: message,
            location: SourceLocation.point(path, 1, 1),
            evidence: file.relative_path
          )
        end
      end
    end
  end
end
