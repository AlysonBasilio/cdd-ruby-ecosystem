require "minitest/autorun"
require "tmpdir"
require "cdd"
require "cdd/git"

class GitTest < Minitest::Test
  def test_changed_paths_include_deletions_and_untracked_files
    Dir.mktmpdir do |root|
      CDD::Git.git(root, "init", "-q")
      File.write(File.join(root, "before.rb"), "class Before; end\n")
      CDD::Git.git(root, "add", ".")
      CDD::Git.git(root, "-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "-qm", "Initial fixture")
      File.rename(File.join(root, "before.rb"), File.join(root, "after.rb"))
      assert_equal %w[after.rb before.rb], CDD::Git.changed_paths(root, "HEAD")
      assert_raises(CDD::Error) { CDD::Git.changed_paths(root, "--help") }
    end
  end
end
