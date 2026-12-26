# MatrixRain

Digital rain for the spare screen on your desk.

![Green rain falling in a MatrixRain window](docs/rain.jpg)

I have a portrait monitor next to my main display that spent most of its life showing nothing. MatrixRain is what I put on it now: a small Mac app that fills a window, or a whole display, with falling glyphs. It's written in Swift and drawn with Metal, so it's light enough to leave running all day.

<p align="center">
  <img src="docs/portrait.jpg" width="38%" alt="Rain filling a portrait monitor">
  &nbsp;&nbsp;
  <img src="docs/greeting.jpg" width="38%" alt="A greeting typed over the rain">
</p>

## What it does

- **Rain with depth.** Three layers fall at their own speeds. The far ones are small and soft, the near ones big and bright. Every column has a white-hot lead glyph, and its trail fades smoothly into the dark.
- **Any display, windowed or full screen.** Double-click to switch. Each window remembers which display it lived on and goes back there when you plug that display in again.
- **Your colors, your glyphs.** Six color themes. Katakana, numbers and punctuation to start with, a few more sets to mix in, or plain binary on its own.
- **It says hello.** When it opens, it can type a few lines over the rain first. Pick a preset or write your own.
- **Keep Awake.** Keeps the display on while the rain is full screen, or the whole Mac awake for as long as the app is open.
- **Stays out of the way.** The window buttons and the pointer fade when you stop moving the mouse. The icon can live in the Dock, the menu bar, or both. And the rain stops drawing when nobody can see it.

There are a couple of things I haven't listed. You'll find them in Settings.

<p align="center">
  <img src="docs/shortcuts.jpg" width="49%" alt="Ice blue rain with the shortcuts card">
  <img src="docs/binary.jpg" width="49%" alt="Violet binary rain">
</p>

## Install

Download **MatrixRain-1.0.dmg** from [Releases](https://github.com/Wanli-Go/matrix-rain/releases), open it, and drag MatrixRain into Applications.

<p align="center"><img src="docs/installer.png" width="520" alt="The installer window"></p>

The app isn't notarized by Apple, so the first time you open it macOS will say it can't check it. Go to **System Settings → Privacy & Security**, scroll down, and click **Open Anyway**. You only have to do this once.

If you'd rather use Terminal:

```sh
xattr -dr com.apple.quarantine /Applications/MatrixRain.app
```

You need macOS 14 Sonoma or later. It runs natively on both Apple silicon and Intel Macs.

## Using it

Right-click the rain and every control is there. The same menu sits behind the menu bar icon and the Dock icon, and Settings are under **MatrixRain → Settings** (⌘,).

| | |
| --- | --- |
| Double-click, or F | Full screen on and off |
| Esc | Leave full screen |
| Space | Pause |
| ↑ ↓ | Faster, slower |
| ← → | Change color |
| G | Change glyphs |
| + − | Bigger, smaller glyphs |
| ? | Show all of this on screen |
| ⌘N | Another window, say for a second display |

To send the rain to another display, use **Window → Move to…** or **Display** in the right-click menu. If it was full screen, it stays full screen.

## Building it yourself

You need Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```sh
brew install xcodegen
git clone https://github.com/Wanli-Go/matrix-rain.git
cd matrix-rain
./build.sh
```

`build.sh` generates the Xcode project, builds a sandboxed copy signed for your own Mac, and installs it in `/Applications`. `./build.sh --no-install` only builds it, and `./build.sh --dmg` makes the installer that goes on the Releases page.

To sign with your own Apple developer team, put a `Local.xcconfig` next to `Config.xcconfig` (git ignores it):

```
DEVELOPMENT_TEAM = ABCDE12345
PRODUCT_BUNDLE_IDENTIFIER = com.yourname.matrixrain
```

`release.sh` then makes a signed package for the Mac App Store.

## How it works

Each layer is a grid of glyphs. Every column has up to three drops falling through it, and the Density slider decides how many of them are live. That's why you can drag the slider and the rain just thickens instead of starting over. A drop's head writes fresh glyphs as it passes and flickers a few times a second, and the rest of the grid shimmers slowly underneath.

The glyphs are drawn once with Core Text into a texture per layer, with the far layers' blur baked in. After that every frame is a few thousand textured squares, one draw call per layer, tinted and faded on the GPU. A last pass adds the bloom and the vignette.

If you want to read the code:

- `Sources/Renderer.swift` and `Sources/Shaders.metal`: the rain itself
- `Sources/Overlay.swift`: the greeting, the shortcuts card and the little labels
- `Sources/Rain.swift`: one rain window, with its full-screen and display handling
- `Sources/App.swift`: menus, the menu bar icon, Keep Awake, opening and closing
- `Sources/Prefs.swift`: settings, the colors and glyph sets, and the icon artwork

## Privacy

MatrixRain doesn't collect anything and never goes online. Your settings stay on your Mac.

## License

MIT. See [LICENSE](LICENSE).

MatrixRain is a fan-made tribute and isn't affiliated with Warner Bros. or *The Matrix*.
