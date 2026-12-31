require "open3"

# Each test file runs in its own process, because two of them define the same constants.
CHECKS = FileList["test/*_test.rb", "plugins/*/test/*_test.rb"].map { |file| [RbConfig.ruby, file, "--show-skips"] } +
         FileList[".", "plugins/*"].map { |plugin| ["claude", "plugin", "validate", plugin] }

desc "Run every test file and validate every plugin, in parallel"
task :test do
  runs = CHECKS.map { |command| Thread.new { [command.join(" "), *Open3.capture2e(*command)] } }.map(&:value)
  runs.each { |command, output, _| puts "$ #{command}", output, "" }

  failed = runs.reject { |_, _, status| status.success? }.map(&:first)
  abort "Failed:\n#{failed.join("\n")}" if failed.any?
end

task default: :test
