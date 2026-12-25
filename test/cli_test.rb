# frozen_string_literal: true

require 'test_helper'
require 'stringio'

class CLITest < ArchSpecTest
  def test_global_help_and_version
    help = StringIO.new
    version = StringIO.new

    help_status = ArchSpec::CLI.run(['help'], output: help, error: StringIO.new)
    version_status = ArchSpec::CLI.run(['version'], output: version, error: StringIO.new)

    assert_equal 0, help_status
    assert_match(/archspec help \[COMMAND\]/, help.string)
    assert_equal 0, version_status
    assert_equal "#{ArchSpec::VERSION}\n", version.string
  end

  def test_unknown_commands_are_usage_errors
    error = StringIO.new

    status = ArchSpec::CLI.run(['frobnicate'], output: StringIO.new, error: error)

    assert_equal 64, status
    assert_match(/archspec: error: unknown command: frobnicate/, error.string)
  end

  def test_reflection_help_does_not_need_an_application
    output = StringIO.new
    assert_equal 0, ArchSpec::CLI.run(['reflect', '--help'], output: output, error: StringIO.new)
    assert_match(/--environment/, output.string)
  end

  def test_reflection_requires_explicit_facts_configuration
    with_project do |root|
      write "#{root}/Archspec.rb", "component :models, in: 'app/models/**/*.rb'\n"
      error = StringIO.new
      assert_equal 1, ArchSpec::CLI.run(['reflect', '--config', "#{root}/Archspec.rb"], output: StringIO.new, error: error)
      assert_match(/no facts configured/, error.string)
      refute_path_exists "#{root}/archspec_facts"
    end
  end

  def test_help_is_returned_without_exiting_the_caller
    output = StringIO.new

    status = ArchSpec::CLI.run(['check', '--help'], output: output, error: StringIO.new)

    assert_equal 0, status
    assert_match(/Usage: archspec check/, output.string)
  end

  def test_invalid_options_are_usage_errors_and_init_does_not_create_them
    with_project do |root|
      error = StringIO.new
      status = Dir.chdir(root) do
        ArchSpec::CLI.run(['init', '--wat'], output: StringIO.new, error: error)
      end

      assert_equal 64, status
      assert_match(/invalid option: --wat/, error.string)
      refute_path_exists "#{root}/--wat"
    end
  end

  def test_config_syntax_errors_are_reported_without_escaping_the_cli
    with_project do |root|
      write "#{root}/Archspec.rb", "component :models, in: \"app/models/**/*.rb\"\n{\n"
      error = StringIO.new

      status = Dir.chdir(root) do
        ArchSpec::CLI.run(['check'], output: StringIO.new, error: error)
      end

      assert_equal 1, status
      assert_match(/archspec: error: could not load Archspec\.rb/, error.string)
      assert_match(/syntax error/i, error.string)
    end
  end

  def test_malformed_todo_files_are_reported_without_escaping_the_cli
    with_project do |root|
      write "#{root}/Archspec.rb", <<~RUBY
        component :models, in: "app/models/**/*.rb"
        todo "archspec_todo.yml"
      RUBY
      write "#{root}/archspec_todo.yml", "violations: [\n"
      error = StringIO.new

      status = Dir.chdir(root) do
        ArchSpec::CLI.run(['check'], output: StringIO.new, error: error)
      end

      assert_equal 1, status
      assert_match(/could not load todo file/, error.string)
    end
  end

  def test_init_uses_default_root
    with_project do |root|
      output = StringIO.new
      status = Dir.chdir(root) { ArchSpec::CLI.run(['init'], output: output, error: StringIO.new) }

      assert_equal 0, status
      assert_match(/Created Archspec\.rb/, output.string)

      config = File.read("#{root}/Archspec.rb")
      refute_match(/ArchSpec\.define/, config)
      refute_match(/root\s+["']\./, config)
      refute_match(/preset/, config)
      assert_match(/architecture :rails/, config)
    end
  end

  def test_init_protects_existing_files_unless_forced
    with_project do |root|
      write "#{root}/Architecture.rb", "existing\n"
      error = StringIO.new

      protected_status = Dir.chdir(root) do
        ArchSpec::CLI.run(['init', 'Architecture.rb'], output: StringIO.new, error: error)
      end
      forced_status = Dir.chdir(root) do
        ArchSpec::CLI.run(['init', 'Architecture.rb', '--force'], output: StringIO.new, error: StringIO.new)
      end

      assert_equal 1, protected_status
      assert_match(/already exists/, error.string)
      assert_equal 0, forced_status
      assert_equal "architecture :rails\n", File.read("#{root}/Architecture.rb")
    end
  end

  def test_check_returns_nonzero_on_violations
    with_project do |root|
      write "#{root}/Archspec.rb", <<~RUBY
        component :models, in: "app/models/**/*.rb"
        component :controllers, in: "app/controllers/**/*.rb"
        models.cannot_use :controllers
      RUBY

      write "#{root}/app/models/user.rb", "class User; UsersController; end\n"
      write "#{root}/app/controllers/users_controller.rb", "class UsersController; end\n"

      output = StringIO.new
      status = Dir.chdir(root) { ArchSpec::CLI.run(['check'], output: output, error: StringIO.new) }

      assert_equal 1, status
      assert_match(/architecture violation/, output.string)
      assert_match(/dependencies.forbid/, output.string)
    end
  end

  def test_check_reports_model_dependencies_from_erb_components
    with_project do |root|
      write "#{root}/Archspec.rb", <<~RUBY
        component :views, in: 'app/views/**/*.erb'
        component :models, in: 'app/models/**/*.rb'
        views.cannot_use :models
      RUBY
      write "#{root}/app/models/user.rb", "class User; end\n"
      write "#{root}/app/views/users/index.html.erb", <<~ERB
        <h1>Users</h1>
        <%= User.count %>
      ERB

      output = StringIO.new
      error = StringIO.new
      status = Dir.chdir(root) do
        ArchSpec::CLI.run(['check', '--format', 'json'], output: output, error: error)
      end

      violations = JSON.parse(output.string).fetch('violations')
      assert_equal ['dependencies.forbid'], violations.map { |violation| violation.fetch('rule') }
      assert_equal 1, status, error.string
      violation = violations.first
      assert_equal 'views must not depend on models', violation.fetch('message')
      assert_equal 'app/views/users/index.html.erb', violation.fetch('path')
      assert_equal 2, violation.fetch('line')
    end
  end

  def test_check_respects_suppression_comments_in_erb_components
    with_project do |root|
      write "#{root}/Archspec.rb", <<~RUBY
        component :views, in: 'app/views/**/*.erb'
        component :models, in: 'app/models/**/*.rb'
        views.cannot_use :models
      RUBY
      write "#{root}/app/models/user.rb", "class User; end\n"
      write "#{root}/app/views/users/erb_comment.html.erb", <<~ERB
        <%# archspec:disable-next-line dependencies.forbid -- accepted boundary %>
        <%= User.count %>
        <%= User.count %>
      ERB
      write "#{root}/app/views/users/ruby_comment.html.erb", <<~ERB
        <%
          # archspec:disable-next-line dependencies.forbid -- accepted boundary
          User.count
        %>
        <%= User.count %>
      ERB

      output = StringIO.new
      error = StringIO.new
      status = Dir.chdir(root) do
        ArchSpec::CLI.run(['check', '--format', 'json'], output: output, error: error)
      end

      assert_equal 1, status, error.string
      assert_empty error.string
      violations = JSON.parse(output.string).fetch('violations')
      assert_equal 2, violations.size
      violations.each do |violation|
        assert_equal 'dependencies.forbid', violation.fetch('rule')
        assert_equal 'views must not depend on models', violation.fetch('message')
      end
      assert_equal [
        ['app/views/users/erb_comment.html.erb', 3],
        ['app/views/users/ruby_comment.html.erb', 5]
      ], violations.map { |violation| [violation.fetch('path'), violation.fetch('line')] }.sort
    end
  end

  def test_check_rejects_wrapped_definitions
    with_project do |root|
      write "#{root}/Archspec.rb", <<~RUBY
        ArchSpec.define do
          component :models, in: "app/models/**/*.rb"
        end
      RUBY

      write "#{root}/app/models/user.rb", "class User; end\n"

      error = StringIO.new
      status = Dir.chdir(root) { ArchSpec::CLI.run(['check'], output: StringIO.new, error: error) }

      assert_equal 1, status
      assert_match(/declared no components or rules/, error.string)
      assert_match(/do not wrap declarations in ArchSpec\.define/, error.string)
    end
  end

  def test_config_resolves_immediate_dsl_operations_from_its_own_directory
    with_project do |root|
      write "#{root}/config/architecture.rb", <<~RUBY
        root ".."
        source "engines/*/app/**/*.rb"
        each_directory "engines/*" do |name, path|
          component name, in: "\#{path}/**/*.rb"
        end
      RUBY
      write "#{root}/engines/billing/app/models/invoice.rb", "class Invoice; end\n"

      output = StringIO.new
      status = Dir.chdir(root) do
        ArchSpec::CLI.run(
          ['check', '--config', 'config/architecture.rb'],
          output: output,
          error: StringIO.new
        )
      end

      assert_equal 0, status
      assert_match(/1 files, 1 constants/, output.string)
    end
  end

  def test_check_reports_unmatched_paths_read_from_another_file_at_the_component_line
    with_project do |root|
      write "#{root}/core_files.txt", "app/models/user.rb\napp/models/gone.rb\n"
      write "#{root}/Archspec.rb", <<~RUBY
        component :core, in: File.readlines(File.join(__dir__, "core_files.txt"), chomp: true)
        no_unmatched_paths
      RUBY
      write "#{root}/app/models/user.rb", "class User; end\n"

      output = StringIO.new
      status = Dir.chdir(root) { ArchSpec::CLI.run(['check'], output: output, error: StringIO.new) }

      assert_equal 1, status
      assert_equal 1, output.string.scan('[components.unmatched_path]').size
      assert_match(/app\/models\/gone\.rb in core matches no analyzed file/, output.string)
      assert_match(/^Archspec\.rb:1:1$/, output.string)
    end
  end

  def test_check_reports_unmatched_preset_paths_at_the_architecture_line
    with_project do |root|
      write "#{root}/Archspec.rb", <<~RUBY
        no_unmatched_paths
        architecture :layered, layers: { interface: "app/controllers/gone.rb", domain: "app/models/**/*.rb" }
      RUBY
      write "#{root}/app/models/user.rb", "class User; end\n"

      output = StringIO.new
      status = Dir.chdir(root) { ArchSpec::CLI.run(['check'], output: output, error: StringIO.new) }

      assert_equal 1, status
      assert_match(/app\/controllers\/gone\.rb in interface matches no analyzed file/, output.string)
      assert_match(/^Archspec\.rb:2:1$/, output.string)
    end
  end

  def test_check_scopes_output_to_given_paths
    with_project do |root|
      write "#{root}/Archspec.rb", <<~RUBY
        component :models, in: "app/models/**/*.rb"
        component :controllers, in: "app/controllers/**/*.rb"
        models.cannot_use :controllers
      RUBY

      write "#{root}/app/models/user.rb", "class User; UsersController; end\n"
      write "#{root}/app/models/account.rb", "class Account; UsersController; end\n"
      write "#{root}/app/controllers/users_controller.rb", "class UsersController; end\n"

      output = StringIO.new
      status = Dir.chdir(root) do
        ArchSpec::CLI.run(['check', 'app/models/account.rb'], output: output, error: StringIO.new)
      end

      assert_equal 1, status
      assert_match(/account\.rb/, output.string)
      refute_match(/user\.rb:/, output.string)

      clean_output = StringIO.new
      clean_status = Dir.chdir(root) do
        ArchSpec::CLI.run(['check', 'app/controllers'], output: clean_output, error: StringIO.new)
      end

      assert_equal 0, clean_status
    end
  end

  def test_check_rejects_paths_with_update_todo
    with_project do |root|
      write "#{root}/Archspec.rb", "component :models, in: \"app/models/**/*.rb\"\n"
      write "#{root}/app/models/user.rb", "class User; end\n"

      error = StringIO.new
      status = Dir.chdir(root) do
        ArchSpec::CLI.run(['check', '--update-todo', 'app/models'], output: StringIO.new, error: error)
      end

      assert_equal 1, status
      assert_match(/cannot combine/, error.string)
    end
  end

  def test_check_requires_a_configured_todo_before_updating
    with_project do |root|
      write "#{root}/Archspec.rb", "component :models, in: \"app/models/**/*.rb\"\n"
      error = StringIO.new

      status = Dir.chdir(root) do
        ArchSpec::CLI.run(['check', '--update-todo'], output: StringIO.new, error: error)
      end

      assert_equal 1, status
      assert_match(/no todo configured/, error.string)
    end
  end

  def test_check_rejects_unknown_formats_before_loading_the_project
    error = StringIO.new

    status = ArchSpec::CLI.run(['check', '--format', 'xml'], output: StringIO.new, error: error)

    assert_equal 64, status
    assert_match(/unknown format: "xml"/, error.string)
  end

  def test_check_updates_todo_file
    with_project do |root|
      write "#{root}/Archspec.rb", <<~RUBY
        component :models, in: "app/models/**/*.rb"
        component :controllers, in: "app/controllers/**/*.rb"
        models.cannot_use :controllers
        todo "archspec_todo.yml"
      RUBY
      write "#{root}/app/models/user.rb", "class User; UsersController; end\n"
      write "#{root}/app/controllers/users_controller.rb", "class UsersController; end\n"

      output = StringIO.new
      status = Dir.chdir(root) { ArchSpec::CLI.run(['check', '--update-todo'], output: output, error: StringIO.new) }

      assert_equal 0, status
      assert_match(/Updated archspec_todo\.yml with 1 entry\./, output.string)
      assert_path_exists "#{root}/archspec_todo.yml"

      recheck = StringIO.new
      recheck_status = Dir.chdir(root) { ArchSpec::CLI.run(['check'], output: recheck, error: StringIO.new) }

      assert_equal 0, recheck_status
      assert_match(/ArchSpec passed/, recheck.string)
    end
  end

  def test_check_todo_fails_on_obsolete_entries
    with_project do |root|
      write "#{root}/Archspec.rb", <<~RUBY
        component :models, in: "app/models/**/*.rb"
        component :controllers, in: "app/controllers/**/*.rb"
        models.cannot_use :controllers
        todo "archspec_todo.yml"
      RUBY
      write "#{root}/app/models/user.rb", "class User; UsersController; end\n"
      write "#{root}/app/controllers/users_controller.rb", "class UsersController; end\n"
      Dir.chdir(root) { ArchSpec::CLI.run(['check', '--update-todo'], output: StringIO.new, error: StringIO.new) }

      fresh = StringIO.new
      fresh_status = Dir.chdir(root) { ArchSpec::CLI.run(['check', '--check-todo'], output: fresh, error: StringIO.new) }

      assert_equal 0, fresh_status
      assert_match(/ArchSpec passed/, fresh.string)

      write "#{root}/app/models/user.rb", "class User; end\n"

      plain = StringIO.new
      plain_status = Dir.chdir(root) { ArchSpec::CLI.run(['check'], output: plain, error: StringIO.new) }
      assert_equal 0, plain_status

      stale = StringIO.new
      stale_status = Dir.chdir(root) { ArchSpec::CLI.run(['check', '--check-todo'], output: stale, error: StringIO.new) }

      assert_equal 1, stale_status
      assert_match(/1 obsolete todo entry matches no current violation/, stale.string)
      assert_match(%r{app/models/user\.rb: models must not depend on controllers \[dependencies\.forbid\]}, stale.string)
      assert_match(/User references UsersController/, stale.string)
      assert_match(/--update-todo/, stale.string)
      assert_match(/ArchSpec found no violations/, stale.string)
      refute_match(/ArchSpec passed/, stale.string)
    end
  end

  def test_check_todo_json_lists_obsolete_entries
    with_project do |root|
      write "#{root}/Archspec.rb", <<~RUBY
        component :models, in: "app/models/**/*.rb"
        component :controllers, in: "app/controllers/**/*.rb"
        models.cannot_use :controllers
        todo "archspec_todo.yml"
      RUBY
      write "#{root}/app/models/user.rb", "class User; UsersController; end\n"
      write "#{root}/app/controllers/users_controller.rb", "class UsersController; end\n"
      Dir.chdir(root) { ArchSpec::CLI.run(['check', '--update-todo'], output: StringIO.new, error: StringIO.new) }
      write "#{root}/app/models/user.rb", "class User; end\n"

      output = StringIO.new
      status = Dir.chdir(root) do
        ArchSpec::CLI.run(['check', '--check-todo', '--format', 'json'], output: output, error: StringIO.new)
      end
      report = JSON.parse(output.string)

      assert_equal 1, status
      assert_empty report['violations']
      assert_equal 1, report['obsolete_todo'].size
      assert_equal 'dependencies.forbid', report['obsolete_todo'].first['rule']
      assert_equal 'app/models/user.rb', report['obsolete_todo'].first['path']

      without = StringIO.new
      Dir.chdir(root) { ArchSpec::CLI.run(['check', '--format', 'json'], output: without, error: StringIO.new) }
      refute JSON.parse(without.string).key?('obsolete_todo')
    end
  end

  def test_check_todo_json_gives_obsolete_entries_a_fixed_shape
    with_project do |root|
      write "#{root}/Archspec.rb", <<~RUBY
        component :models, in: "app/models/**/*.rb"
        todo "archspec_todo.yml"
      RUBY
      write "#{root}/app/models/user.rb", "class User; end\n"
      write "#{root}/archspec_todo.yml", <<~YAML
        violations:
        - id: 0123456789abcdef01234567
          rule: dependencies.forbid
          path: app/models/user.rb
          line: 3
          owner: someone
        - deadbeefdeadbeefdeadbeef
      YAML

      output = StringIO.new
      Dir.chdir(root) do
        ArchSpec::CLI.run(['check', '--check-todo', '--format', 'json'], output: output, error: StringIO.new)
      end
      old_format, bare = JSON.parse(output.string)['obsolete_todo']

      assert_equal({ 'id' => '0123456789abcdef01234567', 'rule' => 'dependencies.forbid',
                     'path' => 'app/models/user.rb', 'message' => nil, 'evidence' => nil }, old_format)
      assert_equal({ 'id' => 'deadbeefdeadbeefdeadbeef', 'rule' => nil, 'path' => nil, 'message' => nil,
                     'evidence' => nil }, bare)
    end
  end

  def test_check_todo_scopes_obsolete_entries_to_path_arguments
    with_project do |root|
      write "#{root}/Archspec.rb", <<~RUBY
        component :models, in: "app/models/**/*.rb"
        component :controllers, in: "app/controllers/**/*.rb"
        models.cannot_use :controllers
        controllers.cannot_use :models
        todo "archspec_todo.yml"
      RUBY
      write "#{root}/app/models/user.rb", "class User; UsersController; end\n"
      write "#{root}/app/controllers/users_controller.rb", "class UsersController; User; end\n"
      Dir.chdir(root) { ArchSpec::CLI.run(['check', '--update-todo'], output: StringIO.new, error: StringIO.new) }
      write "#{root}/app/models/user.rb", "class User; end\n"
      File.write("#{root}/archspec_todo.yml", File.read("#{root}/archspec_todo.yml") + "- deadbeefdeadbeefdeadbeef\n")

      scoped = StringIO.new
      scoped_status = Dir.chdir(root) do
        ArchSpec::CLI.run(['check', 'app/controllers', '--check-todo'], output: scoped, error: StringIO.new)
      end
      assert_equal 0, scoped_status
      refute_match(/obsolete/, scoped.string)

      whole = StringIO.new
      whole_status = Dir.chdir(root) { ArchSpec::CLI.run(['check', '--check-todo'], output: whole, error: StringIO.new) }
      assert_equal 1, whole_status
      assert_match(/2 obsolete todo entries/, whole.string)
      assert_match(/deadbeefdeadbeefdeadbeef/, whole.string)
    end
  end

  def test_check_todo_fails_when_the_todo_file_is_missing
    with_project do |root|
      write "#{root}/Archspec.rb", <<~RUBY
        component :models, in: "app/models/**/*.rb"
        todo "archspec_todo.yml"
      RUBY
      write "#{root}/app/models/user.rb", "class User; end\n"

      error = StringIO.new
      status = Dir.chdir(root) { ArchSpec::CLI.run(['check', '--check-todo'], output: StringIO.new, error: error) }

      assert_equal 1, status
      assert_match(/todo file archspec_todo\.yml does not exist/, error.string)

      plain_status = Dir.chdir(root) { ArchSpec::CLI.run(['check'], output: StringIO.new, error: StringIO.new) }
      assert_equal 0, plain_status
    end
  end

  def test_update_todo_counts_entries_not_diagnostics
    with_project do |root|
      write "#{root}/Archspec.rb", <<~RUBY
        component :models, in: "app/models/**/*.rb"
        component :controllers, in: "app/controllers/**/*.rb"
        models.cannot_use :controllers
        todo "archspec_todo.yml"
      RUBY
      write "#{root}/app/models/user.rb", "class User\n  UsersController\n  UsersController\nend\n"
      write "#{root}/app/controllers/users_controller.rb", "class UsersController; end\n"

      output = StringIO.new
      Dir.chdir(root) { ArchSpec::CLI.run(['check', '--update-todo'], output: output, error: StringIO.new) }

      assert_match(/with 1 entry\./, output.string)
    end
  end

  def test_check_todo_treats_a_listed_parse_error_as_obsolete
    with_project do |root|
      write "#{root}/Archspec.rb", <<~RUBY
        component :models, in: "app/models/**/*.rb"
        todo "archspec_todo.yml"
      RUBY
      write "#{root}/app/models/user.rb", "class User\n  def call\n"

      json = StringIO.new
      Dir.chdir(root) { ArchSpec::CLI.run(['check', '--format', 'json'], output: json, error: StringIO.new) }
      parse_error = JSON.parse(json.string)['violations'].first
      assert_equal 'parser.syntax', parse_error['rule']
      write "#{root}/archspec_todo.yml", "violations:\n- #{parse_error['id']}\n"

      output = StringIO.new
      status = Dir.chdir(root) { ArchSpec::CLI.run(['check', '--check-todo'], output: output, error: StringIO.new) }

      assert_equal 1, status
      assert_match(/1 obsolete todo entry/, output.string)
      assert_match(/#{parse_error['id']}/, output.string)
    end
  end

  def test_check_todo_rejects_update_todo_and_requires_a_configured_todo
    with_project do |root|
      write "#{root}/Archspec.rb", "component :models, in: \"app/models/**/*.rb\"\n"
      write "#{root}/app/models/user.rb", "class User; end\n"

      error = StringIO.new
      status = Dir.chdir(root) do
        ArchSpec::CLI.run(['check', '--check-todo', '--update-todo'], output: StringIO.new, error: error)
      end
      assert_equal 1, status
      assert_match(/cannot combine --update-todo with --check-todo/, error.string)

      error = StringIO.new
      status = Dir.chdir(root) { ArchSpec::CLI.run(['check', '--check-todo'], output: StringIO.new, error: error) }
      assert_equal 1, status
      assert_match(/no todo configured/, error.string)
    end
  end

  def test_update_todo_never_accepts_parse_errors
    with_project do |root|
      write "#{root}/Archspec.rb", <<~RUBY
        component :models, in: "app/models/**/*.rb"
        todo "archspec_todo.yml"
      RUBY
      write "#{root}/app/models/user.rb", "class User\n  def call\n"

      output = StringIO.new
      status = Dir.chdir(root) { ArchSpec::CLI.run(['check', '--update-todo'], output: output, error: StringIO.new) }

      assert_equal 0, status
      assert_match(/with 0 entries/, output.string)

      recheck = StringIO.new
      recheck_status = Dir.chdir(root) { ArchSpec::CLI.run(['check'], output: recheck, error: StringIO.new) }

      assert_equal 1, recheck_status
      assert_match(/parser\.syntax/, recheck.string)
    end
  end

  def test_json_format
    with_project do |root|
      write "#{root}/Archspec.rb", <<~RUBY
        component :models, in: "app/models/**/*.rb"
      RUBY

      write "#{root}/app/models/user.rb", "class User; end\n"

      output = StringIO.new
      status = Dir.chdir(root) { ArchSpec::CLI.run(['check', '--format', 'json'], output: output, error: StringIO.new) }

      assert_equal 0, status
      parsed = JSON.parse(output.string)
      assert_equal 1, parsed.fetch('files')
      assert parsed.fetch('analysis').key?('unresolved_constants')
      assert_equal [], parsed.fetch('violations')
    end
  end

  def test_explain_file
    with_project do |root|
      write "#{root}/Archspec.rb", <<~RUBY
        component :models, in: "app/models/**/*.rb"
      RUBY

      write "#{root}/app/models/user.rb", "class User; end\n"

      output = StringIO.new
      status = Dir.chdir(root) { ArchSpec::CLI.run(['explain', 'app/models/user.rb'], output: output, error: StringIO.new) }

      assert_equal 0, status
      assert_match(/defined constants: User/, output.string)
      assert_match(%r{components:\n    models: matched file pattern app/models/\*\*/\*\.rb}, output.string)
    end
  end

  def test_explain_file_claimed_by_a_component_inside_a_default_ignore
    with_project do |root|
      write "#{root}/Archspec.rb", <<~RUBY
        component :billing, in: "vendor/engines/billing/**/*.rb"
      RUBY

      write "#{root}/vendor/engines/billing/app/models/invoice.rb", "class Invoice; end\n"

      output = StringIO.new
      status = Dir.chdir(root) do
        ArchSpec::CLI.run(['explain', 'vendor/engines/billing/app/models/invoice.rb'], output: output, error: StringIO.new)
      end

      assert_equal 0, status
      assert_match(/defined constants: Invoice/, output.string)
      assert_match(%r{billing: matched file pattern vendor/engines/billing/\*\*/\*\.rb}, output.string)
    end
  end

  def test_explain_file_includes_suppressions
    with_project do |root|
      write "#{root}/Archspec.rb", <<~RUBY
        component :models, in: "app/models/**/*.rb"
      RUBY

      write "#{root}/app/models/user.rb", <<~RUBY
        class User
          # archspec:disable-next-line dependencies.forbid -- accepted boundary
          UsersController
        end
      RUBY

      output = StringIO.new
      status = Dir.chdir(root) { ArchSpec::CLI.run(['explain', 'app/models/user.rb'], output: output, error: StringIO.new) }

      assert_equal 0, status
      assert_match(/suppressions:/, output.string)
      assert_match(/3 │ dependencies\.forbid -- accepted boundary/, output.string)
    end
  end

  def test_explain_constant
    with_project do |root|
      write "#{root}/Archspec.rb", <<~RUBY
        component :models, in: "app/models/**/*.rb"
      RUBY
      write "#{root}/app/models/user.rb", <<~RUBY
        class User < ApplicationRecord
          def name; end
          def self.find; end
        end
      RUBY

      output = StringIO.new
      status = Dir.chdir(root) do
        ArchSpec::CLI.run(['explain', 'User'], output: output, error: StringIO.new)
      end

      assert_equal 0, status
      assert_match(/kind: class/, output.string)
      assert_match(/superclass: ApplicationRecord/, output.string)
      assert_match(/instance methods: name/, output.string)
      assert_match(/class methods: find/, output.string)
      assert_match(/resolved ancestors: ApplicationRecord/, output.string)
      assert_match(/incoming dependencies:/, output.string)
      assert_match(/analysis gaps:/, output.string)
    end
  end
end
