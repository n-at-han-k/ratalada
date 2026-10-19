# frozen_string_literal: true

# Each gem carries its own version, changelog and tag.
# Released separately with `gem kit release --gem <name>`.
# What must hold across them, or a gem ships broken:
#
#   - every file a gemspec promises is actually there.
#   - the adapters share one lib/ tree, naming files individually.
#   - every adapter's core requirement is one the core satisfies
RSpec.describe "packaging" do
  ROOT = File.expand_path("..", __dir__)
  GEMS = %w[ratalada ratalada-sinatra ratalada-grape ratalada-hanami ratalada-roda
            ratalada-contrib
].freeze
  ADAPTERS = (GEMS - %w[ratalada]).freeze

  def gemspec(name)
    Gem::Specification.load(File.join(ROOT, "#{name}.gemspec")) or
      raise "could not load #{name}.gemspec"
  end

  def version_literal(relative_path)
    File.read(File.join(ROOT, relative_path))[/VERSION\s*=\s*["']([^"']+)["']/, 1]
  end

  GEMS.each do |name|
    describe "#{name}.gemspec" do
      it "ships only files that exist" do
        gemspec(name).files.each do |file|
          expect(File.exist?(File.join(ROOT, file)))
            .to be(true), "#{name}.gemspec ships #{file}, which is not in the repo"
        end
      end

      # `gem kit` derives the changelog path from the gem name.
      # A missing one is only discovered at release.
      it "has its own changelog" do
        path = File.join(ROOT, "CHANGELOG-#{name}.md")

        expect(File.exist?(path))
          .to be(true), "#{name} has no CHANGELOG-#{name}.md (gem kit release reads it)"
      end
    end
  end

  describe "ratalada-contrib.gemspec" do
    # inertia_rails is the only dependency whose internals contrib calls --
    # PropsResolver and PropEvaluator, in Contrib::Inertia::Response#to_h -- so a
    # version it cannot call must fail the resolution rather than the first render.
    # 3.23 dropped the keyword arguments on PropEvaluator#initialize; the
    # contrib_inertia_spec page object test is the other half of this guard.
    it "requires an inertia_rails the bundle resolved" do
      require "inertia_rails/version"

      dep = gemspec("ratalada-contrib").dependencies.find { |d| d.name == "inertia_rails" }
      installed = Gem::Version.new(InertiaRails::VERSION)

      expect(dep).not_to be_nil, "ratalada-contrib must depend on inertia_rails"
      expect(dep.requirement.satisfied_by?(installed))
        .to be(true), "the gemspec wants inertia_rails #{dep.requirement}, the bundle has #{installed}"
    end
  end

  ADAPTERS.each do |name|
    describe "#{name}.gemspec" do
      # `gem kit bump --gem <name>` rewrites the version file.
      # A gemspec not shipping it releases an unreadable version.
      it "ships its own version file, agreeing with the gemspec" do
        expected = "lib/#{name.tr("-", "/")}/version.rb"

        expect(gemspec(name).files).to include(expected), "#{name}.gemspec must ship #{expected}"
        expect(gemspec(name).version.to_s)
          .to eq(version_literal(expected)), "#{name}.gemspec and #{expected} disagree"
      end

      # The versions drift, so adapters ask for a range.
      # A range the current core misses cannot be installed here.
      it "requires a core version this repo satisfies" do
        core = gemspec("ratalada").version
        dep = gemspec(name).dependencies.find { |d| d.name == "ratalada" }

        expect(dep).not_to be_nil, "#{name} must depend on ratalada"
        expect(dep.requirement.satisfied_by?(core))
          .to be(true), "#{name} requires ratalada #{dep.requirement}, which #{core} does not satisfy"
      end
    end
  end
end
