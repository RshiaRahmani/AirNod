cask "airnod" do
  version "1.0.0"
  sha256 :no_check

  url "https://github.com/RshiaRahmani/AirNod/releases/download/v#{version}/Airnod.dmg"
  name "Airnod"
  desc "Track AirPods head position and flicks to trigger system actions"
  homepage "https://github.com/RshiaRahmani/AirNod"

  depends_on macos: :sonoma

  app "Airnod.app"
  binary "#{appdir}/Airnod.app/Contents/MacOS/airnod"

  zap trash: "~/.config/airnod"
end
