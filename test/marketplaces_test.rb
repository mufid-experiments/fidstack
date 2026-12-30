# Checks what `claude plugin validate` does not: that the catalog and the plugins agree, and that old installs keep working.
#
#   rake test

require "minitest/autorun"
require "json"

class MarketplacesTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  CATALOG = ".claude-plugin/marketplace.json"

  def json(path) = JSON.parse(File.read(File.join(ROOT, path)))
  def entries = json(CATALOG)["plugins"]

  def test_the_catalog_describes_every_plugin_as_its_manifest_does
    manifests = Dir.glob("plugins/*", base: ROOT).to_h do |folder|
      ["./#{folder}", json("#{folder}/.claude-plugin/plugin.json").slice("name", "description")]
    end
    own_entries = entries.reject { |entry| entry["name"] == "fidstack" }

    assert_equal manifests, own_entries.to_h { |entry| [entry["source"], entry.slice("name", "description")] }
  end

  # https://code.claude.com/docs/en/plugins/loading#hooks-when-two-enabled-plugins-share-a-name
  def test_no_two_plugins_share_a_name
    names = Dir.glob("plugins/*/.claude-plugin/plugin.json", base: ROOT).map { |path| json(path)["name"] }

    assert_equal names.uniq, names, "Claude Code runs the hooks of only one plugin per name, and drops the others without an error"
  end

  # Installs from before the rename still read these catalogs from main. Each one stays at the last commit where its
  # plugin was named fidstack, or an update would rename the commands of a user who did not reinstall.
  def test_old_installs_keep_the_plugin_that_they_have
    old_entries = %w[personal grad exp].to_h { |name| [name, json("marketplaces/#{name}.json")["plugins"][0]] }
    old_entries["fidstack"] = entries.find { |entry| entry["name"] == "fidstack" }

    old_entries.each do |marketplace, entry|
      assert_equal "fidstack", entry["name"], marketplace
      assert_match(/\A\h{40}\z/, entry["source"]["sha"], marketplace)
    end
  end
end
