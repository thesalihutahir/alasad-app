# Live studio animations

The imprint, lower-third medallion, intro and outro animations of the Admin app's live studio, and
their sounds. Everything is drawn from the foundation's own SVG logo files (paths.js) and the
imprint's corner shapes traced from `assets/images/live_imprint_*.png` (corners.js, trace.py).

- `stage.html`: draws every animation as SVG; `?scene=asset&what=...&o=land|port` is the
  transparent version used for the app; `scene=imprint|lower|intro|outro` are the previews.
- `frames.js`: renders frames with Playwright (`node frames.js what o seconds fps scale outdir`).
  The app uses 24 fps at 1280x720 / 720x1280 (scale 0.6667); the medallion at scale 2.
- `pack.py`: packs frames into an `.aefs` file (WebP frames) that the phone plays
  (`LiveLayers.java`, layer `seq`).
- `synth.py`: makes the intro and outro sounds from scratch (no samples):
  `SR=44100 PFX=app_ python3 synth.py`, then strip the WAV header (and 1.6 s from the outro's start)
  to get `assets/live/intro.pcm` and `outro.pcm` (16-bit, 44.1 kHz, stereo).
- `vid.js`, `shot.js`: preview videos and stills over a sample picture.

`stage.html` loads fonts from `fonts/` (copy `assets/fonts` next to it).
