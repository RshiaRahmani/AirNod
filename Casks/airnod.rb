cask "airnod" do
  version "1.0.0"
  sha256 "87041716546595445071b7c44c67e33bc710903ec0861fee2974e07b1a4a710b"

  url "https://github.com/RshiaRahmani/AirNod/releases/download/v#{version}/Airnod.dmg"
  name "Airnod"
  desc "Track AirPods head position and flicks to trigger system actions"
  homepage "https://github.com/RshiaRahmani/AirNod"

  depends_on macos: :sonoma

  app "Airnod.app"
  binary "#{appdir}/Airnod.app/Contents/MacOS/airnod"

  zap trash: "~/.config/airnod"
end
