# The trailer (24 December 2026)
`docs/trailer.mp4` is the small copy (1280x720). To make it again, in full HD (about 25 minutes, mostly recording; import the project first):
1. `tools/video/trailer/rec.sh tools/video/trailer/clips.txt`: films the scenes. The 3D ruins stop at the 25 minute limit; the part used is there by then.
2. `ln -s "$PWD/docs/hall-of-light.mp4" /tmp/starward/trailer/raw/hall720.mp4`: the solved hall of light comes from that clip.
3. `python3 tools/video/trailer/score.py`: the music, made from scratch (no one else's rights in it).
4. `python3 tools/video/trailer/build.py out.mp4`: cuts, captions and sound. Shots (`S`) and captions (`CAP`) are lists at the top; `ONLY=6,16` redoes just those shots.

The last four clips need the game from `claude/sell-refined` `df77bc2` or later, in a spare copy (`git worktree add`), never in the real project:
`git apply film.patch` there (captured guns fitted, green guide set, boarding without panels and close up), then film with `FILM_DIST=12`.
Boarding is drawn at 1280x720 whatever the window, so film `siege` and `firefight` in a 1280x720 window (the crops in `build.py` expect it).
