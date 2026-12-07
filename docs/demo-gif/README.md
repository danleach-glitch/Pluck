# README demo GIF

`../pluck-demo-paper.gif` is the landing page's Mac demo (`figure.md` in
`site/index.html`), frozen frame by frame and turned into a GIF:

    node render.mjs "$PWD/../../site/index.html" /tmp/frames 15 12 1280
    ffmpeg -framerate 15 -i /tmp/frames/%04d.png -vf "crop=iw-4:ih-4:2:2,scale=960:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=256:stats_mode=full[p];[b][p]paletteuse=dither=sierra2_4a:diff_mode=rectangle" -loop 0 ../pluck-demo-paper.gif

Needs Playwright (`npm i -g playwright`), Google Chrome and ffmpeg.
If you change the demo, give the GIF a new name so GitHub's image cache serves it.
