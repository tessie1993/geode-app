---
name: feature
description: "Take any change to BeatRealms 3D from the owner's request to a pull request that is ready to merge. Use at the start of every task that will change the app: a new feature, a style, a music reaction, a fix, a speed-up, a removal. Not for questions or research alone."
user-invocable: true
---

The steps scale with the change. A small fix passes through them in minutes.

1. **Goal.** Say in one line what will be different in the app and what will prove it: a picture, a number or a test. Look up every music or graphics term in the request. If the look, the sound or a term can still mean two things, ask that one question now.
2. **Context.** Before you plan, read what is there:
   - Open pull requests that already do this or touch the same files.
   - The code itself. It wins over any document, `SPEC.md` included.
   - Graphify for who calls what. It holds no shaders and does not follow a call from Kotlin into C++, so read those directly.
   - Current documentation for each library or Android API you will use: `android docs search`, Context7, or the official site.
3. **Plan.** In the thread, not in a file: what changes, what it costs on a phone, what could break. The owner decides on look, sound, what users get and what Pro includes. Decide the rest yourself.
4. **Build.** Finish one example completely, one style or one screen, and show it. Do the rest after the owner likes it.
5. **Verify.** Run the `verify` skill and keep going until the proof from step 1 is there. For a speed goal, keep tuning until you reach the number.
6. **Review.** Run `/code-review medium` on the branch and fix what is real. Open the pull request with the pictures or numbers from step 5 and what is still untested. Then keep it green: failing checks, review comments, conflicts with main. One goal per pull request, small enough to undo. After three rounds of review, question the approach instead of patching again. Only the owner merges.
7. **Learn.** When the owner corrects you or a check misses something, ask what you would have needed to know. Put that in this skill, in `verify` or in a check under `tools/`, in the same pull request, so it cannot happen twice.
