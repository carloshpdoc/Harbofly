# Contributing to Harbofly

Thanks for wanting to help. Bug reports, ideas and pull requests are welcome.

## Before you open a pull request

- **Open an issue first** for anything bigger than a small fix, so we agree on the approach.
- **Using an AI agent?** Point it at [AGENTS.md](AGENTS.md) first: where things live, the safety
  and privacy rules, and how to build and test.
- **Safety comes first.** Anything that deletes files or stops processes must fail closed: when in
  doubt, leave things as they are. New cleanup targets need a tier (safe / caution / info) and a
  short note on why that tier is right.
- **Build and test** with the same flags CI uses:

  ```bash
  xcrun swift build -c release -Xswiftc -strict-concurrency=complete
  xcrun swift test
  ```

- Keep the diff focused on one change. No formatting-only changes to code you didn't touch.
- Privacy: nothing that identifies the user (paths, project names, file names) may be sent anywhere.

## Contributor license grant

Harbofly is released under the GPL-3.0. The maintainer may also offer parts of Harbofly under other
licenses in the future (for example, a paid edition), and needs the right to do that with every line
of the codebase.

By submitting a contribution (a pull request, patch or any other code, text or asset) you confirm
that:

1. You wrote it, or you have the right to submit it, and it is not subject to terms that conflict
   with the points below.
2. You license it to the public under the GPL-3.0, like the rest of the project.
3. You also grant the maintainer (the owner of the carloshpdoc/Harbofly repository) a perpetual, worldwide,
   non-exclusive, royalty-free, irrevocable license to use, modify, sublicense and distribute your
   contribution under any license, including proprietary ones.
4. You keep the copyright to your contribution and can use it however you like.

Add this line to your pull request description to confirm:

> I have read CONTRIBUTING.md and agree to the contributor license grant.

Pull requests without that line can't be merged.
