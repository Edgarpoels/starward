# Testing, publishing and checking the live game

The test page is https://edgarpoels.github.io/starward/ (GitHub Pages). It is not the DNEP website: nothing here touches that.

## 1. Test the exact commit
`tools/check/run_suites.sh` imports the project and runs every suite in `tools/check/suites.txt`, three at a time (about 8 minutes).
It must end "29 of 29 suites ok". Name suites to run only those. Add each new suite to the list.

## 2. Get the owner's yes
Ask before every publish, and say what is in it and what is not tested. A branch is not on the page until it is on `master`.

## 3. Publish
`master` is only the page's source: each publish is one commit whose files are exactly the tested branch. In a clean worktree:

    git fetch origin "+refs/heads/master:refs/remotes/origin/master" "+refs/heads/claude/<branch>:refs/remotes/origin/claude/<branch>"
    git merge-base --is-ancestor <commit now live> <tested commit>     # must succeed, or live work would be lost
    git checkout --detach origin/master
    git read-tree -u --reset <tested commit>
    git commit -m "Publish claude/<branch> <sha>: what is new"
    git diff --quiet HEAD <tested commit> && git push origin HEAD:master

The live commit's branch and sha are in the newest master commit message. Only one chat publishes at a time.
The push starts `.github/workflows/publish.yml` (tests, web build, publish; about 3 minutes): `gh run list -R Edgarpoels/starward -L 1`.
To go back, publish the earlier commit the same way.

## 4. Check the live page
`tools/check/live_check.sh` downloads the live files, checks their sizes, plays the opening by touch in a simulated Pixel 7 and saves
stills. For any other scene give a name and demo flags: `tools/check/live_check.sh core "--warpcoredemo"`. Look at every still.
Demo flags save to a test slot, so CONTINUE after a reload needs a real career.

## What this cannot test
A real phone, iPhone Safari, frame rate, how sounds sound, and the APK (made on the owner's PC only).
