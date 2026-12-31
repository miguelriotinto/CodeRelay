class Coderelay < Formula
  desc "Remote terminal relay server and CLI over WebSocket"
  homepage "https://github.com/miguelriotinto/CodeRelay"
  url "https://github.com/miguelriotinto/CodeRelay/archive/refs/tags/v0.3.55.tar.gz"
  sha256 "b644092261d28aace6b7439cdcf7ca60d09e1be51a531100e71b3550b3570202"
  license "MIT"
  head "https://github.com/miguelriotinto/CodeRelay.git", branch: "main"

  bottle do
    root_url "https://github.com/miguelriotinto/CodeRelay/releases/download/v0.3.55"
    sha256 cellar: "/opt/homebrew/Cellar", arm64_golden_gate: "3d3298b1f47916d81a1d12b1f50d7b6b0d128b029b82cae7e63ecbacaca815e8"
  end

  depends_on xcode: ["15.0", :build]
  depends_on :macos

  def install
    system "swift", "build",
           "-c", "release",
           "--disable-sandbox",
           "-Xswiftc", "-cross-module-optimization",
           "--product", "coderelay-server"
    # No cross-module optimization for the CLI: with the Xcode 27 toolchain it
    # drops ArgumentParser conformance descriptors and the link fails.
    system "swift", "build",
           "-c", "release",
           "--disable-sandbox",
           "--product", "coderelay"
    bin.install ".build/release/coderelay"
    bin.install ".build/release/coderelay-server"
    # CodeRelayServer bundles agent-detection manifests (Resources/Agents)
    # loaded at runtime via `Bundle.module`, which resolves the bundle next to
    # the executable. Without this, the server fatal-errors on the first
    # agent-detection path (session create). See resource_bundle_accessor.swift.
    bin.install ".build/release/CodeRelay_CodeRelayServer.bundle"
    # State hook script is located by `coderelay hook install` via
    # HookInstallCommand.locateBundledScript(), which checks pkgshare among
    # other candidates.
    pkgshare.install "Scripts/hooks/coderelay-state-hook.sh"
  end

  service do
    run opt_bin/"coderelay-server"
    keep_alive true
    restart_delay 5
    log_path var/"log/coderelay/stdout.log"
    error_log_path var/"log/coderelay/stderr.log"
    working_dir Dir.home
    environment_variables HOME: Dir.home, USER: ENV.fetch("USER", nil), PATH: std_service_path_env
  end

  def post_install
    (var/"coderelay").mkpath
    (var/"log/coderelay").mkpath
  end

  def caveats
    <<~EOS
      To start the relay server as a background service:
        brew services start coderelay

      Create an auth token:
        coderelay token create --label "my-device"

      Default ports:
        WebSocket: 9200
        Admin API: 9100

      Config stored at: ~/.coderelay/config.json

      Folder Permissions:
        The service runs in your user context with access to your home directory.
        For access to protected folders (Documents, Desktop, Downloads):
          1. Open System Settings → Privacy & Security → Full Disk Access
          2. Add: #{opt_bin}/coderelay-server
          3. Toggle it on
    EOS
  end

  test do
    assert_match "coderelay", shell_output("#{bin}/coderelay --help")
    assert_match version.to_s, shell_output("#{bin}/coderelay --version")
  end
end
