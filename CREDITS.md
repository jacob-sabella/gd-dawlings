# Credits

I made dawlings, but a lot of what's in it is other people's work. Everything below is used under the licence next
to it. The full licence texts come with the game, in THIRD_PARTY_NOTICES.md, GODOT_LICENSE.txt and rack/licences/.

## Engine

- Godot Engine 4.7, by Juan Linietsky, Ariel Manzur and the Godot Engine contributors. MIT. https://godotengine.org
  Godot has third-party libraries of its own inside it, like FreeType, HarfBuzz, mbed TLS and ENet. They're all
  listed in GODOT_LICENSE.txt and in Godot's COPYRIGHT.txt, https://github.com/godotengine/godot/blob/master/COPYRIGHT.txt
- godot-cpp, by the Godot Engine contributors. dawkit's native code is built with it. MIT.
  https://github.com/godotengine/godot-cpp
- Godot OpenXR Vendors 5.1, by the Godot XR contributors. It's what talks to PC VR headsets. MIT.
  https://github.com/GodotVR/godot_openxr_vendors

## Sound in the modular room

- The Mutable Instruments modules by Émilie Gillet. Plaits, Rings, Clouds, Warps, Elements, Braids, Beads, Tides 2,
  Stages, Peaks, Streams and Marbles, plus stmlib. MIT. https://github.com/pichenettes/eurorack
- Airwindows by Chris Johnson, for the effects and the Airwindopedia help text. MIT, Copyright (c) 2018 Chris Johnson.
  https://github.com/airwindows/airwindows
- DaisySP by Electrosmith, for oscillators, filters, effects, drums, physical models and noise. MIT.
  https://github.com/electro-smith/DaisySP

## The singer

- CHIMERA by Jameson Hodge. It's the voice behind the vocal booth's singer, the rack's VOICE module and the bestiary.
  MIT, Copyright (c) 2026 Jameson Hodge. https://github.com/jamesondh/chimera-vocal-synth
- The CMU Pronouncing Dictionary from Carnegie Mellon University. The voice uses it to read English. BSD-style
  licence, Copyright (C) 1993-2015 Carnegie Mellon University. http://www.speech.cs.cmu.edu/cgi-bin/cmudict
- The Rust crates linked into the voice, by their authors. adler2, cfg-if, crc32fast, equivalent, flate2, foldhash,
  hashbrown, indexmap, itoa, libm, memchr, miniz_oxide, serde, serde_json, simd-adler32, smallvec and zmij. All MIT
  except foldhash, which is Zlib. The versions are in THIRD_PARTY_NOTICES.md.

## Plugin hosting

dawkit is the plugin host I wrote for dawlings (MIT). It's built against the interface headers of the plugin formats
it loads.

- CLAP by Alexandre Bique and the CLAP team. MIT. https://github.com/free-audio/clap
- VST3 interfaces 3.8 from Steinberg Media Technologies GmbH. MIT. https://github.com/steinbergmedia/vst3_pluginterfaces
- LV2 by Steve Harris, David Robillard, Richard W.E. Furse, Paul Barton-Davis and Stefan Westerfeld. ISC.
  https://lv2plug.in
- lilv by David Robillard, the header only. ISC. https://drobilla.net/software/lilv

## Art

- Noto Sans by Google and the Noto project authors. SIL Open Font License 1.1. https://notofonts.github.io
- Poly Haven, CC0. Thanks to its artists for the scanned textures herringbone_parquet, black_walnut_veneer_01,
  wool_boucle, rough_linen, red_brick_03, concrete_floor_worn_001, wood_floor_deck, weathered_brown_planks, snow_02,
  wood_planks_grey, gravel, coast_sand_01 and blue_metal_plate, the Rockingchair_01 and Lantern_01 models, and the
  "Hotel Room" HDRI by Sergej Majboroda. https://polyhaven.com

## Multiplayer

- noray by Tamás Gálffy (Fox's Sake Studio). It's the server that connects players' games to each other. MIT.
  https://github.com/foxssake/noray

## Developer tools

- Godot XR Simulator by zoyter. I use it to try the VR layouts without a headset, and it only runs from the editor.
  MIT. https://github.com/zoyter/godot-xr-simulator

## Only downloaded if you ask

- The "Cream of the Crop" MilkDrop presets, collected by the projectM project. MORE PICTURES in the finder downloads
  them to your computer, and only when you ask it to. They're the work of a lot of different authors, and none of them
  ship with the game. https://github.com/projectM-visualizer/presets-cream-of-the-crop

## Where the visuals came from

Claude built the audio-reactive visuals as its own systems, working from these projects and how they do things. None
of their code, shaders or presets is copied into the game, but the ideas came from them, so they're listed here.

- cava by Karl Stavestrand, for the falling bars. MIT. https://github.com/karlstav/cava
- woscope by m1el, for the scope beam. MIT. https://github.com/m1el/woscope
- MilkDrop by Ryan Geiss and Butterchurn by Jordan Berg, for the feedback-warp visualizer and the .milk preset format.
  BSD-3 and MIT. https://github.com/jberg/butterchurn
- WebGL Fluid Simulation by Pavel Dobryakov, for the fluid tank. MIT.
  https://github.com/PavelDoGreat/WebGL-Fluid-Simulation
- Particle Life by Hunar Ahmad, for the particle pane. MIT. https://github.com/hunar4321/particle-life
- Jeff Jones's physarum model, by way of nicoptere's version, for the slime sheet. Unlicense.
  https://github.com/nicoptere/physarum
