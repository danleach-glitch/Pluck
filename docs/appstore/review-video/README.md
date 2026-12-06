# App Review video

`../pluck-app-review.mp4` (1920×1080, 70 s) walks App Review through the iPhone app:
saving with the yellow +, using a copy, the share sheet, adding the keyboard with
Full Access, typing a copy, and optional iCloud sync.

It's an HTML/CSS animation (`index.html`). Every animation has an absolute delay,
so `render.mjs` can freeze any moment and save frames:

    node render.mjs "$PWD/index.html" "$PWD/frames" 30 70
    ffmpeg -framerate 30 -i frames/%05d.png -c:v libx264 -crf 20 -pix_fmt yuv420p -movflags +faststart ../pluck-app-review.mp4

Needs Playwright (`npm i -g playwright`) and Google Chrome.
