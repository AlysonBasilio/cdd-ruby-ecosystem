# Release procedure

Review changes to each gem and choose its version independently. Update the adapter's core dependency when required by an API change. Run the test matrix and audit, build both gems, and install the artifacts in a clean gem directory. Verify the CLI and the RuboCop plugin using the installed artifacts. Update the changelog and review profile and baseline compatibility.

Once publication is authorized, push the release commit and publish a GitHub release for the selected tag. GitHub Actions builds the packages and attaches them with SHA-256 checksums. RubyGems Trusted Publishing requires the designated account to authorize the repository, workflow and release environment. Verify the package metadata and its digest after publishing. The original 0.1.0 release remains available on GitHub and RubyGems.

For the **Publish gems to RubyGems** workflow, supply the published release tag and the numeric RubyGems account owner ID. The workflow checks the release asset checksums and publishes the core package before its adapter.
