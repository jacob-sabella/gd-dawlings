# Credits

dawlings is made by Jacob Sabella. It stands on the work of everyone below. Their code, sounds, data and art are used
under the licences named, and every licence's full text ships with the game (`THIRD_PARTY_NOTICES.md` beside the game,
and `rack/licences/` beside the modular room's engine).

## Engine

- **Godot Engine** 4.7 by Juan Linietsky, Ariel Manzur and the Godot Engine contributors. MIT. https://godotengine.org
  Godot carries third-party libraries of its own (FreeType, HarfBuzz, mbed TLS, ENet and others), listed in its
  `COPYRIGHT.txt`: https://github.com/godotengine/godot/blob/master/COPYRIGHT.txt
- **godot-cpp** by the Godot Engine contributors, the bindings dawkit's native core is built with. MIT.
  https://github.com/godotengine/godot-cpp
- **Godot OpenXR Vendors** 5.1 by the Godot XR contributors, for PC VR headsets. MIT.
  https://github.com/GodotVR/godot_openxr_vendors

## The modular room's sound

- **Mutable Instruments** eurorack modules by Émilie Gillet: Plaits, Rings, Clouds, Warps, Elements, Braids, Beads,
  Tides 2, Stages, Peaks, Streams and Marbles, with stmlib. MIT. https://github.com/pichenettes/eurorack
- **Airwindows** by Chris Johnson: the effects and the Airwindopedia help text. MIT, Copyright (c) 2018 Chris Johnson.
  https://github.com/airwindows/airwindows
- **DaisySP** by Electrosmith: oscillators, filters, effects, drums, physical models and noise. MIT.
  https://github.com/electro-smith/DaisySP

## The singer's voice

- **CHIMERA** by Jameson Hodge, the physical-model voice behind the vocal booth's singer, the rack's VOICE module and
  the bestiary. MIT, Copyright (c) 2026 Jameson Hodge. https://github.com/jamesondh/chimera-vocal-synth
- **The CMU Pronouncing Dictionary**, Carnegie Mellon University, which the voice reads English through.
  BSD-style, Copyright (C) 1993-2015 Carnegie Mellon University. http://www.speech.cs.cmu.edu/cgi-bin/cmudict
- **Rust crates** linked into the voice: adler2, cfg-if, crc32fast, equivalent, flate2, foldhash, hashbrown, indexmap,
  itoa, libm, memchr, miniz_oxide, serde, serde_json, simd-adler32, smallvec, zmij, by their authors. MIT, or Zlib for
  foldhash (versions and licences in `THIRD_PARTY_NOTICES.md`).

## Plugin hosting

dawkit, the plugin host built for dawlings (MIT), is compiled against the interface headers of the formats it hosts:

- **CLAP** by Alexandre Bique and the CLAP team. MIT. https://github.com/free-audio/clap
- **VST3 interfaces** 3.8, Steinberg Media Technologies GmbH. MIT. https://github.com/steinbergmedia/vst3_pluginterfaces
- **LV2** by Steve Harris, David Robillard, Richard W.E. Furse, Paul Barton-Davis and Stefan Westerfeld. ISC.
  https://lv2plug.in
- **lilv** (header only) by David Robillard. ISC. https://drobilla.net/software/lilv

## Art

- **Noto Sans** by Google and the Noto project authors. SIL Open Font License 1.1. https://notofonts.github.io
- **Poly Haven** (CC0), with thanks to its artists: the scanned textures herringbone_parquet, black_walnut_veneer_01,
  wool_boucle, rough_linen, red_brick_03, concrete_floor_worn_001, wood_floor_deck, weathered_brown_planks, snow_02,
  wood_planks_grey, gravel, coast_sand_01 and blue_metal_plate; the models Rockingchair_01 and Lantern_01; and the
  "Hotel Room" HDRI by Sergej Majboroda. https://polyhaven.com

## Playing together

- **noray** by Tamás Gálffy (Fox's Sake Studio), the server that connects players' games to each other. MIT.
  https://github.com/foxssake/noray

## Developer tools

- **Godot XR Simulator** by zoyter, for trying the VR layouts without a headset (runs only from the editor). MIT.
  https://github.com/zoyter/godot-xr-simulator

## Downloaded only when you ask

- **MilkDrop presets**, "Cream of the Crop", collected by the projectM project. MORE PICTURES in the finder downloads
  them to your own computer, and only if you ask. They are their many authors' work, and none of them ships with the
  game. https://github.com/projectM-visualizer/presets-cream-of-the-crop

## Ideas learned from

The audio-reactive visuals were written for dawlings from the published descriptions of these projects. None of
their code, shaders or presets is in the game; they are named here as thanks.

- **cava** by Karl Stavestrand: the falling bars. MIT. https://github.com/karlstav/cava
- **woscope** by m1el: the scope beam. MIT. https://github.com/m1el/woscope
- **MilkDrop** by Ryan Geiss, and **Butterchurn** by Jordan Berg: the feedback-warp visualizer and the `.milk` preset
  format. BSD-3 / MIT. https://github.com/jberg/butterchurn
- **WebGL Fluid Simulation** by Pavel Dobryakov: the fluid tank. MIT.
  https://github.com/PavelDoGreat/WebGL-Fluid-Simulation
- **Particle Life** by Hunar Ahmad: the particle pane. MIT. https://github.com/hunar4321/particle-life
- **Physarum** after Jeff Jones's slime-mould model (e.g. nicoptere's version): the slime sheet. Unlicense.
  https://github.com/nicoptere/physarum
