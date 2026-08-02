class AiTeam < Formula
  desc "Cross-platform ai-team project bootstrap CLI"
  homepage "https://github.com/shivam-verma-philips-1/ai-team"
  url "https://github.com/shivam-verma-philips-1/ai-team/archive/refs/heads/feature/awesome-copilot-adoption-v4.3.tar.gz"
  version "4.3"
  sha256 "<fill-checksum>"

  depends_on "powershell"

  def install
    libexec.install Dir["*"]
    (bin/"ai-team").write <<~EOS
      #!/usr/bin/env bash
      exec pwsh -ExecutionPolicy Bypass -File "#{libexec}/ai-team-launcher.ps1" "$@"
    EOS
    chmod 0755, bin/"ai-team"
  end

  test do
    system "#{bin}/ai-team", "help"
  end
end
