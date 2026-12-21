cask "functiontoggle" do
  version "1.0"
  # scripts/release.sh cask replaces :no_check with the published ZIP's SHA-256.
  sha256 "9c28735a40cf8f454bfd42e16bce07cec4573d2a58f4486c599873c465de235f"

  url "https://github.com/kdekorte/FunctionToggle/releases/download/v#{version}/FunctionToggle-#{version}.zip"
  name "FunctionToggle"
  desc "Switch macOS function-key modes globally or per application"
  homepage "https://github.com/kdekorte/FunctionToggle"

  app "FunctionToggle.app"

  zap trash: [
    "~/Library/Preferences/local.functiontoggle.app.plist",
  ]
end