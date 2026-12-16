# frozen_string_literal: true

require_relative 'lib/archspec/version'

Gem::Specification.new do |spec|
  spec.name = 'archspec'
  spec.version = ArchSpec::VERSION
  spec.authors = ['Carmine Paolino']
  spec.email = ['carmine@paolino.me']

  spec.summary = 'Architecture linter for Ruby and Rails.'
  spec.description = 'A static architecture linter for Ruby and Rails. Declare your ' \
                     'components, dependencies, and boundaries in one file, then check ' \
                     'every change in CI. It indexes source with Rubydex and never boots the app.'
  spec.homepage = 'https://archspecrb.dev'
  spec.license = 'MIT'

  spec.required_ruby_version = '>= 3.2'

  spec.metadata['homepage_uri'] = spec.homepage
  spec.metadata['source_code_uri'] = 'https://github.com/crmne/archspec'
  spec.metadata['changelog_uri'] = "#{spec.metadata['source_code_uri']}/releases"
  spec.metadata['documentation_uri'] = "#{spec.homepage}/getting-started/"
  spec.metadata['bug_tracker_uri'] = "#{spec.metadata['source_code_uri']}/issues"
  spec.metadata['rubygems_mfa_required'] = 'true'

  spec.files = Dir['exe/*', 'lib/**/*.rb', 'README.md', 'LICENSE.txt'].select { |file| File.file?(file) }
  spec.bindir = 'exe'
  spec.executables = ['archspec']
  spec.require_paths = ['lib']

  # Herb serializes ERB programs with the Prism it bundles, and Prism.load reads
  # only its own exact release's output: Herb 0.11.0 and 0.11.1 write 1.9.0's,
  # 0.11.2 and 0.11.3 write 2.1.0's, and Herb's main already bundles 2.3.0. The
  # two move together until Sources::Erb loads through Herb::PrismNodes
  # (marcoroth/herb#3023), which reads any Prism.
  spec.add_dependency 'herb', '>= 0.11.2', '< 0.11.4'
  spec.add_dependency 'prism', '~> 2.1.0'
  spec.add_dependency 'rubydex', '~> 0.4.0'

  spec.add_development_dependency 'minitest', '>= 5.20', '< 6'
  spec.add_development_dependency 'activesupport', '>= 7.2', '< 9'
  spec.add_development_dependency 'activerecord', '>= 7.2', '< 9'
  spec.add_development_dependency 'rake', '>= 13.0'
  spec.add_development_dependency 'rdoc', '>= 6.6'
end
