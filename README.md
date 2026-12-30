# Roamed

An iPhone app for the places you've been. Scratch countries off a globe, let your photos fill the map in, save pins and trips, and replay a trip as a video. It comes in three looks: Gold foil, Passport and Night flight.

Everything stays on the phone. There's no account, no ads and nothing to pay for.

- `ios/` is the app. `ios/Sources/Core.swift` holds the sums and is tested by `test/run.sh`.
- `tools/` rebuilds the map files from Natural Earth.
- Each push builds `Roamed.ipa` and `Roamed-Widget.ipa`. They are unsigned. To publish a release, open Actions, choose "Build iPhone app" and press "Run workflow".

Maps: Natural Earth (public domain). Satellite, city lights and relief: NASA (public domain). Lettering: Josefin Sans, Zilla Slab and Saira, under the SIL Open Font License.
