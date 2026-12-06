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

## Installation

Copy `lambda_hammer_bridge.rb` and the `lambda_hammer_bridge/` folder into the SketchUp Plugins folder:

```
%APPDATA%\SketchUp\SketchUp 2017\SketchUp\Plugins
```

then restart SketchUp. The commands appear under **Extensions ▸ Lambda Hammer Bridge**.

## Documentation

- English: [`lambda_hammer_bridge/docs/Wake_up_and_smell_the_ashes_EN.pdf`](lambda_hammer_bridge/docs/Wake_up_and_smell_the_ashes_EN.pdf) ([HTML](lambda_hammer_bridge/docs/manual_en.html))
- Italiano: [`lambda_hammer_bridge/docs/Wake_up_and_smell_the_ashes_IT.pdf`](lambda_hammer_bridge/docs/Wake_up_and_smell_the_ashes_IT.pdf) ([HTML](lambda_hammer_bridge/docs/manuale_it.html))

## License

[MIT](LICENSE)
