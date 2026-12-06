# Lambda Hammer Bridge

A SketchUp 2017 extension that bridges SketchUp and **Hammer** (Source Engine level editor).
An improved successor of Valve's old "SketchUp to Hammer Export" plugin.

*Estensione per SketchUp 2017 che fa da ponte tra SketchUp e Hammer (Source Engine).*

## Features

- **Export VMF** – turns SketchUp geometry into Hammer brushes, with materials, entities and camera.
- **Import VMF** – brings existing Hammer maps back into SketchUp.
- **Export SMD** – exports models for `studiomdl` (props, physics, bounding boxes).
- **Library** – browse Source materials and entities (FGD) and apply them to your model.
- **Check model** – finds geometry that Hammer would reject before you export.
- Works with the original Hammer and all its forks (including Hammer++).
- Interface in English and Italian (Extensions ▸ Lambda Hammer Bridge ▸ Language).

## Compatibility

- **Tested on SketchUp Make 2017 (Windows).**
- Newer SketchUp desktop versions (Pro 2018 and later, up to Ruby 3.x) should work but are **untested**.
  If you try it, please run *Extensions ▸ Lambda Hammer Bridge ▸ Autotest* and
  [open an issue](https://github.com/77pixelAZ/Lambda-Hammer-Bridge/issues) with the result if something fails.
- SketchUp Free (web) is not supported: it cannot run Ruby extensions.
- The extension is not signed, so newer versions may ask you to approve it at startup
  (or block it if *Extension Manager ▸ Loading Policy* is set to "Identified Extensions Only").
- **Cross-platform** (untested outside Windows):
  - *macOS* – SketchUp Pro for Mac works; Steam games are looked up in
    `~/Library/Application Support/Steam` and the thumbnail cache goes to `~/Library/Caches/SketchUp`.
    Hammer itself is Windows-only, so exported `.vmf` files must be opened in Hammer on a Windows PC.
  - *Linux* – there is no native SketchUp; under Wine the plugin also looks for the Linux Steam
    folders (`~/.steam/steam`, `~/.local/share/Steam`).

## Installation

**Recommended – `.rbz` package** (any SketchUp version, Windows or Mac):

1. Download `Lambda_Hammer_Bridge_<version>.rbz` from the
   [Releases](https://github.com/77pixelAZ/Lambda-Hammer-Bridge/releases) page.
2. In SketchUp open **Window ▸ Extension Manager** (SketchUp 2017: *Window ▸ Preferences ▸ Extensions*)
   and click **Install Extension**.
3. Select the `.rbz` file and confirm.

**Manual** – copy `lambda_hammer_bridge.rb` and the `lambda_hammer_bridge/` folder into the
SketchUp Plugins folder, e.g.:

```
%APPDATA%\SketchUp\SketchUp 2017\SketchUp\Plugins
```

then restart SketchUp. The commands appear under **Extensions ▸ Lambda Hammer Bridge**.

To build the `.rbz` yourself from a clone of this repository (code + PDF manuals; the HTML
manuals and their images stay in the repository only):

```
git archive --format=zip -9 -o Lambda_Hammer_Bridge.rbz HEAD lambda_hammer_bridge.rb lambda_hammer_bridge ":(exclude)lambda_hammer_bridge/docs/img" ":(exclude)lambda_hammer_bridge/docs/*.html" ":(exclude)lambda_hammer_bridge/docs/*.css"
```

## Documentation

- English: [`lambda_hammer_bridge/docs/Wake_up_and_smell_the_ashes_EN.pdf`](lambda_hammer_bridge/docs/Wake_up_and_smell_the_ashes_EN.pdf) ([HTML](lambda_hammer_bridge/docs/manual_en.html))
- Italiano: [`lambda_hammer_bridge/docs/Wake_up_and_smell_the_ashes_IT.pdf`](lambda_hammer_bridge/docs/Wake_up_and_smell_the_ashes_IT.pdf) ([HTML](lambda_hammer_bridge/docs/manuale_it.html))

## License

[MIT](LICENSE)
