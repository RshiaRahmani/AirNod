class Airnod < Formula
  desc "Track AirPods head position and flicks to trigger system actions"
  homepage "https://github.com/RshiaRahmani/AirNod"
  head "https://github.com/RshiaRahmani/AirNod.git", branch: "main"

  depends_on xcode: ["15.0", :build]
  depends_on macos: :sonoma

  def install
    system "swift", "build", "--disable-sandbox", "-c", "release"
    bin_path = Utils.safe_popen_read(
      "swift", "build", "--disable-sandbox", "-c", "release", "--show-bin-path"
    ).chomp

    bin.install "#{bin_path}/airnod"

    app_dir = prefix/"Airnod.app"
    (app_dir/"Contents/MacOS").mkpath
    (app_dir/"Contents/Resources").mkpath

    cp "#{bin_path}/AirnodApp", app_dir/"Contents/MacOS/AirnodApp"
    cp "#{bin_path}/airnod", app_dir/"Contents/MacOS/airnod"
    cp "Resources/App-Info.plist", app_dir/"Contents/Info.plist"
    chmod 0755, [app_dir/"Contents/MacOS/AirnodApp", app_dir/"Contents/MacOS/airnod"]

    iconset_dir = buildpath/"AppIcon.iconset"
    system "swift", "scripts/generate-icon.swift", iconset_dir
    system "iconutil", "-c", "icns", iconset_dir, "-o", app_dir/"Contents/Resources/AppIcon.icns"

    system "codesign", "--force", "--deep", "--sign", "-", app_dir
  end

  def caveats
    <<~EOS
      CLI installed as `airnod`.

      To install Airnod.app into /Applications:
        cp -R #{opt_prefix}/Airnod.app /Applications/Airnod.app
        open /Applications/Airnod.app
    EOS
  end

  test do
    assert_match "airnod", shell_output("#{bin}/airnod help")
  end
end
