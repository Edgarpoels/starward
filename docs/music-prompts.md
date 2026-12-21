# Music prompts for Gemini (set M)

The owner runs these in Gemini's music generator and puts the results on the Drive art folder, under `music/`.
Each track should be **our own composition**. They borrow the *mood* the owner likes: a calm, wistful, spacious hub with soft piano, strings and wordless voices.
They take no melody, chord sequence or sound from any existing game or film score. Do not name a game, composer or soundtrack in a prompt: that asks the generator to copy.

The game keeps its generative ambient music (`autoload/Sound.gd`, MOODS) as the fallback. Gemini tracks play on top of it where a scene has one.

## Shared line (paste at the end of every prompt)

> Original instrumental composition for a calm science-fiction video game. Seamless loop: the end flows straight back into the start, no fade-out, no big ending. No lyrics in any real language. If there are voices, they are soft and wordless ("ah" and "oo"). No drums unless asked. Clean mix, no reverb tail cut off at the end.

## M1 Round station: the hub (top priority)

File: `music/station_hub.mp3` (or .wav), 2–3 minutes.

> A slow, gentle piece for a quiet round space station where the crew rests between missions. Solo piano plays a simple, hopeful melody in D major at about 72 bpm. Warm string pad underneath, a soft solo cello answers the piano halfway through, and a choir of wordless voices joins very quietly near the end. The feeling: safe, a little lonely, looking out of a window at a planet. Mostly major chords with one gentle minor chord in each phrase.

## M2 Title screen

File: `music/title.mp3`, 1–2 minutes.

> A short, wistful opening theme. A music box or celesta plays a slow tune in B minor, then a string section takes the same tune and opens it up into D major. Distant wordless female voice. About 66 bpm. Sounds like the start of a long journey.

## M3 Deep space (the star map and flight)

File: `music/space.mp3`, 2–3 minutes.

> Slow, floating ambient music for drifting through deep space. Long synth pads, slow arpeggiated harp, very sparse piano notes, a low drone. No clear beat. E minor with an added ninth. Calm and vast, with a little mystery.

## M4 Boarding fight

File: `music/boarding.mp3`, 1.5–2 minutes.

> Tense but not frantic music for a squad fighting room by room through an alien ship. Driving strings in D minor at about 120 bpm, a low piano ostinato, light taiko-style drums, and short bursts of wordless choir. It keeps a steady pulse that loops cleanly, and it can sit quietly under sound effects.

## M5 Ending

File: `music/ending.mp3`, 2 minutes.

> A warm, emotional closing piece. Piano and strings play a broad, rising melody in D major at about 70 bpm, and a wordless choir comes in for the last third. Feels like coming home after a long voyage.

## Checks before wiring

- Listen for any tune you recognise. If a track sounds like a real piece, generate it again.
- Keep the Gemini share or download page with each file as proof of where it came from. Note in `THIRD_PARTY_NOTICES.md` that the tracks were generated with Gemini.
- Check that Gemini's current terms allow the tracks in a free, non-commercial game. The tracks carry Google's SynthID watermark, which is fine.
- Loudness: the chat that wires them in normalises them to the same level as the ambient pads.
